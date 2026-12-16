// A heap zone: the Memory Manager's blocks in one range of guest memory,
// which the host gives it. Graphite decides where each block goes and when
// it moves; the guest sees only its bytes and the master pointers.
//
// A handle is the guest address of a master pointer, which holds its
// block's address, or nil for an empty or purged handle. Master pointers
// come 64 at a time, in a nonrelocatable block of their own, and a
// disposed handle's master pointer is the next one given out, so the guest
// can be handed the same handle again. Each master pointer counts its
// generations: a HandleID kept past its handle's disposal names nothing,
// rather than the handle that took its master pointer.
//
// A handle's state, its locked, purgeable and resource bits, belongs to its
// block, as it did in Mac OS 9.2.2's block headers: a handle with no block
// has none, and the calls that read or change it give nilHandleErr, and a
// handle given a block again starts with none set
// (ReferenceTests/Retro68, MemoryManagerCapture.c).
//
// When no free space fits a block, the zone slides relocatable blocks that
// aren't locked down over the free space, then purges purgeable blocks that
// aren't locked, lowest first, telling `purgeProc` before each, as the
// Resource Manager learns its resources were purged.

import GraphiteCore

/// A handle's identity: its master pointer, and that master pointer's
/// generation.
public struct HandleID: Hashable, Sendable, CustomStringConvertible {

    public var handle: UInt32

    public var generation: UInt32

    public init(handle: UInt32, generation: UInt32) {
        self.handle = handle
        self.generation = generation
    }

    public var description: String { String(handle, radix: 16) + ".\(generation)" }
}

public final class HeapZone {

    /// A handle's state, as HGetState gives it.
    public struct State: OptionSet, Hashable, Sendable {
        public var rawValue: UInt8
        public init(rawValue: UInt8) { self.rawValue = rawValue }

        public static var locked: State { State(rawValue: 0x80) }
        public static var purgeable: State { State(rawValue: 0x40) }
        public static var resource: State { State(rawValue: 0x20) }

        /// The bits HSetState sets.
        public static var all: State { [.locked, .purgeable, .resource] }
    }

    /// Blocks start on multiples of this, and take at least this much.
    public static let alignment: UInt32 = 8

    /// Master pointers in each block of them.
    public static let mastersPerBlock = 64

    public let memory: any GuestMemory

    /// The zone's addresses.
    public let range: Range<UInt32>

    /// MemError: the result of the last call.
    public private(set) var memError: Int16 = 0

    /// Called before the zone purges a handle's block, with the handle.
    public var purgeProc: ((HandleID) -> Void)?

    /// Called before DisposeHandle disposes of a resource's handle, so its
    /// owner can forget it.
    public var resourceDisposed: ((HandleID) -> Void)?

    private enum Owner: Equatable {
        case handle(UInt32)
        case pointer
        case masters
    }

    private struct Block {
        var address: UInt32
        var physical: UInt32
        var logical: UInt32
        var owner: Owner
    }

    private struct Master {
        var generation: UInt32 = 0
        var isLive = false
        var state: State = []
    }

    /// The blocks, by address.
    private var blocks: [Block] = []

    private var masters: [UInt32: Master] = [:]

    /// Free master pointers, the next to give out last.
    private var freeMasters: [UInt32] = []

    public init(memory: any GuestMemory, range: Range<UInt32>) {
        self.memory = memory
        self.range = range.lowerBound.aligned ..< range.upperBound
    }

    // MARK: Handles

    /// NewHandle and NewHandleClear.
    public func newHandle(_ size: Int32, clear: Bool = false) throws(MacError) -> UInt32 {
        try record { () throws(MacError) -> UInt32 in
            guard size >= 0 else { throw .memorySize }
            let handle = try takeMaster()
            var address: UInt32?
            do throws(MacError) {
                address = try allocate(Self.physical(size), owner: .handle(handle), logical: UInt32(size))
                if clear { try memory.zero(address!, count: Int(size)) }
                try memory.store32(address!, at: handle)
            } catch {
                if let address { removeBlock(at: address) }
                releaseMaster(handle)
                throw error
            }
            return handle
        }
    }

