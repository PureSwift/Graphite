// Finding an item by its inode: a folder, for a directory ID the File Manager
// hasn't seen, or whatever an alias was made of, once it has moved. macOS
// tells an inode's path itself; elsewhere, and for volumes that can't, the
// folders below those known are read, up to a limit: a home may have folders
// of any size, and ones whose items are still in the cloud.

#if canImport(Glibc)
import Glibc
#elseif canImport(Musl)
import Musl
#elseif canImport(Darwin)
import Darwin
#endif

/// A search for the item of an inode below the folders known.
struct FolderSearch {

    /// Levels below a known folder that are read.
    var depth = 3
    /// Items looked at, in all the folders together, before giving up.
    var itemLimit = 200_000
    /// How long to read folders before giving up.
    var timeLimit: Duration = .seconds(2)
    /// Folders that have an ID already, which isn't the one looked for.
    var identified: Set<FileSystem.DeviceInode> = []

    /// The folder whose inode's low 32 bits are `inode`, nearest first, below
    /// folders other than the root; nil if there is none, or none was found
    /// within the limits. Invisible folders aren't given.
    func folder(withInode inode: UInt32, below known: [String]) -> String? {
        // The folders deepest in the tree first: the working folder before
        // the one all homes are in.
        let places = known.sorted { ($0.utf8.count, $0) > ($1.utf8.count, $1) }
        return item(below: places, foldersOnly: true) { name, item in
            !name.hasPrefix(".") && UInt32(truncatingIfNeeded: item.inode) == inode
                && !identified.contains(.init(device: item.device, inode: item.inode))
        }
    }

    /// The first item wanted below some folders other than the root, nearest
    /// first and, as near, in the folders' order; nil if there is none, or
    /// none was found within the limits. AppleDouble files aren't items.
    ///
    /// Packages are read after all other folders, as they can be large and
    /// are seldom where a program keeps its files. Invisible folders, and
    /// those whose items would have to be downloaded, aren't read.
    func item(
        below places: [String], foldersOnly: Bool, where isWanted: (_ name: String, _ item: ItemStatus) -> Bool
    ) -> String? {
        let deadline = ContinuousClock.now + timeLimit
        var itemsLeft = itemLimit
        var seen: Set<FileSystem.DeviceInode> = []
        var queue: [(path: String, level: Int)] = []
        var packages: [(path: String, level: Int)] = []
        for path in places where path != "/" {
            guard let item = ItemStatus(path: path), item.isDirectory, !item.isDataless,
                  seen.insert(.init(device: item.device, inode: item.inode)).inserted else { continue }
            queue.append((path, 0))
        }
        var next = 0
        while true {
            if next == queue.count {
                if packages.isEmpty { return nil }
                (queue, packages, next) = (packages, [], 0)
            }
            let (folder, level) = queue[next]
            next += 1
            var found: String?
            var isOver = false
            POSIX.forEachItem(inFolder: folder) { name, mayBeFolder in
                itemsLeft -= 1
                if itemsLeft < 0 || ContinuousClock.now >= deadline {
                    isOver = true
                    return false
                }
                guard mayBeFolder || !foldersOnly, !name.hasPrefix("._") else { return true }
                let path = Paths.appending(name, to: folder)
                guard let item = ItemStatus(path: path), item.isDirectory || !foldersOnly else { return true }
                if isWanted(name, item) {
                    found = path
                    return false
                }
                if item.isDirectory, !name.hasPrefix("."), level + 1 < depth, !item.isDataless,
                   seen.insert(.init(device: item.device, inode: item.inode)).inserted {
                    if Self.isPackage(name) {
                        packages.append((path, level + 1))
                    } else {
                        queue.append((path, level + 1))
                    }
                }
                return true
            }
            if found != nil || isOver { return found }
        }
    }

    /// Whether a folder's name is that of a package, which the Finder shows
    /// as a file.
    static func isPackage(_ name: String) -> Bool {
        guard let dot = name.lastIndex(of: "."), dot != name.startIndex else { return false }
        let type = name[name.index(after: dot)...].lowercased()
        return ["app", "appex", "framework", "kext", "pkg", "plugin", "rtfd", "xpc"].contains(type)
            || type.hasSuffix("bundle") || type.hasSuffix("library")
    }

    #if canImport(Darwin)
    /// The folder of an inode on the volumes the folders known are on, if it
    /// is below one of them, as the system tells it.
    ///
    /// - Parameter volumes: a folder on each volume.
    func systemPath(ofInode inode: UInt32, onVolumesOf volumes: [String], below known: [String]) -> String? {
        Self.systemPath(ofInode: UInt64(inode), onVolumesOf: volumes, below: known) { _, item in
            item.isDirectory && !identified.contains(.init(device: item.device, inode: item.inode))
        }
    }

    /// The item of an inode on some volumes, if it is below one of some
    /// folders other than the root and wanted there, as the system tells it:
    /// no folder is read. The path starts as that folder's does, even where
    /// that is through a symbolic link.
    ///
    /// - Parameters:
    ///   - volumes: a folder on each volume.
    ///   - isWanted: given the item's path from the folder it is below.
    static func systemPath(
        ofInode inode: UInt64, onVolumesOf volumes: [String], below known: [String],
        where isWanted: (_ path: Substring, _ item: ItemStatus) -> Bool
    ) -> String? {
        var nearest: (path: String, level: Int)?
        for volume in volumes {
            var info = statfs()
            guard statfs(volume, &info) == 0 else { continue }
            var buffer = [CChar](repeating: 0, count: Int(MAXPATHLEN))
            let count = fsgetpath(&buffer, buffer.count, &info.f_fsid, inode)
            guard count > 0 else { continue }
            let path = String(decoding: buffer.prefix { $0 != 0 }.map(UInt8.init(bitPattern:)), as: UTF8.self)
            guard let item = ItemStatus(path: path), item.inode == inode else { continue }
            for folder in known where folder != "/" {
                guard let real = POSIX.realPath(folder), path.hasPrefix(real + "/") else { continue }
                let rest = path.dropFirst(real.count)
                guard isWanted(rest.dropFirst(), item) else { continue }
                let level = rest.utf8.count { $0 == UInt8(ascii: "/") }
                if let nearest, (nearest.level, nearest.path) <= (level, folder + rest) { continue }
                nearest = (folder + rest, level)
            }
        }
        return nearest?.path
    }
    #endif
}
