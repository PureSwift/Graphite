import Testing
import GraphiteCore
import GraphiteFiles

@Suite struct SnapshotCatalogTests {

    /// App Disk
    ///   BBEdit           (16)  data [1, 2, 3], resource [9]
    ///   Support          (17)
    ///     Plug-Ins       (18)
    ///       Tool         (19)  data [7]
    ///     Read Me        (20)
    private func catalog() throws -> SnapshotCatalog {
        try SnapshotCatalog(volume: -101, name: "App Disk", contents: [
            .file(.init(name: "BBEdit", dataFork: [1, 2, 3], resourceFork: [9])),
            .folder("Support", [
                .folder("Plug-Ins", [.file(.init(name: "Tool", dataFork: [7]))]),
                .file(.init(name: "Read Me")),
            ]),
        ])
    }

    private func read(_ fork: Fork, _ count: Int) throws -> [UInt8] {
        var buffer = [UInt8](repeating: 0, count: count)
        let got = try buffer.withUnsafeMutableBytes { try fork.read(into: $0) }
        return Array(buffer[0 ..< got])
    }

    @Test func catalogNodeIDsFollowHFS() throws {
        let catalog = try catalog()
        let root = try catalog.spec(ofFolder: .root)
        #expect(root == FileSpec(volume: -101, parent: .rootParent, name: "App Disk"))
        #expect(catalog.item(root) == .folder(.root))
        #expect(catalog.item(FileSpec(volume: -101, parent: .root, name: "BBEdit")) == .file(16))
        #expect(catalog.item(FileSpec(volume: -101, parent: .root, name: "Support")) == .folder(DirectoryID(17)))
        #expect(catalog.item(FileSpec(volume: -101, parent: DirectoryID(18), name: "Tool")) == .file(19))
        #expect(try catalog.contents(ofFolder: DirectoryID(17)).map(\.name) == ["Plug-Ins", "Read Me"])
        #expect(throws: MacError.directoryNotFound) { try catalog.contents(ofFolder: DirectoryID(16)) }
        #expect(throws: MacError.directoryNotFound) { try catalog.spec(ofFolder: DirectoryID(99)) }
    }

