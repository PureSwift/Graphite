// Whole items at a time: copies, moves to any folder or disk, and deletions
// of a file or of a folder with all that is in it. Resource forks go with
// their files, and symbolic links stay links.

#if canImport(Glibc)
import Glibc
#elseif canImport(Musl)
import Musl
#elseif canImport(Android)
import Android
#elseif canImport(Darwin)
import Darwin
#endif
import GraphiteCore

/// What a copy or a move may do.
public struct TransferOptions: OptionSet, Hashable, Sendable {

    public var rawValue: UInt32

    public init(rawValue: UInt32) { self.rawValue = rawValue }

    /// The new item takes the place of one with its name.
    public static let overwrite = TransferOptions(rawValue: 1)
    /// Items in a folder that can't be read are left out.
    public static let skipsPermissionErrors = TransferOptions(rawValue: 2)
    /// A move to another disk, which would be a copy, isn't done.
    public static let sameVolumeOnly = TransferOptions(rawValue: 4)
}

/// How many items there are, a folder and all in it, and the bytes of their
/// forks.
public struct TransferSize: Hashable, Sendable {

    public var items: Int
    public var bytes: Int64

    public init(items: Int = 0, bytes: Int64 = 0) {
        self.items = items
        self.bytes = bytes
    }
}

public extension FileSystem {

    /// Hears how much is copied so far, and says whether to go on.
    typealias TransferProgress = (TransferSize) -> Bool

    /// The items at a path, and the bytes in them.
    func transferSize(at path: String) throws(MacError) -> TransferSize {
        guard let item = LinkStatus(path: path) else { throw MacError(errno: POSIX.errorNumber) }
        var size = TransferSize(items: 1)
        switch item.kind {
        case .folder:
            // What can't be read counts as nothing.
            for name in (try? contents(ofFolder: path)) ?? [] {
                guard let inner = try? transferSize(at: Paths.appending(name, to: path)) else { continue }
                size.items += inner.items
                size.bytes += inner.bytes
            }
        case .file:
            size.bytes = item.size + (LinkStatus(path: Self.appleDoublePath(of: path))?.size ?? 0)
        case .link, .other:
            break
        }
        return size
    }

    /// Copies an item into a folder, under its own name or another, and
    /// tells where the copy is.
    ///
    /// The copy gets its name when all of it is there: a copy that fails or
    /// is stopped leaves nothing, and what it would replace as it was.
    @discardableResult
    func copyItem(
        at path: String, into folder: String, named name: String? = nil, options: TransferOptions = [], progress: TransferProgress = { _ in true }
    ) throws(MacError) -> String {
        let target = try transferTarget(of: path, folder: folder, name: name)
        guard target != path else { throw .duplicateFileName }
        guard options.contains(.overwrite) || LinkStatus(path: target) == nil else { throw .duplicateFileName }
        // Replacing a folder that holds the item would delete the item.
        guard !path.hasPrefix(target + "/") else { throw .fileBusy }
        var done = TransferSize()
        // The names are read before the copy is made, so that a folder can be
        // copied into itself.
        let plan = try plan(path, options)
        let temporary = temporaryPath(in: folder)
        do {
            try write(plan, to: temporary, &done, progress)
            try put(temporary, at: target)
        } catch {
            discard(temporary)
            throw error
        }
        return target
    }

    /// Moves an item into a folder, under its own name or another, and tells
    /// where it is then. On another disk it is copied and then deleted.
    @discardableResult
    func moveItem(
        at path: String, into folder: String, named name: String? = nil, options: TransferOptions = [], progress: TransferProgress = { _ in true }
    ) throws(MacError) -> String {
        let target = try transferTarget(of: path, folder: folder, name: name)
        guard target != path else { return path }
        guard path != "/", !target.hasPrefix(path + "/") else { throw .badMove }
        guard !path.hasPrefix(target + "/") else { throw .fileBusy }
        guard LinkStatus(path: path)?.device == ItemStatus(path: folder)?.device else {
            guard !options.contains(.sameVolumeOnly) else { throw .differentVolume }
            // Leaving out what can't be read would lose it.
            let copy = try copyItem(at: path, into: folder, named: name, options: options.subtracting(.skipsPermissionErrors), progress: progress)
            try deleteItem(at: path)
            return copy
        }
        guard options.contains(.overwrite) || LinkStatus(path: target) == nil || isSameItem(path, target) else { throw .duplicateFileName }
        if isSameItem(path, target) {
            // Only the case of its name changes.
            try move(path, to: target)
        } else {
            try put(path, at: target)
        }
        return target
    }

