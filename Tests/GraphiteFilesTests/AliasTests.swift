import Testing
import GraphiteCore
import GraphiteFiles

@Suite struct AliasTests {

    @Test func recordsRoundTrip() throws {
        let folder = TemporaryFolder()
        folder.write("Target", [])
        let alias = try Alias(target: folder.path("Target"))
        let record = alias.record
        #expect(Array(record[0 ..< 4]) == Array("PRRY".utf8))
        #expect(try Alias(record: record) == alias)
        #expect(try alias.resolve() == (folder.path("Target"), false))
    }

    /// As earlier records of the format have it: the path alone.
    @Test func olderRecordsResolveByPath() throws {
        let folder = TemporaryFolder()
        folder.write("Target", [])
        let record = Array("PRRY".utf8) + Array(folder.path("Target").utf8) + [0]
        let alias = try Alias(record: record)
        #expect(alias.inode == nil)
        #expect(try alias.resolve().path == folder.path("Target"))
        #expect(throws: MacError.parameter) { try Alias(record: Array("NOPE/x".utf8) + [0]) }
    }

    @Test func aliasesFollowMovedItems() throws {
        let folder = TemporaryFolder()
        folder.makeFolder("Old")
        folder.makeFolder("New")
        folder.write("Old/Target", [])
        let alias = try Alias(target: folder.path("Old/Target"))
        let files = folder.fileSystem()
        try files.move(at: folder.path("Old/Target"), into: folder.path("New"))
        let (path, changed) = try alias.resolve(in: files)
        #expect(path == folder.path("New/Target"))
        #expect(changed)
    }

    @Test func aliasesOfItemsGoneThrow() throws {
        let folder = TemporaryFolder()
        folder.write("Target", [])
        let alias = try Alias(target: folder.path("Target"))
        try folder.fileSystem().delete(at: folder.path("Target"))
        #expect(throws: MacError.fileNotFound) { try alias.resolve() }
    }

    /// The search for an item that is gone ends by itself, and soon.
    @Test func aliasesOfItemsGoneThrowPromptly() throws {
        let folder = TemporaryFolder()
        for outer in 0 ..< 10 {
            folder.makeFolder("\(outer)")
            for inner in 0 ..< 10 { folder.write("\(outer)/\(inner)", []) }
        }
        // An inode no item has.
        let device = try #require(try Alias(target: folder.path).device)
        let alias = Alias(path: folder.path("0/Gone"), device: device, inode: 0xFFFF_FFFE)
        let files = folder.fileSystem()
        _ = files.directoryID(ofFolder: folder.path)
        let time = ContinuousClock().measure {
            #expect(throws: MacError.fileNotFound) { try alias.resolve(in: files) }
        }
        #expect(time < .seconds(20))
    }

    @Test func aliasesFollowItemsIntoPackagesAndFolders() throws {
        let folder = TemporaryFolder()
        for name in ["Old", "Old/Folder", "Kept.app", "Kept.app/Contents"] { folder.makeFolder(name) }
        folder.write("Old/Target", [])
        let file = try Alias(target: folder.path("Old/Target")), directory = try Alias(target: folder.path("Old/Folder"))
        let files = folder.fileSystem()
        try files.move(at: folder.path("Old/Target"), into: folder.path("Kept.app/Contents"))
        try files.move(at: folder.path("Old/Folder"), into: folder.path("Kept.app"))
        #expect(try file.resolve() == (folder.path("Kept.app/Contents/Target"), true))
        #expect(try directory.resolve() == (folder.path("Kept.app/Folder"), true))
    }

    /// An item's old version, which the system may keep in an invisible
    /// folder, isn't taken for the one now at its path.
    @Test func aliasesIgnoreInvisibleFolders() throws {
        let folder = TemporaryFolder()
        folder.makeFolder(".Versions")
        folder.write("Target", [])
        let alias = try Alias(target: folder.path("Target"))
        let files = folder.fileSystem()
        try files.move(at: folder.path("Target"), into: folder.path(".Versions"))
        #expect(throws: MacError.fileNotFound) { try alias.resolve() }
        folder.write("Target", [])
        #expect(try alias.resolve() == (folder.path("Target"), true))
    }

    #if canImport(Darwin)
    /// macOS tells where an inode is, however far down.
    @Test func aliasesFollowItemsFarDownOnMacOS() throws {
        let folder = TemporaryFolder()
        var name = "1"
        folder.makeFolder(name)
        for level in 2 ... 6 {
            name += "/\(level)"
            folder.makeFolder(name)
        }
        folder.write("Target", [])
        let alias = try Alias(target: folder.path("Target"))
        try folder.fileSystem().move(at: folder.path("Target"), into: folder.path(name))
        #expect(try alias.resolve() == (folder.path(name + "/Target"), true))
    }
    #endif

    @Test func specialFolders() throws {
        let folder = TemporaryFolder()
        let files = folder.fileSystem(folders: .macHome(folder.path))
        #expect(throws: MacError.fileNotFound) { try files.findFolder(FolderType.preferences, create: false) }
        let preferences = try files.findFolder(FolderType.preferences, create: true)
        #expect(preferences == folder.path("Library/Preferences"))
        #expect(folder.exists("Library/Preferences"))
        #expect(throws: MacError.fileNotFound) { try files.findFolder("zzzz", create: true) }
        #expect(FolderLocations.xdg.path(FolderType.caches) != nil)
    }
}