    /// NewEmptyHandle: a handle with no block.
    public func newEmptyHandle() throws(MacError) -> UInt32 {
        try record { () throws(MacError) -> UInt32 in
            let handle = try takeMaster()
            do throws(MacError) {
                try memory.store32(0, at: handle)
            } catch {
                releaseMaster(handle)
                throw error
            }
            return handle
        }
    }

    /// DisposeHandle: nil is noErr.
    public func disposeHandle(_ handle: UInt32) throws(MacError) {
        try record { () throws(MacError) in
            guard handle != 0 else { return }
            let master = try live(handle)
            // The guest's master pointer first: if its memory refuses, nothing has changed.
            try memory.store32(0, at: handle)
            if master.state.contains(.resource) { resourceDisposed?(HandleID(handle: handle, generation: master.generation)) }
            if let index = index(of: .handle(handle)) { blocks.remove(at: index) }
            releaseMaster(handle)
        }
    }

    /// GetHandleSize: nilHandleErr for an empty or purged handle.
    public func handleSize(_ handle: UInt32) throws(MacError) -> Int32 {
        try record { () throws(MacError) -> Int32 in
            _ = try live(handle)
            guard let index = index(of: .handle(handle)) else { throw .nilHandle }
            return Int32(blocks[index].logical)
        }
    }

    /// SetHandleSize: grows or shrinks the block, moving it if it isn't
    /// locked and can't grow where it is. memFullErr if there is no room,
    /// the size kept. A negative size is 0, as Mac OS 9.2.2 took it.
    public func setHandleSize(_ handle: UInt32, _ requested: Int32) throws(MacError) {
        try record { () throws(MacError) in
            let master = try live(handle)
            let size = max(requested, 0)
            guard var index = index(of: .handle(handle)) else { throw .nilHandle }
            let physical = Self.physical(size)
            if physical <= blocks[index].physical || physical <= room(at: index) {
                blocks[index].physical = physical
                blocks[index].logical = UInt32(size)
                return
            }
            guard !master.state.contains(.locked) else { throw .memoryFull }
            let address = try allocate(physical, owner: .pointer, logical: UInt32(size), keeping: handle)
            index = self.index(of: .handle(handle))!
            let old = blocks[index]
            // Copy and repoint before letting the old block go, so a refused write leaves it.
            do throws(MacError) {
                try memory.move(from: old.address, to: address, count: Int(old.logical))
                try memory.store32(address, at: handle)
            } catch {
                removeBlock(at: address)
                throw error
            }
            blocks.remove(at: index)
            let moved = self.index(at: address)!
            blocks[moved].owner = .handle(handle)
        }
    }

    /// EmptyHandle: frees the block, leaving the handle. memPurErr for a
    /// locked handle; nil is noErr.
    public func emptyHandle(_ handle: UInt32) throws(MacError) {
        try record { () throws(MacError) in
            guard handle != 0 else { return }
            let master = try live(handle)
            guard let index = index(of: .handle(handle)) else { return }
            guard !master.state.contains(.locked) else { throw .memoryPurgeLocked }
            try freeBlock(at: index, of: handle)
        }
    }

    /// ReallocateHandle: a new block of a size for the handle, its old one,
    /// if any, freed. memPurErr for a locked handle with a block.
    public func reallocateHandle(_ handle: UInt32, _ size: Int32) throws(MacError) {
        try record { () throws(MacError) in
            let master = try live(handle)
            guard size >= 0 else { throw .memorySize }
            if let index = index(of: .handle(handle)) {
                guard !master.state.contains(.locked) else { throw .memoryPurgeLocked }
                try freeBlock(at: index, of: handle)
            }
            let address = try allocate(Self.physical(size), owner: .handle(handle), logical: UInt32(size))
            do throws(MacError) {
                try memory.store32(address, at: handle)
            } catch {
                // The old block is gone; the handle is left empty, its master pointer nil.
                removeBlock(at: address)
                throw error
            }
        }
    }