    @Test func namesCompareAsHFSDoes() throws {
        let catalog = try catalog()
        // Case does not matter, and the catalog's spelling comes back.
        let (spec, exists) = try catalog.makeSpec(volume: -101, directory: .root, name: "bbedit")
        #expect(exists && spec.name == "BBEdit")
        // Diacritics do: "é" (0x8E) is not "e".
        let accented = try catalog.makeSpec(volume: -101, directory: .root,
                                            name: PascalString(bytes: Array("R".utf8) + [0x8E, 0x61, 0x64]))
        #expect(!accented.exists)
        #expect(throws: MacError.duplicateFileName) {
            try SnapshotCatalog(volume: -101, name: "Disk", contents: [
                .file(.init(name: "Same")), .folder("SAME", []),
            ])
        }
    }

    @Test func rejectsNamesHFSCannotHold() {
        #expect(throws: MacError.badName) {
            try SnapshotCatalog(volume: -101, name: "Disk", contents: [.file(.init(name: "A:B"))])
        }
        #expect(throws: MacError.badName) {
            try SnapshotCatalog(volume: -101, name: "Disk", contents: [
                .file(.init(name: PascalString(bytes: [UInt8](repeating: 0x41, count: 32)))),
            ])
        }
        #expect(throws: MacError.badName) {
            try SnapshotCatalog(volume: -101, name: PascalString(bytes: [UInt8](repeating: 0x41, count: 28)),
                                contents: [])
        }
        #expect(throws: MacError.parameter) { try SnapshotCatalog(volume: 3, name: "Disk", contents: []) }
    }

    @Test func partialAndFullPathnames() throws {
        let catalog = try catalog()
        let support = DirectoryID(17), plugIns = DirectoryID(18)
        func make(_ directory: DirectoryID, _ name: PascalString) throws -> (FileSpec, Bool) {
            let result = try catalog.makeSpec(volume: -101, directory: directory, name: name)
            return (result.spec, result.exists)
        }
        let tool = FileSpec(volume: -101, parent: plugIns, name: "Tool")
        #expect(try make(.root, ":Support:Plug-Ins:Tool") == (tool, true))
        #expect(try make(support, ":plug-ins:tool") == (tool, true))
        #expect(try make(plugIns, "Tool") == (tool, true))
        #expect(try make(DirectoryID(99), "app disk:Support:Plug-Ins:Tool") == (tool, true))
        // "::" steps up a folder; a trailing colon names a folder.
        #expect(try make(plugIns, "::Read Me") == (FileSpec(volume: -101, parent: support, name: "Read Me"), true))
        #expect(try make(.root, ":Support:") == (FileSpec(volume: -101, parent: .root, name: "Support"), true))
        // Without a leading colon, a name with one is a full pathname.
        #expect(throws: MacError.noSuchVolume) { try make(.root, "Support:") }
        #expect(try make(plugIns, "::") == (FileSpec(volume: -101, parent: .root, name: "Support"), true))
        // An empty name, or the volume's name alone, names the folder itself.
        #expect(try make(support, "") == (FileSpec(volume: -101, parent: .root, name: "Support"), true))
        let root = FileSpec(volume: -101, parent: .rootParent, name: "App Disk")
        #expect(try make(.root, "App Disk:") == (root, true))
        #expect(try make(.rootParent, "APP DISK") == (root, true))
        // A missing leaf in a folder that is there keeps the name as given.
        #expect(try make(support, "New File") == (FileSpec(volume: -101, parent: support, name: "New File"), false))
        // As on Mac OS 9.2.2, a trailing colon on the last name changes
        // nothing: a file is still named, and a missing item still has a spec.
        let bbedit = FileSpec(volume: -101, parent: .root, name: "BBEdit")
        #expect(try make(.root, ":bbedit:") == (bbedit, true))
        #expect(try make(.root, ":Nowhere:") == (FileSpec(volume: -101, parent: .root, name: "Nowhere"), false))
        #expect(try make(.rootParent, "Other") == (FileSpec(volume: -101, parent: .rootParent, name: "Other"), false))
    }

    @Test func makeSpecErrors() throws {
        let catalog = try catalog()
        #expect(throws: MacError.noSuchVolume) { try catalog.makeSpec(volume: -100, directory: .root, name: "BBEdit") }
        #expect(throws: MacError.noSuchVolume) { try catalog.makeSpec(volume: -101, directory: .root, name: "Other:BBEdit") }
        #expect(throws: MacError.directoryNotFound) { try catalog.makeSpec(volume: -101, directory: DirectoryID(99), name: "x") }
        // A path through a file, a missing folder, or above the root.
        #expect(throws: MacError.directoryNotFound) { try catalog.makeSpec(volume: -101, directory: .root, name: ":BBEdit:x") }
        #expect(throws: MacError.directoryNotFound) { try catalog.makeSpec(volume: -101, directory: .root, name: ":Nowhere:x") }
        #expect(throws: MacError.directoryNotFound) { try catalog.makeSpec(volume: -101, directory: .root, name: "::x") }
        #expect(throws: MacError.badName) {
            try catalog.makeSpec(volume: -101, directory: .root, name: PascalString(bytes: [UInt8](repeating: 0x41, count: 32)))
        }
    }

    @Test func forksOpenReadOnlyWithIndependentMarks() throws {
        let catalog = try catalog()
        let files = FileSystem(defaultFolder: TemporaryFolder().path)
        let spec = try catalog.makeSpec(volume: -101, directory: .root, name: "BBEdit").spec
        let first = try files.open(spec, in: catalog, fork: .data, permission: .read)
        let second = try files.open(spec, in: catalog, fork: .data, permission: .current)
        let resource = try files.open(spec, in: catalog, fork: .resource, permission: .read)
        #expect(first.reference != second.reference)
        #expect(try read(first.fork, 2) == [1, 2])
        #expect(second.fork.position == 0)
        // Partial EOF: the actual count is what was left.
        #expect(try read(first.fork, 5) == [3])
        #expect(try read(resource.fork, 4) == [9])
        #expect(!second.fork.canWrite)
        #expect(throws: MacError.permission) { try files.open(spec, in: catalog, fork: .data, permission: .readWrite) }
        #expect(throws: MacError.permission) { try files.open(spec, in: catalog, fork: .data, permission: .write) }
        let folder = FileSpec(volume: -101, parent: .root, name: "Support")
        #expect(throws: MacError.fileNotFound) { try files.open(folder, in: catalog, fork: .data, permission: .read) }
        let missing = FileSpec(volume: -101, parent: .root, name: "Nothing")
        #expect(throws: MacError.fileNotFound) { try files.open(missing, in: catalog, fork: .data, permission: .read) }
        // A closed reference number is given again.
        try files.close(first.reference)
        let reopened = try files.open(spec, in: catalog, fork: .data, permission: .read)
        #expect(reopened.reference == first.reference)
        #expect(reopened.fork.position == 0)
        for reference in [reopened.reference, second.reference, resource.reference] { try files.close(reference) }
    }
}
