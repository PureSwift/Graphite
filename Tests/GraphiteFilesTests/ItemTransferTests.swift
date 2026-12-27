#if canImport(Glibc)
import Glibc
#elseif canImport(Musl)
import Musl
#elseif canImport(Darwin)
import Darwin
#endif
import GraphiteCore
import GraphiteFiles
import Testing

@Suite struct ItemTransferTests {

    private func names(_ temporary: TemporaryFolder, _ folder: String = "") -> [String] {
        var found: [String] = []
        guard let directory = opendir(folder.isEmpty ? temporary.path : temporary.path(folder)) else { return [] }
        defer { closedir(directory) }
        while let entry = readdir(directory) {
            let name = withUnsafeBytes(of: entry.pointee.d_name) { String(decoding: $0.prefix { $0 != 0 }, as: UTF8.self) }
            if name != ".", name != ".." { found.append(name) }
        }
        return found.sorted()
    }

    private func mode(_ path: String) -> Int {
        var info = stat()
        return lstat(path, &info) == 0 ? Int(info.st_mode) & 0o7777 : -1
    }

    @Test func copyOfAFile() throws {
        let temporary = TemporaryFolder(), files = temporary.fileSystem()
        temporary.write("Letter", [1, 2, 3])
        temporary.write("._Letter", [9, 9])
        temporary.makeFolder("There")
        chmod(temporary.path("Letter"), 0o640)
        #expect(try files.transferSize(at: temporary.path("Letter")) == TransferSize(items: 1, bytes: 5))
        #expect(try files.copyItem(at: temporary.path("Letter"), into: temporary.path("There")) == temporary.path("There/Letter"))
        #expect(temporary.read("There/Letter") == [1, 2, 3] && temporary.read("There/._Letter") == [9, 9])
        #expect(mode(temporary.path("There/Letter")) == 0o640)
        #expect(try files.copyItem(at: temporary.path("Letter"), into: temporary.path, named: "Other") == temporary.path("Other"))
        #expect(names(temporary) == ["._Letter", "._Other", "Letter", "Other", "There"])
    }

    @Test func copyOfAFolder() throws {
        let temporary = TemporaryFolder(), files = temporary.fileSystem()
        temporary.makeFolder("Folder")
        temporary.makeFolder("Folder/Inner")
        temporary.write("Folder/Inner/a", [1])
        temporary.write("Folder/._Inner", [2, 2])
        symlink("Inner/a", temporary.path("Folder/link"))
        chmod(temporary.path("Folder/Inner"), 0o500)
        defer {
            for name in ["Folder", "Copy", "Folder/Folder"] { chmod(temporary.path(name + "/Inner"), 0o700) }
        }
        #expect(try files.transferSize(at: temporary.path("Folder")).items == 4)
        var last = TransferSize()
        try files.copyItem(at: temporary.path("Folder"), into: temporary.path, named: "Copy") { last = $0; return true }
        #expect(last == TransferSize(items: 4, bytes: 3))
        #expect(names(temporary, "Copy") == ["._Inner", "Inner", "link"] && temporary.read("Copy/link") == [1])
        #expect(mode(temporary.path("Copy/Inner")) == 0o500)
        // Into itself, which has what the folder had before.
        try files.copyItem(at: temporary.path("Folder"), into: temporary.path("Folder"))
        #expect(names(temporary, "Folder/Folder") == ["._Inner", "Inner", "link"])
    }

