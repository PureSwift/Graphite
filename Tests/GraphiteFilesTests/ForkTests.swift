import Testing
import GraphiteCore
import GraphiteFiles

@Suite struct ForkTests {

    private func read(_ fork: Fork, _ count: Int, from position: ForkPosition? = nil) throws -> [UInt8] {
        var buffer = [UInt8](repeating: 0, count: count)
        let got = try buffer.withUnsafeMutableBytes { try fork.read(into: $0, from: position) }
        return Array(buffer[0 ..< got])
    }

    private func write(_ fork: Fork, _ bytes: [UInt8], at position: ForkPosition? = nil) throws {
        try bytes.withUnsafeBytes { _ = try fork.write($0, at: position) }
    }

    @Test func snapshotForkReferences() throws {
        let files = FileSystem(defaultFolder: TemporaryFolder().path)
        let first = try files.openSnapshot([1, 2, 3], fork: .data)
        let second = try files.openSnapshot([4, 5], fork: .resource, permission: .current)
        #expect(files.fork(first.reference) === first.fork)
        #expect(try read(first.fork, 2) == [1, 2])
        #expect(second.fork.position == 0)
        #expect(try read(second.fork, 4) == [4, 5])
        #expect(throws: MacError.writePermission) { try write(first.fork, [9]) }
        #expect(throws: MacError.permission) { try files.openSnapshot([], fork: .data, permission: .write) }
        try files.close(first.reference)
        let replacement = try files.openSnapshot([], fork: .data)
        #expect(replacement.reference == first.reference)
        try files.close(replacement.reference)
        try files.close(second.reference)
    }

    @Test func preparedReadsCommitOnlyWhenCurrent() throws {
        let fork = try Fork(snapshot: [10, 20, 30], kind: .data)
        let abandoned = try fork.prepareRead(count: 2)
        #expect(abandoned.bytes == [10, 20])
        #expect(fork.position == 0)
        let partial = try fork.prepareRead(count: 5, from: .start(1))
        #expect(partial.bytes == [20, 30])
        #expect(partial.reachedEOF)
        try fork.commitRead(partial)
        #expect(fork.position == 3)
        #expect(throws: MacError.parameter) { try fork.commitRead(abandoned) }
        #expect(throws: MacError.parameter) { try fork.commitRead(partial) }
        let empty = try fork.prepareRead(count: 0)
        #expect(!empty.reachedEOF)
        try fork.commitRead(empty)
        let pastEnd = try fork.prepareRead(count: 1, from: .start(8))
        #expect(pastEnd.bytes.isEmpty && pastEnd.reachedEOF)
        try fork.commitRead(pastEnd)
        #expect(fork.position == 8)
        #expect(throws: MacError.position) { try fork.prepareRead(count: 1, from: .mark(Int64.max)) }
        #expect(throws: MacError.parameter) { try fork.prepareRead(count: -1) }
        let other = try Fork(snapshot: [], kind: .data)
        let pending = try fork.prepareRead(count: 1)
        #expect(throws: MacError.parameter) { try other.commitRead(pending) }
        try fork.close()
        #expect(throws: MacError.fileNotOpen) { try fork.commitRead(pending) }
    }

    @Test func preparedDescriptorReadDoesNotAdvanceUntilCommit() throws {
        let folder = TemporaryFolder()
        folder.write("File", [1, 2, 3, 4])
        let fork = try Fork(path: folder.path("File"), kind: .data, permission: .readWrite)
        let pending = try fork.prepareRead(count: 3, from: .start(1))
        #expect(pending.bytes == [2, 3, 4])
        #expect(fork.position == 0)
        try fork.seek(.start(1))
        #expect(throws: MacError.parameter) { try fork.commitRead(pending) }
        let current = try fork.prepareRead(count: 2)
        try fork.commitRead(current)
        #expect(fork.position == 3)
        try fork.close()
    }