    /// RecoverHandle: the handle whose block starts at an address.
    public func recoverHandle(_ address: UInt32) throws(MacError) -> UInt32 {
        try record { () throws(MacError) -> UInt32 in
            guard let index = index(at: address), case .handle(let handle) = blocks[index].owner else { throw .memoryAddress }
            return handle
        }
    }

    // MARK: State

    /// HGetState: nilHandleErr for a handle with no block, for which Mac
    /// OS 9.2.2's HGetState returned the error's low byte, 0x93.
    public func state(_ handle: UInt32) throws(MacError) -> State {
        try record { () throws(MacError) -> State in try withBlock(handle).state }
    }

    /// HSetState: the locked, purgeable and resource bits of a state.
    public func setState(_ handle: UInt32, _ state: State) throws(MacError) {
        try record { () throws(MacError) in
            _ = try withBlock(handle)
            masters[handle]!.state = state.intersection(.all)
        }
    }

    /// HLock, HUnlock, HPurge, HNoPurge, HSetRBit and HClrRBit:
    /// nilHandleErr for a handle with no block.
    public func update(_ handle: UInt32, setting set: State = [], clearing clear: State = []) throws(MacError) {
        try record { () throws(MacError) in
            _ = try withBlock(handle)
            masters[handle]!.state.subtract(clear)
            masters[handle]!.state.formUnion(set)
        }
    }

    // MARK: Identity

    /// The identity of a handle given out and not disposed of.
    public func handleID(_ handle: UInt32) -> HandleID? {
        guard let master = masters[handle], master.isLive else { return nil }
        return HandleID(handle: handle, generation: master.generation)
    }

    /// Whether an identity names a handle not disposed of.
    public func contains(_ id: HandleID) -> Bool { handleID(id.handle) == id }

    // MARK: Pointers

    /// NewPtr and NewPtrClear: a block that doesn't move.
    public func newPointer(_ size: Int32, clear: Bool = false) throws(MacError) -> UInt32 {
        try record { () throws(MacError) -> UInt32 in
            guard size >= 0 else { throw .memorySize }
            let address = try allocate(Self.physical(size), owner: .pointer, logical: UInt32(size))
            do throws(MacError) {
                if clear { try memory.zero(address, count: Int(size)) }
            } catch {
                removeBlock(at: address)
                throw error
            }
            return address
        }
    }

    /// DisposePtr: nil is noErr.
    public func disposePointer(_ address: UInt32) throws(MacError) {
        try record { () throws(MacError) in
            guard address != 0 else { return }
            blocks.remove(at: try pointer(address))
        }
    }

    /// GetPtrSize: memAZErr for nil, as Mac OS 9.2.2 gave.
    public func pointerSize(_ address: UInt32) throws(MacError) -> Int32 {
        try record { () throws(MacError) -> Int32 in
            guard address != 0 else { throw .memoryZone }
            return Int32(blocks[try pointer(address)].logical)
        }
    }

    /// SetPtrSize: grows or shrinks a pointer's block where it is;
    /// memFullErr if it can't grow there. A negative size is 0.
    public func setPointerSize(_ address: UInt32, _ requested: Int32) throws(MacError) {
        try record { () throws(MacError) in
            let index = try pointer(address)
            let size = max(requested, 0)
            let physical = Self.physical(size)
            guard physical <= blocks[index].physical || physical <= room(at: index) else { throw .memoryFull }
            blocks[index].physical = physical
            blocks[index].logical = UInt32(size)
        }
    }

    // MARK: The zone

