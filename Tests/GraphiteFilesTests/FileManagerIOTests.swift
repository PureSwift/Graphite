import Testing
import GraphiteCore
import GraphiteFiles

@Suite struct FileManagerIOTests {

    private let fromStart: UInt16 = 1, fromEnd: UInt16 = 2, fromMark: UInt16 = 3

    /// A FileSystem with a read-only catalog fork of "line one\rline two" open.
    private func open() throws -> (FileSystem, Int16) {
        let catalog = try SnapshotCatalog(volume: -101, name: "Disk", contents: [
            .file(.init(name: "Text", dataFork: Array("line one\rline two".utf8))),
        ])
        let files = FileSystem(defaultFolder: TemporaryFolder().path)
        let spec = FileSpec(volume: -101, parent: .root, name: "Text")
        return (files, try files.open(spec, in: catalog, fork: .data, permission: .read).reference)
    }

    private func read(_ param: IOParam, _ files: FileSystem) -> (bytes: [UInt8], outcome: FileManagerIO.Outcome) {
        switch FileManagerIO.read(param, in: files) {
        case .copy(let pending): return (pending.bytes, FileManagerIO.commit(pending))
        case .finished(let outcome): return ([], outcome)
        }
    }

    @Test func readsAdvanceTheMarkAndReportPartialEOF() throws {
        let (files, reference) = try open()
        var param = IOParam(reference: reference, buffer: 0x4000, requestCount: 4)
        let first = read(param, files)
        #expect(first.bytes == Array("line".utf8))
        #expect(first.outcome.result == .success)
        #expect(first.outcome.param.actualCount == 4 && first.outcome.param.positionOffset == 4)
        // Partial EOF: fewer bytes than asked, eofErr, and the actual count.
        param.requestCount = 100
        let rest = read(param, files)
        #expect(rest.bytes.count == 13)
        #expect(rest.outcome.result == .endOfFile)
        #expect(rest.outcome.param.actualCount == 13 && rest.outcome.param.positionOffset == 17)
        let atEnd = read(param, files)
        #expect(atEnd.outcome.result == .endOfFile && atEnd.outcome.param.actualCount == 0)
    }

    @Test func positioningModes() throws {
        let (files, reference) = try open()
        let fromEndRead = read(IOParam(reference: reference, requestCount: 3,
                                       positionMode: fromEnd, positionOffset: -3), files)
        #expect(fromEndRead.bytes == Array("two".utf8))
        let fromStartRead = read(IOParam(reference: reference, requestCount: 4,
                                         positionMode: fromStart, positionOffset: 5), files)
        #expect(fromStartRead.bytes == Array("one\r".utf8))
        let fromMarkRead = read(IOParam(reference: reference, requestCount: 4,
                                        positionMode: fromMark, positionOffset: 1), files)
        #expect(fromMarkRead.bytes == Array("ine ".utf8))
        // fsAtMark ignores ioPosOffset.
        let atMark = read(IOParam(reference: reference, requestCount: 3, positionMode: 0,
                                  positionOffset: 999), files)
        #expect(atMark.bytes == Array("two".utf8))
        let before = read(IOParam(reference: reference, requestCount: 1, positionMode: fromStart,
                                  positionOffset: -1), files)
        #expect(before.outcome.result == .position && before.outcome.param.actualCount == 0)
    }

    @Test func newlineModeStopsAfterTheCharacter() throws {
        let (files, reference) = try open()
        let mode = FileManagerIO.PositionModeBit.newline | 0x0D00
        let line = read(IOParam(reference: reference, requestCount: 100, positionMode: mode), files)
        #expect(line.bytes == Array("line one\r".utf8))
        // Stopping at the newline is not the end of the file.
        #expect(line.outcome.result == .success && line.outcome.param.actualCount == 9)
        let last = read(IOParam(reference: reference, requestCount: 100, positionMode: mode), files)
        #expect(last.bytes == Array("line two".utf8) && last.outcome.result == .endOfFile)
    }

