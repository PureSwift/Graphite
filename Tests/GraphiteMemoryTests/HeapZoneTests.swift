import Testing
import GraphiteCore
import GraphiteMemory

@Suite struct HeapZoneTests {

    /// A 4 KB zone at 0x1000.
    private func zone(size: Int = 4096) -> (HeapZone, ByteGuestMemory) {
        let memory = ByteGuestMemory(base: 0x1000, count: size)
        return (HeapZone(memory: memory, range: 0x1000 ..< 0x1000 + UInt32(size)), memory)
    }

    @Test func handlesPointToTheirBlocks() throws {
        let (zone, memory) = zone()
        let handle = try zone.newHandle(10, clear: true)
        let block = try memory.load32(handle)
        #expect(block != 0 && block % HeapZone.alignment == 0)
        #expect(try zone.handleSize(handle) == 10)
        #expect(try memory.read(block, count: 10) == [UInt8](repeating: 0, count: 10))
        #expect(try zone.recoverHandle(block) == handle)
        #expect(zone.memError == 0)
        // The master pointers' own block, and the handle's.
        #expect(zone.freeBytes == 4096 - 256 - 16)
    }

    @Test func sizesAndErrors() throws {
        let (zone, _) = zone()
        #expect(throws: MacError.memorySize) { try zone.newHandle(-1) }
        #expect(zone.memError == -116)
        #expect(throws: MacError.memoryFull) { try zone.newHandle(5000) }
        #expect(zone.memError == -108)
        #expect(throws: MacError.nilHandle) { try zone.handleSize(0) }
        #expect(throws: MacError.memoryAddress) { try zone.handleSize(0x1234) }
        let handle = try zone.newHandle(0)
        #expect(try zone.handleSize(handle) == 0)
        try zone.disposeHandle(handle)
        #expect(throws: MacError.memoryFreeBlock) { try zone.handleSize(handle) }
    }

    @Test func emptyHandlesHaveNoBlock() throws {
        let (zone, memory) = zone()
        let handle = try zone.newEmptyHandle()
        #expect(try memory.load32(handle) == 0)
        #expect(throws: MacError.nilHandle) { try zone.handleSize(handle) }
        try zone.reallocateHandle(handle, 12)
        #expect(try memory.load32(handle) != 0 && zone.handleSize(handle) == 12)
        try zone.update(handle, setting: .locked)
        #expect(throws: MacError.memoryPurgeLocked) { try zone.emptyHandle(handle) }
        #expect(throws: MacError.memoryPurgeLocked) { try zone.reallocateHandle(handle, 4) }
        try zone.update(handle, clearing: .locked)
        try zone.emptyHandle(handle)
        #expect(try memory.load32(handle) == 0)
    }

    @Test func statesKeepTheirBits() throws {
        let (zone, _) = zone()
        let handle = try zone.newHandle(4)
        try zone.update(handle, setting: [.locked, .purgeable, .resource])
        #expect(try zone.state(handle).rawValue == 0xE0)
        try zone.setState(handle, HeapZone.State(rawValue: 0xFF))
        #expect(try zone.state(handle).rawValue == 0xE0)
        try zone.update(handle, clearing: .locked)
        #expect(try zone.state(handle) == [.purgeable, .resource])
    }

    @Test func growingMovesOnlyUnlockedBlocks() throws {
        let (zone, memory) = zone()
        let handle = try zone.newHandle(8)
        try memory.write(Array(1 ... 8), at: memory.load32(handle))
        let blocker = try zone.newPointer(8)
        try zone.update(handle, setting: .locked)
        #expect(throws: MacError.memoryFull) { try zone.setHandleSize(handle, 100) }
        try zone.update(handle, clearing: .locked)
        let before = try memory.load32(handle)
        try zone.setHandleSize(handle, 100)
        let after = try memory.load32(handle)
        #expect(after != before && after > blocker)
        #expect(try memory.read(after, count: 8) == Array(1 ... 8))
        // Shrinking stays put.
        try zone.setHandleSize(handle, 4)
        #expect(try memory.load32(handle) == after && zone.handleSize(handle) == 4)
    }

    @Test func compactionSlidesUnlockedBlocksDown() throws {
        let (zone, memory) = zone(size: 1024)
        // 256 bytes of master pointers, then three 200-byte handles.
        let handles = try (0 ..< 3).map { _ in try zone.newHandle(200) }
        try memory.write([7], at: memory.load32(handles[2]))
        try zone.disposeHandle(handles[0])
        try zone.disposeHandle(handles[1])
        #expect(zone.largestBlock == 400 + 168)
        // No free run is 500 bytes long until the last handle moves down.
        let big = try zone.newHandle(500)
        #expect(try memory.load32(handles[2]) == 0x1000 + 256)
        #expect(try memory.read(memory.load32(handles[2]), count: 1) == [7])
        #expect(try zone.handleSize(big) == 500)
    }