    @Test func dataForks() throws {
        let folder = TemporaryFolder()
        folder.write("File", Array(0 ..< 10))
        let files = FileSystem(defaultFolder: folder.path)
        let (reference, fork) = try files.open(folder.path("File"), fork: .data, permission: .readWrite)
        #expect(reference >= 2)
        #expect(files.fork(reference) === fork)
        #expect(fork.size == 10)
        #expect(try read(fork, 4) == [0, 1, 2, 3])
        #expect(fork.position == 4)
        #expect(try read(fork, 2, from: .end(-2)) == [8, 9])
        // Past the end: what there is.
        #expect(try read(fork, 4, from: .start(8)) == [8, 9])
        try write(fork, [0xAA, 0xBB], at: .start(10))
        #expect(fork.size == 12)
        try fork.setSize(5)
        #expect(fork.size == 5)
        #expect(throws: MacError.position) { try fork.seek(.start(-1)) }
        try files.close(reference)
        #expect(files.fork(reference) == nil)
        #expect(throws: MacError.referenceNumber) { try files.close(reference) }
        #expect(folder.read("File") == [0, 1, 2, 3, 4])
    }

    @Test func readOnlyForksDontWrite() throws {
        let folder = TemporaryFolder()
        folder.write("File", [1])
        let fork = try Fork(path: folder.path("File"), kind: .data, permission: .read)
        #expect(throws: MacError.writePermission) { try write(fork, [2]) }
    }

    @Test func missingFilesHaveNoForks() {
        let folder = TemporaryFolder()
        #expect(throws: MacError.fileNotFound) { try Fork(path: folder.path("None"), kind: .data, permission: .read) }
        #expect(throws: MacError.fileNotFound) { try Fork(path: folder.path("None"), kind: .resource, permission: .read) }
    }

    @Test func resourceForksFromAppleDoubleFiles() throws {
        let folder = TemporaryFolder()
        folder.write("File", [])
        var double = AppleDouble()
        double.finderInfo = FinderInfo(type: "APPL", creator: "ABCD")
        double.resourceFork = [1, 2, 3]
        folder.write("._File", double.bytes)
        let fork = try Fork(path: folder.path("File"), kind: .resource, permission: .readWrite)
        #expect(fork.size == 3)
        #expect(try read(fork, 10) == [1, 2, 3])
        try write(fork, [4, 5])
        try fork.close()
        let written = try AppleDouble(bytes: try #require(folder.read("._File")))
        #expect(written.resourceFork == [1, 2, 3, 4, 5])
        // The Finder info is kept.
        #expect(written.finderInfo?.creator == "ABCD")
    }

    @Test func aResourceForkWrittenToAFileWithNoneIsMade() throws {
        let folder = TemporaryFolder()
        folder.write("File", [9])
        let fork = try Fork(path: folder.path("File"), kind: .resource, permission: .readWrite)
        #expect(fork.size == 0)
        try write(fork, [7, 7])
        try fork.flush()
        #expect(try AppleDouble(bytes: try #require(folder.read("._File"))).resourceFork == [7, 7])
        #expect(folder.read("File") == [9])
    }

    @Test func resourceForksFromRsrcFiles() throws {
        let folder = TemporaryFolder()
        folder.write("Game", [])
        folder.write("Game.rsrc", [5, 6])
        let fork = try Fork(path: folder.path("Game"), kind: .resource, permission: .readWrite)
        #expect(try read(fork, 10) == [5, 6])
        try write(fork, [8], at: .start(0))
        try fork.close()
        #expect(folder.read("Game.rsrc") == [8, 6])
        #expect(!folder.exists("._Game"))
    }

    @Test func rsrcFilesMayBeAppleDouble() throws {
        let folder = TemporaryFolder()
        folder.write("Game", [])
        var double = AppleDouble()
        double.resourceFork = [3, 1, 4]
        folder.write("Game.rsrc", double.bytes)
        let fork = try Fork(path: folder.path("Game"), kind: .resource, permission: .read)
        #expect(try read(fork, 10) == [3, 1, 4])
    }

    @Test func permissionBytes() {
        #expect(ForkPermission(0) == .current)
        #expect(ForkPermission(1) == .read)
        #expect(ForkPermission(2) == .write)
        #expect(ForkPermission(3) == .readWrite)
        #expect(ForkPosition(mode: 0, offset: 9) == .mark(0))
        #expect(ForkPosition(mode: 1, offset: 9) == .start(9))
        #expect(ForkPosition(mode: 2, offset: -1) == .end(-1))
        #expect(ForkPosition(mode: 3, offset: 2) == .mark(2))
    }
}