    @Test func abandonedReadsLeaveTheMark() throws {
        let (files, reference) = try open()
        let param = IOParam(reference: reference, buffer: 0xDEAD_0000, requestCount: 4)
        guard case .copy(let pending) = FileManagerIO.read(param, in: files) else {
            Issue.record("Expected a read to copy")
            return
        }
        #expect(pending.destination == 0xDEAD_0000)
        // The host's copy into guest memory faulted.
        let outcome = FileManagerIO.abandon(pending, error: .parameter)
        #expect(outcome.result == .parameter && outcome.param.actualCount == 0)
        #expect(files.fork(reference)?.position == 0)
        // A read committed after another call moved the mark fails.
        guard case .copy(let stale) = FileManagerIO.read(param, in: files) else { return }
        _ = FileManagerIO.setPosition(IOParam(reference: reference, positionMode: fromStart, positionOffset: 2), in: files)
        #expect(FileManagerIO.commit(stale).result != .success)
        #expect(files.fork(reference)?.position == 2)
    }

    @Test func rejectedRequests() throws {
        let (files, reference) = try open()
        #expect(read(IOParam(reference: 999, requestCount: 1), files).outcome.result == .referenceNumber)
        #expect(read(IOParam(reference: reference, requestCount: -1), files).outcome.result == .parameter)
        let verify = IOParam(reference: reference, requestCount: 1, positionMode: FileManagerIO.PositionModeBit.readVerify)
        #expect(read(verify, files).outcome.result == .parameter)
        // Cache hints are ignored.
        let hinted = IOParam(reference: reference, requestCount: 1, positionMode: FileManagerIO.PositionModeBit.noCache)
        #expect(read(hinted, files).outcome.result == .success)
    }

    @Test func setAndGetPosition() throws {
        let (files, reference) = try open()
        let set = FileManagerIO.setPosition(IOParam(reference: reference, positionMode: fromStart, positionOffset: 6), in: files)
        #expect(set.result == .success && set.param.positionOffset == 6)
        // Past the end, the mark stops at the end with eofErr.
        let past = FileManagerIO.setPosition(IOParam(reference: reference, positionMode: fromEnd, positionOffset: 5), in: files)
        #expect(past.result == .endOfFile && past.param.positionOffset == 17)
        // Before the start, posErr and the mark stays.
        let before = FileManagerIO.setPosition(IOParam(reference: reference, positionMode: fromMark, positionOffset: -100), in: files)
        #expect(before.result == .position && files.fork(reference)?.position == 17)
        let get = FileManagerIO.getPosition(IOParam(reference: reference), in: files)
        #expect(get.result == .success && get.param.positionOffset == 17)
        #expect(FileManagerIO.getPosition(IOParam(reference: 999), in: files).result == .referenceNumber)
    }

    @Test func asynchronousCallsCompleteAtOnce() throws {
        let (files, reference) = try open()
        let param = IOParam(completion: 0x0800_1000, reference: reference, requestCount: 2)
        guard case .copy(let pending) = FileManagerIO.read(param, in: files, asynchronous: true) else {
            Issue.record("Expected a read to copy")
            return
        }
        #expect(FileManagerIO.commit(pending).completion == 0x0800_1000)
        // A synchronous call, or one with no routine, has none to call.
        #expect(FileManagerIO.getPosition(param, in: files).completion == nil)
        let none = IOParam(reference: reference)
        #expect(FileManagerIO.getPosition(none, in: files, asynchronous: true).completion == nil)
        let failed = FileManagerIO.read(IOParam(completion: 0x0800_1000, reference: 999), in: files, asynchronous: true)
        guard case .finished(let outcome) = failed else { return }
        #expect(outcome.completion == 0x0800_1000 && outcome.result == .referenceNumber)
    }

    // MARK: Writing and the end of file

    /// A FileSystem with a new, empty file open for reading and writing.
    private func openWritable(_ folder: TemporaryFolder) throws -> (FileSystem, Int16) {
        let files = FileSystem(defaultFolder: folder.path)
        let path = folder.path + "/Written"
        try files.createFile(at: path)
        return (files, try files.open(path, fork: .data, permission: .readWrite).reference)
    }

    private func contents(_ files: FileSystem, _ reference: Int16) -> [UInt8] {
        let read = read(IOParam(reference: reference, requestCount: 100, positionMode: fromStart), files)
        return read.bytes
    }