    /// FreeMem: the free bytes, together.
    public var freeBytes: UInt32 {
        UInt32(range.count) - blocks.reduce(0) { $0 + $1.physical }
    }

    /// MaxBlock: the largest block compacting the zone would make room for.
    public var largestBlock: UInt32 {
        var largest: UInt32 = 0
        var start = range.lowerBound
        var movable: UInt32 = 0
        for block in blocks {
            if isMovable(block) {
                movable += block.physical
            } else {
                largest = max(largest, (block.address - start) - min(movable, block.address - start))
                start = block.address + block.physical
                movable = 0
            }
        }
        return max(largest, (range.upperBound - start) - min(movable, range.upperBound - start))
    }

    /// CompactMem: slides unlocked relocatable blocks down, giving the
    /// largest free block.
    @discardableResult
    public func compact() throws(MacError) -> UInt32 {
        try record { () throws(MacError) -> UInt32 in
            try compactBlocks()
            return UInt32(gaps().map(\.count).max() ?? 0)
        }
    }

    /// PurgeMem: purges purgeable, unlocked blocks, lowest first, until a
    /// free block of a size is there; memFullErr if one isn't after all.
    public func purge(needing size: Int32) throws(MacError) {
        try record { () throws(MacError) in
            let needed = Self.physical(max(size, 0))
            while firstFit(needed) == nil {
                guard try purgeOne(keeping: nil) else { throw .memoryFull }
            }
        }
    }

    /// MaxMem: purges every purgeable, unlocked block and compacts, giving
    /// the largest free block.
    @discardableResult
    public func maxMem() throws(MacError) -> UInt32 {
        try record { () throws(MacError) -> UInt32 in
            while try purgeOne(keeping: nil) {}
            try compactBlocks()
            return UInt32(gaps().map(\.count).max() ?? 0)
        }
    }

    // MARK: Blocks

    private static func physical(_ size: Int32) -> UInt32 { max(UInt32(size).aligned, alignment) }

    private func isMovable(_ block: Block) -> Bool {
        guard case .handle(let handle) = block.owner else { return false }
        return masters[handle].map { !$0.state.contains(.locked) } ?? false
    }

    private func index(of owner: Owner) -> Int? { blocks.firstIndex { $0.owner == owner } }

    private func index(at address: UInt32) -> Int? { blocks.firstIndex { $0.address == address } }

    private func pointer(_ address: UInt32) throws(MacError) -> Int {
        guard address != 0 else { throw .nilHandle }
        guard let index = index(at: address), blocks[index].owner == .pointer else { throw .memoryAddress }
        return index
    }

    /// The bytes a block could grow to where it is.
    private func room(at index: Int) -> UInt32 {
        let end = index + 1 < blocks.count ? blocks[index + 1].address : range.upperBound
        return end - blocks[index].address
    }

    /// The free ranges, by address.
    private func gaps() -> [Range<UInt32>] {
        var gaps: [Range<UInt32>] = []
        var cursor = range.lowerBound
        for block in blocks {
            if block.address > cursor { gaps.append(cursor ..< block.address) }
            cursor = block.address + block.physical
        }
        if range.upperBound > cursor { gaps.append(cursor ..< range.upperBound) }
        return gaps
    }

    private func firstFit(_ physical: UInt32) -> UInt32? {
        gaps().first { $0.count >= Int(physical) }?.lowerBound
    }

    /// Places a block: where it fits, else after compacting, else after
    /// purging. A handle being kept is not purged.
    private func allocate(_ physical: UInt32, owner: Owner, logical: UInt32, keeping kept: UInt32? = nil) throws(MacError) -> UInt32 {
        var compacted = false
        while true {
            if let address = firstFit(physical) {
                let block = Block(address: address, physical: physical, logical: logical, owner: owner)
                blocks.insert(block, at: blocks.firstIndex { $0.address > address } ?? blocks.endIndex)
                return address
            }
            if !compacted {
                try compactBlocks()
                compacted = true
                continue
            }
            guard try purgeOne(keeping: kept) else { throw .memoryFull }
            try compactBlocks()
        }
    }

