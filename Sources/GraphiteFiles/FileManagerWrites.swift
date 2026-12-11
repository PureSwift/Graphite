// The File Manager's calls that change the catalog, FSpCreate and its kin, with
// the results Mac OS 9.2.2 gives (ReferenceTests/Retro68/FileManagerWrites-
// macos-9.2.2-ppc.txt): name checks, duplicates in any case, locked and open
// files, moves into a folder's own descendants. They work on the POSIX volume;
// a mounted catalog is read-only, so its callers refuse writes with wPrErr
// before they get here.

#if canImport(Glibc)
import Glibc
#elseif canImport(Musl)
import Musl
#elseif canImport(Darwin)
import Darwin
#endif
import GraphiteCore

public extension MacError {

    /// renameErr: a rename the file system refused, as a colon in the new name.
    static var renameFailed: MacError { MacError(-59) }
    /// badMovErr: a folder moved into itself or its own folder.
    static var badMove: MacError { MacError(-122) }
    /// diffVolErr: files on different volumes, where one volume was meant.
    static var differentVolume: MacError { MacError(-1303) }

    /// notAFileErr: FSpExchangeFiles named a folder.
    static var notAFile: MacError { MacError(-1302) }

    /// sameFileErr: FSpExchangeFiles named one file twice.
    static var sameFile: MacError { MacError(-1306) }
}

public extension FileSystem {

    /// The folder a spec's volume and parent name, for a call that writes into
    /// it: nsvErr for a volume that isn't there, fnfErr for a folder that isn't.
    private func parentFolder(of spec: FileSpec) throws(MacError) -> String {
        guard spec.volume == volume.reference || spec.volume == 0 else { throw .noSuchVolume }
        guard let folder = folder(volume: spec.volume, directory: Int32(bitPattern: spec.parent.rawValue)),
              ItemStatus(path: folder)?.isDirectory == true else { throw .fileNotFound }
        return folder
    }

    /// A new item's name: bdNamErr for none or more than 31 bytes; a colon
    /// makes it a pathname, whose first part is no volume (nsvErr).
    private func checkNewName(_ name: PascalString) throws(MacError) {
        guard !name.bytes.isEmpty, name.bytes.count <= 31 else { throw .parameter }
        guard !name.bytes.contains(UInt8(ascii: ":")) else { throw .noSuchVolume }
    }

    /// The path of an item that is there: fnfErr if it isn't.
    private func existingPath(of spec: FileSpec) throws(MacError) -> String {
        guard spec.volume == volume.reference || spec.volume == 0 else { throw .noSuchVolume }
        guard let path = path(of: spec), ItemStatus.exists(path) else { throw .fileNotFound }
        return path
    }

    /// FSpCreate: an empty file with a type and creator. dupFNErr if an item
    /// of the name is there in any case, a folder's included; an empty name
    /// names the folder itself, so it is there too.
    public func createFile(_ spec: FileSpec, creator: GraphiteCore.FourCharCode, type: GraphiteCore.FourCharCode) throws(MacError) {
        let folder = try parentFolder(of: spec)
        if spec.name.bytes.isEmpty { throw .duplicateFileName }
        try checkNewName(spec.name)
        let path = ColonPath.join(folder: folder, name: spec.name)
        try createFile(at: path, finderInfo: FinderInfo(type: type, creator: creator))
    }

    /// FSpDirCreate: a new folder, and its ID.
    public func createDirectory(_ spec: FileSpec) throws(MacError) -> DirectoryID {
        let folder = try parentFolder(of: spec)
        try checkNewName(spec.name)
        return try createDirectory(at: ColonPath.join(folder: folder, name: spec.name))
    }

    /// FSpDelete: a file with its resource fork, or an empty folder. fBsyErr
    /// for a file with a fork open and a folder with items in it, fLckdErr for
    /// a locked file.
    public func delete(_ spec: FileSpec) throws(MacError) {
        let path = try existingPath(of: spec)
        let item = ItemStatus(path: path)
        if item?.isDirectory == true {
            guard try contents(ofFolder: path).isEmpty else { throw .fileBusy }
        } else {
            guard !isLocked(path) else { throw .fileLocked }
            guard !hasOpenFork(at: path) else { throw .fileBusy }
        }
        try delete(at: path)
    }

    /// FSpRename: the item's new spec. An open file can be renamed, a locked
    /// one cannot (fLckdErr). A colon in the new name is renameErr, a name
    /// of another item in any case dupFNErr; the same name in another case
    /// is a rename.
    @discardableResult
    public func rename(_ spec: FileSpec, to name: PascalString) throws(MacError) -> FileSpec {
        let path = try existingPath(of: spec)
        guard !name.bytes.isEmpty, name.bytes.count <= 31 else { throw .parameter }
        guard !name.bytes.contains(UInt8(ascii: ":")) else { throw .renameFailed }
        if ItemStatus(path: path)?.isDirectory == false, isLocked(path) { throw .fileLocked }
        let renamed = try rename(at: path, to: FileNames.posix(String(decoding: name.bytes, as: UTF8.self)))
        return self.spec(forPath: renamed)
    }

