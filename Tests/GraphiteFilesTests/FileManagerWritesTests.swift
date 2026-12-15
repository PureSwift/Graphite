import Testing
import Foundation
import GraphiteCore
import GraphiteFiles

// Foundation on macOS has a type of this name.
private typealias FourCharCode = GraphiteCore.FourCharCode

/// FSpDirCreate, FSpCreate, FSpDelete, FSpRename, FSpCatMove and the locks,
/// replayed against what Mac OS 9.2.2 answered (ReferenceTests/Retro68,
/// FileManagerWritesCapture.c): each call's result is the number the capture
/// has after its label.
@Suite struct FileManagerWritesTests {

    private static let capture: [String] = {
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
            .deletingLastPathComponent().deletingLastPathComponent()
        let data = try! Data(contentsOf: root.appendingPathComponent("ReferenceTests/Retro68/FileManagerWrites-macos-9.2.2-ppc.txt"))
        return String(decoding: data, as: UTF8.self).split(separator: "\r").map(String.init)
    }()

    /// The result the capture has for a label.
    private func captured(_ label: String) -> Int32? {
        for line in Self.capture where line.hasPrefix(label + " -> ") {
            return Int32(line.dropFirst(label.count + 4).prefix { $0 != " " })
        }
        return nil
    }

    /// Runs a call and compares its result with the capture's.
    private func check(_ label: String, sourceLocation: SourceLocation = #_sourceLocation,
                       _ call: () throws -> Void) {
        let expected = captured(label)
        #expect(expected != nil, "no capture line for \(label)", sourceLocation: sourceLocation)
        var code: Int32 = 0
        do { try call() } catch { code = (error as? MacError)?.code ?? -1 }
        #expect(code == expected, "\(label)", sourceLocation: sourceLocation)
    }

    private func same(_ count: Int, _ byte: Character) -> PascalString {
        PascalString(String(repeating: byte, count: count))!
    }

    @Test func createsAndDeletesAsMacOSDoes() throws {
        let folder = TemporaryFolder()
        let files = folder.fileSystem()
        let root = try #require(files.directoryID(ofFolder: folder.path))
        func spec(_ parent: DirectoryID, _ name: PascalString) -> FileSpec {
            FileSpec(volume: files.volume.reference, parent: parent, name: name)
        }

        // An ID no file system gives a folder: a small one may be a folder's
        // somewhere on the disk.
        let missing = DirectoryID(0xFFFF_FFFE)

        // Folders.
        check("DirCreate Alpha") { _ = try files.createDirectory(spec(root, "Alpha")) }
        check("DirCreate Beta") { _ = try files.createDirectory(spec(root, "Beta")) }
        check("DirCreate Alpha again") { _ = try files.createDirectory(spec(root, "Alpha")) }
        check("DirCreate alpha lower case") { _ = try files.createDirectory(spec(root, "alpha")) }
        check("DirCreate empty name") { _ = try files.createDirectory(spec(root, "")) }
        check("DirCreate colon in name") { _ = try files.createDirectory(spec(root, "a:b")) }
        check("DirCreate 31 bytes") { _ = try files.createDirectory(spec(root, same(31, "x"))) }
        check("DirCreate 32 bytes") { _ = try files.createDirectory(spec(root, same(32, "x"))) }
        check("DirCreate in missing folder") { _ = try files.createDirectory(spec(missing, "Gamma")) }
        check("DirCreate on a bad volume") {
            _ = try files.createDirectory(FileSpec(volume: -1234, parent: root, name: "Gamma"))
        }

        // Files.
        let type = FourCharCode(0x4441_5441), creator = FourCharCode(0x4772_7068)
        check("Create File1") { try files.createFile(spec(root, "File1"), creator: creator, type: type) }
        check("Create File1 again") { try files.createFile(spec(root, "File1"), creator: creator, type: type) }
        check("Create file1 lower case") { try files.createFile(spec(root, "file1"), creator: creator, type: type) }
        check("Create over a folder") { try files.createFile(spec(root, "Alpha"), creator: creator, type: type) }
        check("Create empty name") { try files.createFile(spec(root, ""), creator: creator, type: type) }
        check("Create colon in name") { try files.createFile(spec(root, "a:b"), creator: creator, type: type) }
        check("Create in missing folder") {
            try files.createFile(spec(missing, "File9"), creator: creator, type: type)
        }
        let info = try files.catalogInfo(at: folder.path + "/File1")
        #expect(info.finderInfo.type == type && info.finderInfo.creator == creator)
        #expect(try files.contents(ofFolder: folder.path).count == 4)

        // Open forks and locks.
        try files.createFile(spec(root, "File3"), creator: creator, type: type)
        let open = try files.open(folder.path + "/File3", fork: .data, permission: .read)
        check("Delete File3 while open") { try files.delete(spec(root, "File3")) }
        check("Rename File3 while open") { _ = try files.rename(spec(root, "File3"), to: "File3b") }
        try files.close(open.reference)
        check("Delete File3b after closing") { try files.delete(spec(root, "File3b")) }

        try files.createFile(spec(root, "File2"), creator: creator, type: type)
        check("SetFLock File2") { try files.lock(spec(root, "File2")) }
        #expect(try files.catalogInfo(at: folder.path + "/File2").isLocked)
        check("Delete File2 locked") { try files.delete(spec(root, "File2")) }
        check("Rename File2 locked") { _ = try files.rename(spec(root, "File2"), to: "File2b") }
        check("RstFLock File2") { try files.unlock(spec(root, "File2")) }
        check("RstFLock File2 again") { try files.unlock(spec(root, "File2")) }
        check("Rename File2 to File2b") { _ = try files.rename(spec(root, "File2"), to: "File2b") }
        check("Rename File2 again (gone)") { _ = try files.rename(spec(root, "File2"), to: "File2c") }

        // Renames.
        let b = spec(root, "File2b")
        check("Rename File2b onto File1") { _ = try files.rename(b, to: "File1") }
        check("Rename File2b onto file1") { _ = try files.rename(b, to: "file1") }
        check("Rename File2b to the same name") { _ = try files.rename(b, to: "File2b") }
        check("Rename File2b to FILE2B (case only)") { _ = try files.rename(b, to: "FILE2B") }
        let upper = spec(root, "FILE2B")
        check("Rename to an empty name") { _ = try files.rename(upper, to: "") }
        check("Rename to a colon name") { _ = try files.rename(upper, to: "a:b") }
        check("Rename to a 32 byte name") { _ = try files.rename(upper, to: same(32, "x")) }
        check("Rename to a 31 byte name") { _ = try files.rename(upper, to: same(31, "y")) }

        // Moves.
        let betaID = try #require(files.directoryID(ofFolder: folder.path + "/Beta"))
        let alphaID = try #require(files.directoryID(ofFolder: folder.path + "/Alpha"))
        let beta = spec(root, "Beta"), alpha = spec(root, "Alpha")
        check("CatMove File1 into Beta") { _ = try files.catMove(spec(root, "File1"), into: beta) }
        #expect(try files.contents(ofFolder: folder.path + "/Beta") == ["File1"])
        check("CatMove File1 into the folder it is in") { _ = try files.catMove(spec(betaID, "File1"), into: beta) }
        try files.createFile(spec(root, "Dup"), creator: creator, type: type)
        try files.createFile(spec(betaID, "Dup"), creator: creator, type: type)
        check("CatMove Dup into Beta, which has a Dup") { _ = try files.catMove(spec(root, "Dup"), into: beta) }
        try files.createFile(spec(root, "File1b"), creator: creator, type: type)
        check("CatMove File1 into a file") { _ = try files.catMove(spec(betaID, "File1"), into: spec(root, "File1b")) }
        check("CatMove Beta into itself") { _ = try files.catMove(beta, into: beta) }
        check("CatMove Beta into Alpha") { _ = try files.catMove(beta, into: alpha) }
        #expect(try files.contents(ofFolder: folder.path + "/Alpha") == ["Beta"])
        // The folder keeps its ID in its new place.
        #expect(files.directoryID(ofFolder: folder.path + "/Alpha/Beta") == betaID)
        check("CatMove Alpha into its own Beta") { _ = try files.catMove(alpha, into: spec(alphaID, "Beta")) }
        check("CatMove Alpha into a missing folder") { _ = try files.catMove(alpha, into: spec(root, "No Such Folder")) }

        // Deleting folders.
        check("Delete Alpha with Beta in it") { try files.delete(alpha) }
        check("Delete Beta with Dup in it") { try files.delete(spec(alphaID, "Beta")) }
        check("Delete a missing item") { try files.delete(spec(root, "No Such Item")) }
        try files.delete(spec(betaID, "Dup"))
        try files.delete(spec(betaID, "File1"))
        try files.delete(spec(alphaID, "Beta"))
        try files.delete(alpha)
        #expect(try !files.contents(ofFolder: folder.path).contains("Alpha"))
    }