    @Test func writesAdvanceTheMarkAndExtendTheFork() throws {
        let folder = TemporaryFolder()
        let (files, reference) = try openWritable(folder)
        let first = FileManagerIO.write(IOParam(reference: reference, requestCount: 5),
                                        bytes: Array("hello".utf8), in: files)
        #expect(first.result == .success)
        #expect(first.param.actualCount == 5 && first.param.positionOffset == 5)
        // Over the end: the fork grows.
        let over = FileManagerIO.write(IOParam(reference: reference, requestCount: 4, positionMode: fromStart,
                                               positionOffset: 3), bytes: Array("p me".utf8), in: files)
        #expect(over.result == .success && over.param.positionOffset == 7)
        #expect(contents(files, reference) == Array("help me".utf8))
        // Past the end of file the mark cannot go: eofErr, nothing written.
        let past = FileManagerIO.write(IOParam(reference: reference, requestCount: 1, positionMode: fromEnd,
                                               positionOffset: 1), bytes: [0x21], in: files)
        #expect(past.result == .endOfFile && past.param.actualCount == 0)
        #expect(contents(files, reference) == Array("help me".utf8))
    }

    @Test func rejectedWrites() throws {
        let folder = TemporaryFolder()
        let (files, reference) = try openWritable(folder)
        #expect(FileManagerIO.write(IOParam(reference: 999, requestCount: 1), bytes: [1], in: files).result == .referenceNumber)
        #expect(FileManagerIO.write(IOParam(reference: reference, requestCount: -1), bytes: [], in: files).result == .parameter)
        // The bytes must be the ioReqCount the host read from ioBuffer.
        #expect(FileManagerIO.write(IOParam(reference: reference, requestCount: 2), bytes: [1], in: files).result == .parameter)
        let before = FileManagerIO.write(IOParam(reference: reference, requestCount: 1, positionMode: fromMark,
                                                 positionOffset: -1), bytes: [1], in: files)
        #expect(before.result == .position)
        // A read-only fork, such as a catalog's.
        let (readOnly, readOnlyReference) = try open()
        let denied = FileManagerIO.write(IOParam(reference: readOnlyReference, requestCount: 1), bytes: [1], in: readOnly)
        #expect(denied.result == .writePermission && denied.param.actualCount == 0)
        #expect(FileManagerIO.setEndOfFile(IOParam(reference: readOnlyReference, miscellaneous: 0), in: readOnly).result == .writePermission)
    }

    @Test func getAndSetEndOfFile() throws {
        let folder = TemporaryFolder()
        let (files, reference) = try openWritable(folder)
        _ = FileManagerIO.write(IOParam(reference: reference, requestCount: 7), bytes: Array("help me".utf8), in: files)
        let eof = FileManagerIO.getEndOfFile(IOParam(reference: reference), in: files)
        #expect(eof.result == .success && eof.param.miscellaneous == 7)
        // ioMisc is among the fields written back for PBGetEOF only.
        #expect(eof.resultFields.map(\.offset) == [16, 28, 40, 46])
        #expect(FileManagerIO.getPosition(IOParam(reference: reference), in: files).resultFields.map(\.offset) == [16, 40, 46])
        // Cutting it short moves a mark past the new end back to it.
        #expect(FileManagerIO.setEndOfFile(IOParam(reference: reference, miscellaneous: 4), in: files).result == .success)
        #expect(files.fork(reference)?.position == 4)
        #expect(contents(files, reference) == Array("help".utf8))
        // Extending fills with zeros and leaves the mark.
        _ = FileManagerIO.setPosition(IOParam(reference: reference, positionMode: fromStart, positionOffset: 2), in: files)
        #expect(FileManagerIO.setEndOfFile(IOParam(reference: reference, miscellaneous: 6), in: files).result == .success)
        #expect(files.fork(reference)?.position == 2)
        #expect(contents(files, reference) == Array("help".utf8) + [0, 0])
        let negative = FileManagerIO.setEndOfFile(IOParam(reference: reference, miscellaneous: UInt32(bitPattern: -1)), in: files)
        #expect(negative.result == .position)
        #expect(FileManagerIO.getEndOfFile(IOParam(reference: 999), in: files).result == .referenceNumber)
    }

    @Test func readsPositionedPastTheEndFail() throws {
        let (files, reference) = try open()
        let past = read(IOParam(reference: reference, requestCount: 1, positionMode: fromEnd, positionOffset: 1), files)
        #expect(past.outcome.result == .endOfFile && past.outcome.param.actualCount == 0)
        #expect(files.fork(reference)?.position == 0)
    }
}
