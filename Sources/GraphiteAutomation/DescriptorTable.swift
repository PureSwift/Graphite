// The descriptors a program holds, each behind an opaque identity: a slot
// and the slot's generation. Disposing of a descriptor frees its slot and
// moves the slot to its next generation, so an identity kept past its
// descriptor's disposal, as a guest's AEDesc can keep a handle the Memory
// Manager has since reused, names nothing rather than whatever took the slot
// after it.
//
// A descriptor is the program's own, which it disposes of, or borrowed: an
// event and reply the Apple Event Manager lends a handler for the length of
// a call. A handler may read and change what it borrows, but it is the
// lender that ends the loan and takes the descriptor back; AEDisposeDesc of
// a borrowed descriptor, as of any, reports noErr and leaves it be.

import Synchronization
import GraphiteCore

/// A descriptor's identity in a DescriptorTable.
public struct DescriptorID: Hashable, Sendable, CustomStringConvertible {

    public var slot: UInt32

    public var generation: UInt32

    public init(slot: UInt32, generation: UInt32) {
        self.slot = slot
        self.generation = generation
    }

    public var description: String { "#\(slot).\(generation)" }
}

public final class DescriptorTable: Sendable {

    /// Who disposes of a descriptor.
    public enum Ownership: Hashable, Sendable {
        /// The program, with AEDisposeDesc.
        case owned
        /// The lender, by ending the loan.
        case borrowed
    }

    private struct Slot {
        var generation: UInt32 = 0
        var descriptor: Descriptor?
        var ownership: Ownership = .owned
    }

    private struct State {
        var slots: [Slot] = []
        var free: [UInt32] = []
        var live = 0
    }

    private let state = Mutex(State())

    public init() {}

    /// The descriptors held, owned and borrowed.
    public var count: Int { state.withLock { $0.live } }

    /// Holds a descriptor, giving its new identity.
    public func insert(_ descriptor: Descriptor, ownership: Ownership = .owned) -> DescriptorID {
        state.withLock { state in
            let slot: UInt32
            if let reused = state.free.popLast() {
                slot = reused
            } else {
                slot = UInt32(state.slots.count)
                state.slots.append(Slot())
            }
            state.slots[Int(slot)].descriptor = descriptor
            state.slots[Int(slot)].ownership = ownership
            state.live += 1
            return DescriptorID(slot: slot, generation: state.slots[Int(slot)].generation)
        }
    }

    /// Lends a descriptor, as to an event handler: the program may use it
    /// until `endLoan` takes it back.
    public func lend(_ descriptor: Descriptor) -> DescriptorID {
        insert(descriptor, ownership: .borrowed)
    }

    /// The descriptor an identity names: errAENotAEDesc for one disposed
    /// of, or never given.
    public func descriptor(_ id: DescriptorID) throws(MacError) -> Descriptor {
        let found = state.withLock { state in Self.index(id, in: state).flatMap { state.slots[$0].descriptor } }
        guard let found else { throw .notDescriptor }
        return found
    }

    /// Whether an identity names a descriptor held.
    public func contains(_ id: DescriptorID) -> Bool {
        state.withLock { Self.index(id, in: $0) != nil }
    }

    /// Who disposes of a held descriptor: nil for an identity that names
    /// none.
    public func ownership(_ id: DescriptorID) -> Ownership? {
        state.withLock { state in Self.index(id, in: state).map { state.slots[$0].ownership } }
    }

    /// Changes a held descriptor, as AEPutParamDesc or AEPutDesc do:
    /// errAENotAEDesc for an identity that names none. What the change
    /// throws leaves the descriptor as the change left it.
    public func update<Result>(_ id: DescriptorID,
                               _ body: (inout Descriptor) throws(MacError) -> Result) throws(MacError) -> Result {
        let outcome: Swift.Result<Result, MacError> = state.withLock { state in
            guard let index = Self.index(id, in: state), var descriptor = state.slots[index].descriptor else {
                return .failure(.notDescriptor)
            }
            state.slots[index].descriptor = nil
            defer { state.slots[index].descriptor = descriptor }
            do throws(MacError) {
                return .success(try body(&descriptor))
            } catch {
                return .failure(error)
            }
        }
        return try outcome.get()
    }

    /// Replaces a held descriptor.
    public func replace(_ id: DescriptorID, with descriptor: Descriptor) throws(MacError) {
        try update(id) { $0 = descriptor }
    }

    /// AEDuplicateDesc: a copy the program owns.
    public func duplicate(_ id: DescriptorID) throws(MacError) -> DescriptorID {
        insert(try descriptor(id))
    }

    /// AEDisposeDesc: frees an owned descriptor's slot, giving the
    /// descriptor. A borrowed descriptor stays until its loan ends, and
    /// gives nil. errAENotAEDesc for an identity that names none.
    @discardableResult
    public func dispose(_ id: DescriptorID) throws(MacError) -> Descriptor? {
        let outcome: Swift.Result<Descriptor?, MacError> = state.withLock { state in
            guard let index = Self.index(id, in: state) else { return .failure(.notDescriptor) }
            guard state.slots[index].ownership == .owned else { return .success(nil) }
            return .success(Self.free(index, in: &state))
        }
        return try outcome.get()
    }

    /// Ends a loan, giving the descriptor back as the program left it:
    /// errAENotAEDesc for an identity that names none, paramErr for one the
    /// program owns.
    public func endLoan(_ id: DescriptorID) throws(MacError) -> Descriptor {
        let outcome: Swift.Result<Descriptor, MacError> = state.withLock { state in
            guard let index = Self.index(id, in: state) else { return .failure(.notDescriptor) }
            guard state.slots[index].ownership == .borrowed else { return .failure(.parameter) }
            return .success(Self.free(index, in: &state))
        }
        return try outcome.get()
    }

    /// Frees every slot, as when the program quits: no identity given
    /// before names anything after.
    public func removeAll() {
        state.withLock { state in
            for index in state.slots.indices where state.slots[index].descriptor != nil {
                _ = Self.free(index, in: &state)
            }
        }
    }

    // MARK: Slots

    private static func index(_ id: DescriptorID, in state: State) -> Int? {
        let index = Int(id.slot)
        guard index < state.slots.count, state.slots[index].generation == id.generation,
              state.slots[index].descriptor != nil else { return nil }
        return index
    }

    private static func free(_ index: Int, in state: inout State) -> Descriptor {
        let descriptor = state.slots[index].descriptor ?? .null
        state.slots[index].descriptor = nil
        state.slots[index].ownership = .owned
        state.slots[index].generation &+= 1
        state.free.append(UInt32(index))
        state.live -= 1
        return descriptor
    }
}