    /// Moves an item into a trash folder, under its name or, where that is
    /// taken, its name with a number before the suffix.
    @discardableResult
    func trashItem(at path: String, folder: String, options: TransferOptions = []) throws(MacError) -> String {
        guard LinkStatus(path: path) != nil else { throw MacError(errno: POSIX.errorNumber) }
        guard Paths.parent(of: path) != folder else { return path }
        return try moveItem(at: path, into: folder, named: unusedName(like: Paths.name(of: path), inFolder: folder), options: options.subtracting(.overwrite))
    }

    /// Deletes an item, a folder with all that is in it.
    func deleteItem(at path: String) throws(MacError) {
        guard let item = LinkStatus(path: path) else { throw MacError(errno: POSIX.errorNumber) }
        if item.kind == .folder {
            guard let names = POSIX.names(inFolder: path) else { throw .permission }
            for name in names {
                let inner = Paths.appending(name, to: path)
                // An AppleDouble file may have gone with its file.
                if LinkStatus(path: inner) != nil { try deleteItem(at: inner) }
            }
            guard rmdir(path) == 0 else { throw MacError(errno: errno) }
        } else {
            guard unlink(path) == 0 else { throw MacError(errno: errno) }
        }
        unlink(Self.appleDoublePath(of: path))
    }

    /// A name, or that name with a number, that no item of a folder has.
    func unusedName(like name: String, inFolder folder: String) -> String {
        guard LinkStatus(path: Paths.appending(name, to: folder)) != nil else { return name }
        var stem = Substring(name), suffix = Substring()
        if let dot = name.lastIndex(of: "."), dot != name.startIndex {
            stem = name[..<dot]
            suffix = name[dot...]
        }
        var number = 2
        while true {
            let numbered = "\(stem) \(number)\(suffix)"
            if LinkStatus(path: Paths.appending(numbered, to: folder)) == nil { return numbered }
            number += 1
        }
    }
}

// MARK: - How it is done

/// What lstat tells of an item: of a link itself, not of what it is to.
private struct LinkStatus {

    enum Kind { case file, folder, link, other }

    var kind: Kind
    var mode: UInt32
    var size: Int64
    var device: UInt64
    var inode: UInt64
    private var info: stat

    init?(path: String) {
        info = stat()
        guard lstat(path, &info) == 0 else { return nil }
        mode = UInt32(truncatingIfNeeded: info.st_mode) & 0o7777
        size = Int64(info.st_size)
        device = UInt64(truncatingIfNeeded: info.st_dev)
        inode = UInt64(truncatingIfNeeded: info.st_ino)
        switch UInt32(truncatingIfNeeded: info.st_mode) & UInt32(S_IFMT) {
        case UInt32(S_IFDIR): kind = .folder
        case UInt32(S_IFREG): kind = .file
        case UInt32(S_IFLNK): kind = .link
        default: kind = .other
        }
    }

    /// Gives an item this one's permissions and dates.
    func apply(to path: String) {
        guard kind != .link else { return }
        #if canImport(Darwin)
        let times = [info.st_atimespec, info.st_mtimespec]
        #else
        let times = [info.st_atim, info.st_mtim]
        #endif
        _ = times.withUnsafeBufferPointer { utimensat(AT_FDCWD, path, $0.baseAddress!, 0) }
        chmod(path, mode_t(mode))
    }
}

/// An item to copy, and those in it.
private struct TransferPlan {
    var path: String
    var status: LinkStatus
    var items: [TransferPlan] = []
}

private extension FileSystem {

    /// Where an item goes, in a folder that is there.
    func transferTarget(of path: String, folder: String, name: String?) throws(MacError) -> String {
        guard LinkStatus(path: path) != nil else { throw MacError(errno: POSIX.errorNumber) }
        guard let place = ItemStatus(path: folder) else { throw .fileNotFound }
        // errFSNotAFolder.
        guard place.isDirectory else { throw MacError(-1407) }
        let name = name ?? Paths.name(of: path)
        guard !name.isEmpty, name != ".", name != "..", !name.contains("/") else { throw .badName }
        return Paths.appending(name, to: folder)
    }

    func isSameItem(_ path: String, _ other: String) -> Bool {
        guard let one = LinkStatus(path: path), let two = LinkStatus(path: other) else { return false }
        return one.kind == .folder && one.device == two.device && one.inode == two.inode
            || path.lowercased() == other.lowercased() && one.device == two.device && one.inode == two.inode
    }