    /// FSpCatMove: moves an item into a folder, which a spec names by the
    /// folder's own name and parent. fnfErr if the item or the folder isn't
    /// there, or the folder is a file; dupFNErr if the folder has an item of
    /// the name; badMovErr for a folder moved into itself or inside itself.
    /// Moving an item into the folder it is in does nothing.
    @discardableResult
    public func catMove(_ spec: FileSpec, into folderSpec: FileSpec) throws(MacError) -> FileSpec {
        let path = try existingPath(of: spec)
        let target = try existingPath(of: folderSpec)
        guard ItemStatus(path: target)?.isDirectory == true else { throw .fileNotFound }
        let isFolder = ItemStatus(path: path)?.isDirectory == true
        let here = Paths.standardized(path), there = Paths.standardized(target)
        if isFolder, there == here || there.hasPrefix(here + "/") { throw .badMove }
        if Paths.parent(of: here) == there { return self.spec(forPath: path) }
        return self.spec(forPath: try move(at: path, into: target))
    }

    /// FSpExchangeFiles: the two files trade their forks, and each name keeps
    /// its place, its type and creator and the rest of its Finder info, as
    /// Mac OS 9.2.2 leaves them. fnfErr if either isn't there, notAFileErr
    /// if either is a folder, sameFileErr for a file with itself, fLckdErr
    /// if either is locked, fBsyErr if either has a fork open, diffVolErr
    /// for files on different volumes.
    public func exchange(_ first: FileSpec, with second: FileSpec) throws(MacError) {
        guard first.volume == second.volume || first.volume == 0 || second.volume == 0 else { throw .differentVolume }
        let one = try existingPath(of: first), two = try existingPath(of: second)
        guard Paths.standardized(one) != Paths.standardized(two) else { throw .sameFile }
        guard ItemStatus(path: one)?.isDirectory == false, ItemStatus(path: two)?.isDirectory == false else { throw .notAFile }
        guard !isLocked(one), !isLocked(two) else { throw .fileLocked }
        guard !hasOpenFork(at: one), !hasOpenFork(at: two) else { throw .fileBusy }
        let finderInfo = (one: try self.finderInfo(at: one), two: try self.finderInfo(at: two))
        // Through a name that isn't taken, in the first file's folder.
        let folder = Paths.parent(of: one)
        var temporary = Paths.appending(".exchange-\(getpid())", to: folder)
        var attempt = 0
        while ItemStatus.exists(temporary) || ItemStatus.exists(Self.appleDoublePath(of: temporary)) {
            attempt += 1
            temporary = Paths.appending(".exchange-\(getpid())-\(attempt)", to: folder)
        }
        try swap(one, temporary)
        do {
            try swap(two, one)
        } catch {
            try? swap(temporary, one)
            throw error
        }
        try swap(temporary, two)
        // The resource forks went with the data; the Finder info stays.
        try setFinderInfo(finderInfo.one, at: one)
        try setFinderInfo(finderInfo.two, at: two)
    }

    private func swap(_ path: String, _ target: String) throws(MacError) {
        guard systemRename(path, target) == 0 else { throw MacError(errno: errno) }
        let double = Self.appleDoublePath(of: path)
        if ItemStatus.exists(double) { _ = systemRename(double, Self.appleDoublePath(of: target)) }
    }

    /// FSpSetFLock: a file cannot then be written, renamed or deleted.
    public func lock(_ spec: FileSpec) throws(MacError) {
        let path = try existingPath(of: spec)
        try setLocked(true, at: path)
    }

    /// FSpRstFLock: a locked file can be changed again. A file that isn't
    /// locked is not an error.
    public func unlock(_ spec: FileSpec) throws(MacError) {
        let path = try existingPath(of: spec)
        try setLocked(false, at: path)
    }

    /// A file is locked when nothing may write it: by its mode, not access(2),
    /// which a program running as root passes anyway.
    private func isLocked(_ path: String) -> Bool {
        guard let item = ItemStatus(path: path) else { return false }
        return mode_t(item.mode) & mode_t(S_IWUSR | S_IWGRP | S_IWOTH) == 0
    }

    private func setLocked(_ locked: Bool, at path: String) throws(MacError) {
        guard let item = ItemStatus(path: path), !item.isDirectory else { return }
        let write = mode_t(S_IWUSR | S_IWGRP | S_IWOTH)
        let mode = locked ? mode_t(item.mode) & ~write : mode_t(item.mode) | S_IWUSR
        guard chmod(path, mode) == 0 else { throw MacError(errno: errno) }
    }

    private func hasOpenFork(at path: String) -> Bool {
        let real = POSIX.realPath(path) ?? path
        return openForks.values.contains { $0.path == path || (POSIX.realPath($0.path) ?? $0.path) == real }
    }
}