    /// FSpExchangeFiles: each name keeps its place and takes the other's
    /// contents.
    @Test func exchangesFiles() throws {
        let folder = TemporaryFolder()
        let files = folder.fileSystem()
        let root = try #require(files.directoryID(ofFolder: folder.path))
        func spec(_ name: PascalString) -> FileSpec { FileSpec(volume: files.volume.reference, parent: root, name: name) }
        try files.createFile(spec("One"), creator: FourCharCode("CRTR"), type: FourCharCode("TYPA"))
        try files.createFile(spec("Two"), creator: FourCharCode("CRTR"), type: FourCharCode("TYPB"))
        try Data("first".utf8).write(to: URL(fileURLWithPath: folder.path + "/One"))
        try Data("second, longer".utf8).write(to: URL(fileURLWithPath: folder.path + "/Two"))

        try files.exchange(spec("One"), with: spec("Two"))
        #expect(try String(contentsOfFile: folder.path + "/One", encoding: .utf8) == "second, longer")
        #expect(try String(contentsOfFile: folder.path + "/Two", encoding: .utf8) == "first")
        // Their Finder info stays with the names, as Mac OS 9.2.2 leaves it.
        #expect(try files.finderInfo(at: folder.path + "/One").bytes.prefix(4) == [0x54, 0x59, 0x50, 0x41])
        #expect(try files.finderInfo(at: folder.path + "/Two").bytes.prefix(4) == [0x54, 0x59, 0x50, 0x42])
        #expect(try files.contents(ofFolder: folder.path).sorted() == ["One", "Two"])

        // A file with itself, a missing file, a folder and a locked file
        // are errors.
        #expect(throws: MacError(-1306)) { try files.exchange(spec("One"), with: spec("One")) }
        #expect(throws: MacError.fileNotFound) { try files.exchange(spec("One"), with: spec("Missing")) }
        _ = try files.createDirectory(spec("Folder"))
        #expect(throws: MacError(-1302)) { try files.exchange(spec("One"), with: spec("Folder")) }
        try files.lock(spec("Two"))
        #expect(throws: MacError.fileLocked) { try files.exchange(spec("One"), with: spec("Two")) }
        try files.unlock(spec("Two"))
    }
}