    func temporaryPath(in folder: String) -> String {
        Paths.appending(unusedName(like: ".graphite-copy-\(getpid())-\(UInt64.random(in: 0 ... .max))", inFolder: folder), to: folder)
    }

    /// Deletes what is there of a copy, whose folders may have become
    /// read-only.
    func discard(_ path: String) {
        func open(_ path: String) {
            guard LinkStatus(path: path)?.kind == .folder else { return }
            chmod(path, 0o700)
            for name in POSIX.names(inFolder: path) ?? [] { open(Paths.appending(name, to: path)) }
        }
        open(path)
        try? deleteItem(at: path)
    }

    func plan(_ path: String, _ options: TransferOptions) throws(MacError) -> TransferPlan {
        guard let status = LinkStatus(path: path) else { throw MacError(errno: POSIX.errorNumber) }
        // A pipe or a device has nothing to copy.
        guard status.kind != .other else { throw .io }
        var plan = TransferPlan(path: path, status: status)
        guard status.kind == .folder else { return plan }
        for name in try contents(ofFolder: path) {
            let inner = Paths.appending(name, to: path)
            guard options.contains(.skipsPermissionErrors) else {
                plan.items.append(try self.plan(inner, options))
                continue
            }
            if access(inner, R_OK) != 0, errno == EACCES, LinkStatus(path: inner)?.kind != .link { continue }
            do {
                plan.items.append(try self.plan(inner, options))
            } catch {
                guard error == .permission else { throw error }
            }
        }
        return plan
    }

    func write(_ plan: TransferPlan, to target: String, _ done: inout TransferSize, _ progress: TransferProgress) throws(MacError) {
        guard progress(done) else { throw .userCanceled }
        switch plan.status.kind {
        case .folder:
            // The program's own until its items are in it.
            guard mkdir(target, 0o700) == 0 else { throw MacError(errno: errno) }
            for item in plan.items {
                try write(item, to: Paths.appending(Paths.name(of: item.path), to: target), &done, progress)
            }
        case .link:
            var text = [CChar](repeating: 0, count: 4097)
            let count = readlink(plan.path, &text, text.count - 1)
            guard count >= 0 else { throw MacError(errno: errno) }
            text[count] = 0
            guard symlink(text, target) == 0 else { throw MacError(errno: errno) }
        case .file, .other:
            try writeBytes(of: plan.path, to: target, &done, progress)
        }
        let double = Self.appleDoublePath(of: plan.path)
        if let status = LinkStatus(path: double), status.kind == .file {
            let copy = Self.appleDoublePath(of: target)
            try writeBytes(of: double, to: copy, &done, progress)
            status.apply(to: copy)
        }
        plan.status.apply(to: target)
        done.items += 1
        guard progress(done) else { throw .userCanceled }
    }

    /// Gives an item its path. What was there is set aside first, and comes
    /// back if the item can't take its place.
    func put(_ path: String, at target: String) throws(MacError) {
        guard LinkStatus(path: target) != nil else { return try move(path, to: target) }
        let aside = temporaryPath(in: Paths.parent(of: target))
        try move(target, to: aside)
        do {
            try move(path, to: target)
        } catch {
            try? move(aside, to: target)
            throw error
        }
        try? deleteItem(at: aside)
    }
}

/// Copies a file's bytes. Not FileSystem's own, whose open and close hide the
/// system's.
private func writeBytes(of path: String, to target: String, _ done: inout TransferSize, _ progress: FileSystem.TransferProgress) throws(MacError) {
    let input = open(path, O_RDONLY | O_CLOEXEC)
    guard input >= 0 else { throw MacError(errno: errno) }
    defer { close(input) }
    let output = open(target, O_WRONLY | O_CREAT | O_EXCL | O_CLOEXEC, 0o600)
    guard output >= 0 else { throw MacError(errno: errno) }
    var isClosed = false
    defer { if !isClosed { close(output) } }
    var chunk = [UInt8](repeating: 0, count: 1 << 18)
    while true {
        let count = read(input, &chunk, chunk.count)
        if count == 0 { break }
        guard count > 0 else {
            if errno == EINTR { continue }
            throw MacError(errno: errno)
        }
        var start = 0
        while start < count {
            let written = chunk.withUnsafeBytes { write(output, $0.baseAddress! + start, count - start) }
            guard written > 0 else {
                if written < 0, errno == EINTR { continue }
                throw MacError(errno: errno)
            }
            start += written
        }
        done.bytes += Int64(count)
        guard progress(done) else { throw .userCanceled }
    }
    isClosed = true
    // A full disk may only be told now.
    guard close(output) == 0 else { throw MacError(errno: errno) }
}
