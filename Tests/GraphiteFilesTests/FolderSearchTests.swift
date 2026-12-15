import Testing
import Foundation
import GraphiteCore
@testable import GraphiteFiles

/// Finding the folder of a directory ID that hasn't been seen.
@Suite struct FolderSearchTests {

    private func inode(_ path: String) throws -> UInt32 {
        UInt32(truncatingIfNeeded: try #require(ItemStatus(path: path)).inode)
    }

    /// An ID no folder has: the search for it ends by itself, and soon.
    @Test func unknownIDsReturnPromptly() throws {
        let folder = TemporaryFolder()
        for outer in 0 ..< 10 {
            folder.makeFolder("\(outer)")
            for inner in 0 ..< 10 { folder.makeFolder("\(outer)/\(inner)") }
        }
        let files = folder.fileSystem()
        let time = ContinuousClock().measure {
            #expect(files.path(ofDirectory: DirectoryID(0xFFFF_FFFE)) == nil)
        }
        #expect(time < .seconds(20))
    }

    @Test func theSearchStopsAtItsLimits() throws {
        let folder = TemporaryFolder()
        for index in 0 ..< 20 { folder.makeFolder("\(index)") }
        folder.makeFolder("7/Wanted")
        let wanted = try inode(folder.path("7/Wanted"))
        #expect(FolderSearch().folder(withInode: wanted, below: [folder.path]) == folder.path("7/Wanted"))
        // Fewer than are in the folder above it.
        #expect(FolderSearch(itemLimit: 20).folder(withInode: wanted, below: [folder.path]) == nil)
        #expect(FolderSearch(timeLimit: .zero).folder(withInode: wanted, below: [folder.path]) == nil)
        #expect(FolderSearch(depth: 1).folder(withInode: wanted, below: [folder.path]) == nil)
    }

    /// Packages are read last, so a large one doesn't use up the limit.
    @Test func packagesAreSearchedLast() throws {
        let folder = TemporaryFolder()
        for name in ["Big.library", "Folder", "Folder/Wanted"] { folder.makeFolder(name) }
        for index in 0 ..< 20 { folder.makeFolder("Big.library/\(index)") }
        let outside = try inode(folder.path("Folder/Wanted")), inside = try inode(folder.path("Big.library/7"))
        #expect(FolderSearch(itemLimit: 3).folder(withInode: outside, below: [folder.path]) == folder.path("Folder/Wanted"))
        #expect(FolderSearch(itemLimit: 3).folder(withInode: inside, below: [folder.path]) == nil)
        #expect(FolderSearch().folder(withInode: inside, below: [folder.path]) == folder.path("Big.library/7"))
        #expect(FolderSearch.isPackage("SimpleText.APP"))
        #expect(!FolderSearch.isPackage("library") && !FolderSearch.isPackage(".app"))
    }

    /// A known folder given through a link keeps that path for those in it.
    @Test func foldersBelowALinkKeepItsPath() throws {
        let folder = TemporaryFolder(), other = TemporaryFolder()
        folder.makeFolder("a")
        try FileManager.default.createSymbolicLink(atPath: other.path("Link"), withDestinationPath: folder.path)
        let files = FileSystem(defaultFolder: other.path, knownFolders: [other.path("Link")], knowsUserFolders: false)
        #expect(files.path(ofDirectory: DirectoryID(try inode(folder.path("a")))) == other.path("Link/a"))
    }

    #if canImport(Darwin)
    /// macOS tells where an inode is, however far down, without a search.
    @Test func macOSTellsAnInodesPath() throws {
        let folder = TemporaryFolder()
        var name = "1"
        folder.makeFolder(name)
        for level in 2 ... 6 {
            name += "/\(level)"
            folder.makeFolder(name)
        }
        let files = folder.fileSystem()
        #expect(files.path(ofDirectory: DirectoryID(try inode(folder.path(name)))) == folder.path(name))
        // A file's ID isn't a folder's.
        folder.write("File", [])
        #expect(files.path(ofDirectory: DirectoryID(try inode(folder.path("File")))) == nil)
    }
    #endif
}