    @Test func copiesThatCannotBe() throws {
        let temporary = TemporaryFolder(), files = temporary.fileSystem()
        temporary.write("a", [1])
        temporary.write("b", [2])
        temporary.makeFolder("Folder")
        temporary.write("Folder/a", [3])
        let a = temporary.path("a")
        #expect(throws: MacError.duplicateFileName) { try files.copyItem(at: a, into: temporary.path) }
        #expect(throws: MacError.duplicateFileName) { try files.copyItem(at: a, into: temporary.path, options: .overwrite) }
        #expect(throws: MacError.duplicateFileName) { try files.copyItem(at: a, into: temporary.path("Folder")) }
        #expect(throws: MacError.fileNotFound) { try files.copyItem(at: temporary.path("none"), into: temporary.path) }
        #expect(throws: MacError.fileNotFound) { try files.copyItem(at: a, into: temporary.path("none")) }
        #expect(throws: MacError(-1407)) { try files.copyItem(at: a, into: temporary.path("b")) }
        #expect(throws: MacError.badName) { try files.copyItem(at: a, into: temporary.path, named: "x/y") }
        #expect(throws: MacError.fileBusy) { try files.copyItem(at: temporary.path("Folder/a"), into: temporary.path, named: "Folder", options: .overwrite) }
        #expect(throws: MacError.userCanceled) { try files.copyItem(at: a, into: temporary.path, named: "c") { $0.bytes == 0 } }
        #expect(names(temporary) == ["Folder", "a", "b"] && temporary.read("Folder/a") == [3])
        try files.copyItem(at: a, into: temporary.path("Folder"), options: .overwrite)
        #expect(names(temporary, "Folder") == ["a"] && temporary.read("Folder/a") == [1])
    }

    @Test func moves() throws {
        let temporary = TemporaryFolder(), files = temporary.fileSystem()
        temporary.makeFolder("Folder")
        temporary.makeFolder("There")
        temporary.write("Folder/a", [1])
        temporary.write("There/b", [2])
        temporary.write("There/._b", [2])
        let id = files.directoryID(ofFolder: temporary.path("Folder"))
        #expect(throws: MacError.badMove) { try files.moveItem(at: temporary.path("Folder"), into: temporary.path("Folder")) }
        #expect(try files.moveItem(at: temporary.path("Folder"), into: temporary.path) == temporary.path("Folder"))
        #expect(throws: MacError.duplicateFileName) { try files.moveItem(at: temporary.path("Folder/a"), into: temporary.path("There"), named: "b") }
        try files.moveItem(at: temporary.path("Folder/a"), into: temporary.path("There"), named: "b", options: .overwrite)
        #expect(names(temporary, "There") == ["b"] && temporary.read("There/b") == [1])
        try files.moveItem(at: temporary.path("Folder"), into: temporary.path("There"), named: "Moved")
        #expect(try files.path(ofDirectory: #require(id)) == temporary.path("There/Moved"))
        #expect(names(temporary) == ["There"])
    }

    @Test func trash() throws {
        let temporary = TemporaryFolder(), files = temporary.fileSystem()
        temporary.makeFolder("Trash")
        for expected in ["note.txt", "note 2.txt", "note 3.txt"] {
            temporary.write("note.txt", [1])
            #expect(try files.trashItem(at: temporary.path("note.txt"), folder: temporary.path("Trash"), options: .overwrite) == temporary.path("Trash/" + expected))
        }
        temporary.write("Trash/.profile", [1])
        #expect(files.unusedName(like: ".profile", inFolder: temporary.path("Trash")) == ".profile 2")
        #expect(files.unusedName(like: "new", inFolder: temporary.path("Trash")) == "new")
    }

    @Test func deletion() throws {
        let temporary = TemporaryFolder(), files = temporary.fileSystem()
        temporary.makeFolder("Folder")
        temporary.makeFolder("Folder/Inner")
        temporary.write("Folder/Inner/a", [1])
        temporary.write("Folder/Inner/._a", [1])
        temporary.write("kept", [1])
        symlink(temporary.path("kept"), temporary.path("Folder/link"))
        try files.deleteItem(at: temporary.path("Folder"))
        #expect(names(temporary) == ["kept"])
        #expect(throws: MacError.fileNotFound) { try files.deleteItem(at: temporary.path("Folder")) }
    }
}