    @Test func purgingMakesRoomAndTellsTheOwner() throws {
        let (zone, memory) = zone(size: 1024)
        let cache = try zone.newHandle(600)
        try zone.update(cache, setting: [.purgeable, .resource])
        var purged: [HandleID] = []
        zone.purgeProc = { purged.append($0) }
        let handle = try zone.newHandle(400)
        #expect(purged == [zone.handleID(cache)])
        #expect(try memory.load32(cache) == 0)
        #expect(throws: MacError.nilHandle) { try zone.handleSize(cache) }
        // A locked purgeable block stays.
        try zone.reallocateHandle(cache, 300)
        try zone.update(cache, setting: .locked)
        #expect(throws: MacError.memoryFull) { try zone.purge(needing: 600) }
        try zone.disposeHandle(handle)
    }

    @Test func masterPointersAreReusedInLaterGenerations() throws {
        let (zone, _) = zone()
        let first = try zone.newHandle(4)
        let id = try #require(zone.handleID(first))
        try zone.disposeHandle(first)
        #expect(!zone.contains(id))
        let second = try zone.newHandle(4)
        #expect(second == first)
        #expect(zone.handleID(second)?.generation == id.generation + 1)
        #expect(!zone.contains(id))
        // A full block of master pointers brings another.
        let more = try (0 ..< HeapZone.mastersPerBlock).map { _ in try zone.newEmptyHandle() }
        #expect(Set(more).count == HeapZone.mastersPerBlock && !more.contains(second))
    }

    @Test func disposingAResourceTellsItsOwner() throws {
        let (zone, _) = zone()
        let handle = try zone.newHandle(4)
        try zone.update(handle, setting: .resource)
        var disposed: [HandleID] = []
        zone.resourceDisposed = { disposed.append($0) }
        let id = zone.handleID(handle)
        try zone.disposeHandle(handle)
        #expect(disposed == [id])
    }

    @Test func pointersStayPut() throws {
        let (zone, _) = zone()
        let pointer = try zone.newPointer(9, clear: true)
        #expect(try zone.pointerSize(pointer) == 9)
        try zone.setPointerSize(pointer, 3)
        #expect(try zone.pointerSize(pointer) == 3)
        _ = try zone.newPointer(8)
        #expect(throws: MacError.memoryFull) { try zone.setPointerSize(pointer, 100) }
        #expect(try zone.pointerSize(pointer) == 3)
        try zone.setPointerSize(pointer, -1)
        #expect(try zone.pointerSize(pointer) == 0)
        #expect(throws: MacError.memoryAddress) { try zone.recoverHandle(pointer) }
        try zone.disposePointer(pointer)
        #expect(throws: MacError.memoryAddress) { try zone.pointerSize(pointer) }
        #expect(throws: MacError.memorySize) { try zone.newPointer(-1) }
    }

    /// As Mac OS 9.2.2 did (ReferenceTests/Retro68,
    /// MemoryManager-macos-9.2.2-ppc.txt).
    @Test func matchesMacOS9() throws {
        let (zone, memory) = zone()
        // A negative size is 0 to SetHandleSize, but memSCErr to NewHandle.
        let handle = try zone.newHandle(7)
        try zone.setHandleSize(handle, -1)
        #expect(try zone.handleSize(handle) == 0 && memory.load32(handle) != 0)
        #expect(throws: MacError.memoryFull) { try zone.setHandleSize(handle, .max) }
        #expect(try zone.handleSize(handle) == 0)
        // A handle with no block has no state.
        try zone.update(handle, setting: [.purgeable, .resource])
        try zone.emptyHandle(handle)
        #expect(throws: MacError.nilHandle) { try zone.state(handle) }
        #expect(throws: MacError.nilHandle) { try zone.update(handle, setting: .locked) }
        #expect(throws: MacError.nilHandle) { try zone.update(handle, clearing: .locked) }
        #expect(throws: MacError.nilHandle) { try zone.setHandleSize(handle, 10) }
        #expect(zone.memError == -109)
        // Given a block again, it starts with none set.
        try zone.reallocateHandle(handle, 12)
        #expect(try zone.state(handle) == [])
        // Nil.
        #expect(throws: MacError.nilHandle) { try zone.handleSize(0) }
        #expect(throws: MacError.nilHandle) { try zone.update(0, setting: .locked) }
        #expect(throws: MacError.nilHandle) { try zone.state(0) }
        #expect(throws: MacError.nilHandle) { try zone.setHandleSize(0, 4) }
        try zone.emptyHandle(0)
        try zone.disposeHandle(0)
        try zone.disposePointer(0)
        #expect(zone.memError == 0)
        #expect(throws: MacError.memoryZone) { try zone.pointerSize(0) }
        // Pointers of no bytes.
        #expect(try zone.pointerSize(zone.newPointer(0)) == 0)
    }
}
