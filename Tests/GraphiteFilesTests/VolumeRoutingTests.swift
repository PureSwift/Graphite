import Testing
import GraphiteCore
import GraphiteFiles

@Suite struct VolumeRoutingTests {

    /// App Disk (-101)
    ///   BBEdit           (16)  data [1, 2, 3]
    ///   Support          (17)
    ///     Read Me        (18)  data [7]
    private func catalog(_ reference: Int16 = -101, name: PascalString = "App Disk") throws -> SnapshotCatalog {
        try SnapshotCatalog(volume: reference, name: name, contents: [
            .file(.init(name: "BBEdit", dataFork: [1, 2, 3])),
            .folder("Support", [.file(.init(name: "Read Me", dataFork: [7]))]),
        ])
    }

    @Test func mountsAndListsVolumes() throws {
        let folder = TemporaryFolder()
        let files = FileSystem(defaultFolder: folder.path)
        let disk = try catalog()
        try files.mount(disk)
        #expect(files.mountedVolumes == [-100, -101])
        #expect(files.catalog(volume: -101)?.volumeName == "App Disk")
        #expect(throws: MacError.volumeOnLine) { try files.mount(disk) }
        #expect(throws: MacError.volumeOnLine) { try files.mount(catalog(-100)) }
        try files.mount(catalog(-102, name: "Second"))
        #expect(files.mountedVolumes == [-100, -101, -102])
        try files.unmount(volume: -101)
        #expect(files.mountedVolumes == [-100, -102])
        #expect(throws: MacError.noSuchVolume) { try files.unmount(volume: -101) }
        #expect(throws: MacError.parameter) { try files.unmount(volume: -100) }
    }

    @Test func callsGoToTheVolumeTheyName() throws {
        let folder = TemporaryFolder()
        let files = FileSystem(defaultFolder: folder.path)
        try files.mount(catalog())
        // A catalog volume, by number; its folder 0 is its root while the
        // POSIX volume is the default.
        let (spec, exists) = try files.makeSpec(volume: -101, directory: 0, name: "bbedit")
        #expect(exists && spec == FileSpec(volume: -101, parent: .root, name: "BBEdit"))
        #expect(try files.makeSpec(volume: -101, directory: 17, name: "Read Me").exists)
        // A full pathname reaches the catalog from any volume or folder.
        let full = try files.makeSpec(volume: 0, directory: 0, name: "App Disk:Support:Read Me")
        #expect(full.exists && full.spec == FileSpec(volume: -101, parent: DirectoryID(17), name: "Read Me"))
        // Volume 0 is still the POSIX volume's default folder.
        let posix = try files.makeSpec(volume: 0, directory: 0, name: "New File")
        #expect(!posix.exists && posix.spec.volume == -100)
        // A number that is no mounted catalog's stays the POSIX volume's, as
        // before: its folder 0 is the root.
        #expect(try files.makeSpec(volume: -105, directory: 0, name: "x").spec == FileSpec(volume: -100, parent: .root, name: "x"))
        // Catalog items have no POSIX path.
        #expect(files.path(of: spec) == nil)
    }

    @Test func theDefaultVolumeCanBeACatalog() throws {
        let folder = TemporaryFolder()
        let files = FileSystem(defaultFolder: folder.path)
        try files.mount(catalog())
        #expect(files.defaultVolume == -100)
        try files.setDefaultDirectory(volume: -101, directory: DirectoryID(17))
        #expect(files.defaultVolume == -101)
        // Volume 0 and folder 0 are now the catalog's Support folder.
        let (spec, exists) = try files.makeSpec(volume: 0, directory: 0, name: "Read Me")
        #expect(exists && spec == FileSpec(volume: -101, parent: DirectoryID(17), name: "Read Me"))
        // The POSIX volume's folder 0 is its root while it is not the default.
        #expect(files.folder(volume: -100, directory: 0) == "/")
        #expect(throws: MacError.directoryNotFound) {
            try files.setDefaultDirectory(volume: -101, directory: DirectoryID(16))
        }
        #expect(throws: MacError.noSuchVolume) { try files.setDefaultDirectory(volume: -105, directory: .root) }
        // Unmounting the default volume makes the POSIX volume's folder the
        // default again.
        try files.unmount(volume: -101)
        #expect(files.defaultVolume == -100)
        #expect(try files.makeSpec(volume: 0, directory: 0, name: "x").spec.volume == -100)
        // And setting a POSIX folder as the default leaves the catalog's.
        try files.mount(catalog())
        try files.setDefaultDirectory(volume: -101, directory: .root)
        try files.setDefaultDirectory(volume: -100, directory: files.directoryID(ofFolder: folder.path)!)
        #expect(files.defaultVolume == -100)
        #expect(files.folder(volume: 0, directory: 0) == folder.path)
    }

    @Test func forksOpenOnTheirVolume() throws {
        let folder = TemporaryFolder()
        let files = FileSystem(defaultFolder: folder.path)
        try files.mount(catalog())
        let fromCatalog = try files.open(FileSpec(volume: -101, parent: .root, name: "BBEdit"), fork: .data, permission: .read)
        #expect(fromCatalog.fork.size == 3)
        // A POSIX file, by its spec.
        try files.createFile(at: folder.path + "/Notes")
        let notes = try files.makeSpec(volume: 0, directory: 0, name: "Notes").spec
        let fromPOSIX = try files.open(notes, fork: .data, permission: .readWrite)
        #expect(fromPOSIX.fork.canWrite)
        #expect(throws: MacError.noSuchVolume) {
            try files.open(FileSpec(volume: -105, parent: .root, name: "x"), fork: .data, permission: .read)
        }
        // A volume with an open fork is busy.
        #expect(throws: MacError.fileBusy) { try files.unmount(volume: -101) }
        try files.close(fromCatalog.reference)
        try files.unmount(volume: -101)
        try files.close(fromPOSIX.reference)
    }
}