    /// A fault partway through leaves every block recorded where its bytes are; a handle whose
    /// master pointer couldn't be written may point at where its block was.
    private func compactBlocks() throws(MacError) {
        var cursor = range.lowerBound
        for index in blocks.indices {
            let block = blocks[index]
            if isMovable(block), block.address > cursor, case .handle(let handle) = block.owner {
                try memory.move(from: block.address, to: cursor, count: Int(block.logical))
                blocks[index].address = cursor
                try memory.store32(cursor, at: handle)
            }
            cursor = blocks[index].address + blocks[index].physical
        }
    }

    /// Purges the lowest purgeable, unlocked block: false if there is none.
    private func purgeOne(keeping kept: UInt32?) throws(MacError) -> Bool {
        guard let index = blocks.firstIndex(where: { block in
            guard case .handle(let handle) = block.owner, handle != kept, let master = masters[handle] else { return false }
            return master.state.contains(.purgeable) && !master.state.contains(.locked)
        }), case .handle(let handle) = blocks[index].owner else { return false }
        purgeProc?(HandleID(handle: handle, generation: masters[handle]!.generation))
        // The proc may have changed the zone.
        guard let current = self.index(of: .handle(handle)) else { return true }
        try freeBlock(at: current, of: handle)
        return true
    }

    /// Frees a handle's block, and the state that went with it.
    private func freeBlock(at index: Int, of handle: UInt32) throws(MacError) {
        // The guest's master pointer first: if its memory refuses, nothing has changed.
        try memory.store32(0, at: handle)
        blocks.remove(at: index)
        masters[handle]?.state = []
    }

    /// Forgets a block just placed, after a write to it failed.
    private func removeBlock(at address: UInt32) {
        if let index = index(at: address) { blocks.remove(at: index) }
    }

    /// A handle's master, if the handle has a block: nilHandleErr if not.
    private func withBlock(_ handle: UInt32) throws(MacError) -> Master {
        let master = try live(handle)
        guard index(of: .handle(handle)) != nil else { throw .nilHandle }
        return master
    }

    // MARK: Master pointers

    private func live(_ handle: UInt32) throws(MacError) -> Master {
        guard handle != 0 else { throw .nilHandle }
        guard let master = masters[handle] else { throw .memoryAddress }
        guard master.isLive else { throw .memoryFreeBlock }
        return master
    }

    private func takeMaster() throws(MacError) -> UInt32 {
        if freeMasters.isEmpty {
            let count = Self.mastersPerBlock
            let address = try allocate(UInt32(count * 4), owner: .masters, logical: UInt32(count * 4))
            do throws(MacError) {
                try memory.zero(address, count: count * 4)
            } catch {
                removeBlock(at: address)
                throw error
            }
            for slot in (0 ..< count).reversed() {
                let handle = address + UInt32(slot * 4)
                masters[handle] = Master()
                freeMasters.append(handle)
            }
        }
        let handle = freeMasters.removeLast()
        masters[handle]!.isLive = true
        masters[handle]!.state = []
        return handle
    }

    private func releaseMaster(_ handle: UInt32) {
        masters[handle]!.isLive = false
        masters[handle]!.state = []
        masters[handle]!.generation &+= 1
        freeMasters.append(handle)
    }

    /// Runs a call, keeping its result as MemError.
    private func record<Result>(_ body: () throws(MacError) -> Result) throws(MacError) -> Result {
        do {
            let result = try body()
            memError = 0
            return result
        } catch {
            memError = Int16(truncatingIfNeeded: error.code)
            throw error
        }
    }
}

private extension UInt32 {
    /// Rounded up to the zone's alignment.
    var aligned: UInt32 { (self &+ HeapZone.alignment - 1) & ~(HeapZone.alignment - 1) }
}
