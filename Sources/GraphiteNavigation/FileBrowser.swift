// What a file picker shows and where it is: the folder being looked at,
// its items after the type list and the filter, the selection, and the way
// up through the path pop-up to the volume and the desktop. Standard File's
// dialogs and Navigation Services' are this with their own buttons and
// replies.

import GraphiteCore
import GraphiteFiles

/// A volume a picker can show: the desktop lists it, and the path pop-up
/// ends at it.
public struct FileBrowserVolume: Hashable, Sendable {

    /// The volume's reference number.
    public var reference: Int16

    public var name: String

    /// The POSIX folder that is the volume's root.
    public var rootPath: String

    /// Whether the Eject button can take it away: a floppy or a CD, not
    /// the startup disk.
    public var isEjectable: Bool

    public init(reference: Int16, name: String, rootPath: String, isEjectable: Bool = false) {
        self.reference = reference
        self.name = name
        self.rootPath = NavigationPaths.trimmed(rootPath)
        self.isEjectable = isEjectable
    }

    /// A File Manager's own volume, at the root.
    public init(_ volume: Volume) {
        self.init(reference: volume.reference, name: volume.name, rootPath: "/")
    }
}

/// Where a picker is looking.
public enum FileBrowserLocation: Hashable, Sendable {

    /// The desktop: the volumes, and the items in the desktop folder.
    case desktop

    /// A folder, by its POSIX path.
    case folder(String)
}

/// One row of a picker's list.
public struct FileBrowserEntry: Hashable, Sendable {

    public enum Kind: Hashable, Sendable {
        case file
        case folder
        case volume
    }

    public var kind: Kind

    /// The name as a Mac shows it: '/' where POSIX has ':'.
    public var name: String

    /// The item's POSIX path; a volume's root.
    public var path: String

    public var spec: FileSpec

    /// A file's type; zero for a folder or a volume.
    public var type: FourCharCode

    /// The item's Finder flags.
    public var finderFlags: UInt16

    /// False for a row that is drawn dimmed and can't be selected, as a
    /// save dialog draws files.
    public var isEnabled: Bool

    public init(kind: Kind, name: String, path: String, spec: FileSpec, type: FourCharCode = FourCharCode(0),
                finderFlags: UInt16 = 0, isEnabled: Bool = true) {
        self.kind = kind
        self.name = name
        self.path = path
        self.spec = spec
        self.type = type
        self.finderFlags = finderFlags
        self.isEnabled = isEnabled
    }

    /// Whether opening the row shows what's in it.
    public var isContainer: Bool { kind != .file }
}

/// One item of the path pop-up menu.
public struct FileBrowserPathItem: Hashable, Sendable {

    public var name: String

    public var location: FileBrowserLocation

    public init(name: String, location: FileBrowserLocation) {
        self.name = name
        self.location = location
    }
}

/// How a picker's list treats files.
public enum FileBrowserFiles: Hashable, Sendable {
    /// Listed, and selectable: an open dialog.
    case enabled
    /// Listed dimmed, to show what names are taken: a save dialog.
    case dimmed
    /// Not listed: a folder chooser.
    case hidden
}

/// Whether a picker lists an item. Unlike a FileFilterProc, which answers
/// true to leave a file out, this answers true to show it. What becomes of
/// an item it refuses is the picker's `dimsFilteredItems`.
public typealias FileBrowserFilter = @Sendable (FileBrowserEntry) -> Bool

/// A file picker's list and place.
public struct FileBrowser: Sendable {

    public let fileSystem: FileSystem

    /// The volumes the desktop lists, in order.
    public private(set) var volumes: [FileBrowserVolume]

    /// The folder whose items the desktop shows after the volumes, if any.
    public let desktopFolder: String?

    public private(set) var location: FileBrowserLocation

    /// The rows, sorted by name; on the desktop, the volumes first.
    public private(set) var entries: [FileBrowserEntry] = []

    /// The selected rows' indexes, in order.
    public private(set) var selection: [Int] = []

    /// Whether more than one row can be selected at once.
    public var allowsMultipleSelection = false {
        didSet { if !allowsMultipleSelection, selection.count > 1 { selection = [selection[0]] } }
    }

    /// The file types listed; nil lists files of every type.
    public var types: [FourCharCode]? { didSet { rebuild() } }

    /// Asked of each file the type list lets through.
    public var filter: FileBrowserFilter? { didSet { rebuild() } }

    /// Whether the filter is asked about folders too, as CustomGetFile's
    /// is; volumes are always listed.
    public var filtersFolders = false { didSet { rebuild() } }

    /// Whether the desktop lists the desktop folder's items after the
    /// volumes: not where only a volume can be chosen.
    public var listsDesktopItems = true { didSet { rebuild() } }

    /// Whether an item the filter refuses is listed dimmed, where it can't
    /// be selected, as Navigation Services lists it, and not left out, as
    /// Standard File leaves it.
    public var dimsFilteredItems = false { didSet { rebuild() } }

    public var files: FileBrowserFiles = .enabled { didSet { rebuild() } }

    /// Whether items whose Finder info says invisible, or whose names start
    /// with a period, are listed.
    public var showsInvisible = false { didSet { rebuild() } }

    /// A file's type where its Finder info isn't what decides it: a host
    /// that maps name extensions to types gives one here.
    public var fileType: (@Sendable (_ path: String, _ info: CatalogInfo) -> FourCharCode)? { didSet { rebuild() } }

    /// - Parameters:
    ///   - volumes: the volumes on the desktop; the File Manager's own by
    ///     default.
    ///   - desktopFolder: the folder whose items are on the desktop.
    ///   - folder: where to start; HGetVol's folder by default. The desktop
    ///     if it isn't there.
    public init(fileSystem: FileSystem, volumes: [FileBrowserVolume]? = nil, desktopFolder: String?,
                startingAt folder: String? = nil) {
        self.fileSystem = fileSystem
        self.volumes = volumes ?? [FileBrowserVolume(fileSystem.volume)]
        self.desktopFolder = desktopFolder.map(NavigationPaths.trimmed)
        let start = NavigationPaths.trimmed(folder ?? fileSystem.defaultDirectory.path)
        location = (try? fileSystem.contents(ofFolder: start)) != nil ? .folder(start) : .desktop
        rebuild()
    }

    /// A picker over the File Manager's volume, with FindFolder's desktop
    /// folder if there is one.
    public init(fileSystem: FileSystem, startingAt folder: String? = nil) {
        self.init(fileSystem: fileSystem, desktopFolder: try? fileSystem.findFolder(FolderType.desktop, create: false),
                  startingAt: folder)
    }
}

// MARK: The list

public extension FileBrowser {

    /// Reads the folder again: sfHookRebuildList. The selection is lost.
    mutating func rebuild() {
        selection = []
        switch location {
        case .desktop:
            var rows = volumes.map(entry(of:))
            if listsDesktopItems, let desktopFolder { rows += items(inFolder: desktopFolder) }
            entries = rows
        case .folder(let path):
            entries = items(inFolder: path)
        }
    }

    private func entry(of volume: FileBrowserVolume) -> FileBrowserEntry {
        let spec = FileSpec(volume: volume.reference, parent: .rootParent, name: PascalString(volume.name) ?? "")
        return FileBrowserEntry(kind: .volume, name: volume.name, path: volume.rootPath, spec: spec)
    }

    private func items(inFolder folder: String) -> [FileBrowserEntry] {
        guard let names = try? fileSystem.contents(ofFolder: folder, includingHidden: showsInvisible) else { return [] }
        var rows: [FileBrowserEntry] = []
        for name in names {
            let path = NavigationPaths.appending(name, to: folder)
            // A volume is listed as one, not as the folder it is mounted on.
            if volumes.contains(where: { $0.rootPath == path }) { continue }
            guard let info = try? fileSystem.catalogInfo(at: path) else { continue }
            let flags = info.finderInfo.flags
            if !showsInvisible, flags & FinderInfo.isInvisibleFlag != 0 { continue }
            var row = FileBrowserEntry(
                kind: info.isDirectory ? .folder : .file, name: FileNames.hfs(name), path: path,
                spec: fileSystem.spec(forPath: path), finderFlags: flags
            )
            if info.isDirectory {
                if filtersFolders, let filter, !filter(row) {
                    guard dimsFilteredItems else { continue }
                    row.isEnabled = false
                }
            } else {
                if files == .hidden { continue }
                row.type = fileType?(path, info) ?? info.finderInfo.type
                if let types, !types.contains(row.type) { continue }
                row.isEnabled = files == .enabled
                if let filter, !filter(row) {
                    guard dimsFilteredItems else { continue }
                    row.isEnabled = false
                }
            }
            rows.append(row)
        }
        return rows.sorted { a, b in
            let x = a.name.lowercased(), y = b.name.lowercased()
            return x == y ? a.name < b.name : x < y
        }
    }
}

// MARK: The selection

public extension FileBrowser {

    /// The selected rows.
    var selectedEntries: [FileBrowserEntry] { selection.map { entries[$0] } }

    /// The one selected row, if just one is.
    var selectedEntry: FileBrowserEntry? { selection.count == 1 ? entries[selection[0]] : nil }

    /// Selects a row; with `extending`, where more than one can be, adds it
    /// to the selection or takes it out. paramErr for no such row or a
    /// dimmed one.
    mutating func select(_ index: Int, extending: Bool = false) throws(MacError) {
        guard entries.indices.contains(index), entries[index].isEnabled else { throw .parameter }
        guard extending, allowsMultipleSelection else {
            selection = [index]
            return
        }
        if let at = selection.firstIndex(of: index) {
            selection.remove(at: at)
        } else {
            selection = (selection + [index]).sorted()
        }
    }

    /// Selects the row of a name, in any case; false if none can be.
    @discardableResult
    mutating func select(named name: String) -> Bool {
        let wanted = name.lowercased()
        guard let index = entries.firstIndex(where: { $0.isEnabled && $0.name.lowercased() == wanted }) else { return false }
        selection = [index]
        return true
    }

    /// Selects as typing does: the first row whose name is at or after the
    /// typed characters, else the last. False with nothing to select.
    @discardableResult
    mutating func select(typing prefix: String) -> Bool {
        let typed = prefix.lowercased()
        let enabled = entries.indices.filter { entries[$0].isEnabled }
        guard let index = enabled.first(where: { entries[$0].name.lowercased() >= typed }) ?? enabled.last else { return false }
        selection = [index]
        return true
    }

    /// Selects as an arrow key does: the row that can be selected after
    /// the last selected one, or before the first; with nothing selected,
    /// the first such row, or the last going back. False, with the
    /// selection as it was, where there is no such row.
    @discardableResult
    mutating func selectNext(forward: Bool = true) -> Bool {
        let enabled = entries.indices.filter { entries[$0].isEnabled }
        let index: Int?
        if forward {
            if let last = selection.last { index = enabled.first { $0 > last } } else { index = enabled.first }
        } else {
            if let first = selection.first { index = enabled.last { $0 < first } } else { index = enabled.last }
        }
        guard let index else { return false }
        selection = [index]
        return true
    }

    /// Every row that can be selected, where more than one can be.
    mutating func selectAll() {
        guard allowsMultipleSelection else { return }
        selection = entries.indices.filter { entries[$0].isEnabled }
    }

    mutating func deselectAll() {
        selection = []
    }
}

// MARK: Navigation

public extension FileBrowser {

    /// The volume the folder being looked at is on; nil on the desktop.
    var currentVolume: FileBrowserVolume? {
        guard case .folder(let path) = location else { return nil }
        return volume(containing: path)
    }

    private func volume(containing path: String) -> FileBrowserVolume? {
        volumes.filter { $0.rootPath == path || NavigationPaths.isInside(path, $0.rootPath) }
            .max { $0.rootPath.count < $1.rootPath.count }
    }

    private func name(of location: FileBrowserLocation) -> String {
        switch location {
        case .desktop:
            return "Desktop"
        case .folder(let path):
            if let volume = volumes.first(where: { $0.rootPath == path }) { return volume.name }
            return FileNames.hfs(NavigationPaths.name(of: path))
        }
    }

    /// The place above one: a folder's folder, the desktop above a volume
    /// or an item of the desktop folder, nothing above the desktop.
    func parent(of location: FileBrowserLocation) -> FileBrowserLocation? {
        guard case .folder(let path) = location else { return nil }
        let above = NavigationPaths.parent(of: path)
        if let desktopFolder, NavigationPaths.isInside(path, desktopFolder) {
            return above == desktopFolder ? .desktop : .folder(above)
        }
        if path == "/" || volumes.contains(where: { $0.rootPath == path }) { return .desktop }
        return .folder(above)
    }

    /// The path pop-up menu: the folder being looked at first, then each
    /// folder above it, the volume, and the desktop last.
    var pathMenu: [FileBrowserPathItem] {
        var items: [FileBrowserPathItem] = []
        var place: FileBrowserLocation? = location
        while let here = place {
            items.append(FileBrowserPathItem(name: name(of: here), location: here))
            place = parent(of: here)
        }
        return items
    }

    /// Whether there is anywhere above to go.
    var canGoToParent: Bool { location != .desktop }

    /// Shows another place. dirNFErr if the folder isn't there.
    mutating func go(to place: FileBrowserLocation) throws(MacError) {
        if case .folder(let path) = place {
            _ = try fileSystem.contents(ofFolder: path)
            location = .folder(NavigationPaths.trimmed(path))
        } else {
            location = .desktop
        }
        rebuild()
    }

    /// Opens a row that is a folder or a volume. paramErr for a file or no
    /// such row.
    mutating func open(_ index: Int) throws(MacError) {
        guard entries.indices.contains(index), entries[index].isContainer else { throw .parameter }
        try go(to: .folder(entries[index].path))
    }

    /// Goes up a folder: sfHookGoToParent. The folder come from is selected,
    /// as Standard File left it. Nothing happens on the desktop.
    mutating func goToParent() throws(MacError) {
        guard let above = parent(of: location), case .folder(let from) = location else { return }
        try go(to: above)
        if let index = entries.firstIndex(where: { $0.path == from && $0.isEnabled }) { selection = [index] }
    }

    /// Chooses an item of the path pop-up: sfHookFolderPopUp. Item 0 is the
    /// folder being looked at.
    mutating func choosePathMenuItem(_ index: Int) throws(MacError) {
        let menu = pathMenu
        guard menu.indices.contains(index) else { throw .parameter }
        if index > 0 { try go(to: menu[index].location) }
    }

    /// The Desktop button: sfHookGoToDesktop.
    mutating func goToDesktop() {
        location = .desktop
        rebuild()
    }

    /// Whether the Desktop button is enabled: not while on the desktop.
    var canGoToDesktop: Bool { location != .desktop }

    /// Whether there is another volume to switch to: the old dialogs' Drive
    /// button is dimmed with one volume.
    var canSwitchVolume: Bool { volumes.count > 1 }

    /// Shows the root of the volume after the current one, or before it:
    /// sfHookGoToNextDrive and sfHookGoToPrevDrive. From the desktop, the
    /// first or the last.
    mutating func switchVolume(forward: Bool = true) throws(MacError) {
        guard !volumes.isEmpty else { throw .noSuchVolume }
        let count = volumes.count
        var index = forward ? 0 : count - 1
        if let current = currentVolume, let at = volumes.firstIndex(of: current) {
            index = (at + (forward ? 1 : count - 1)) % count
        }
        try go(to: .folder(volumes[index].rootPath))
    }

    /// The volume the Eject button would eject: the selected one on the
    /// desktop, else the one being looked at, if it can be ejected.
    var ejectableVolume: FileBrowserVolume? {
        var volume = currentVolume
        if let selected = selectedEntry, selected.kind == .volume {
            volume = volumes.first { $0.rootPath == selected.path }
        }
        return volume?.isEjectable == true ? volume : nil
    }

    /// Whether the Eject button is enabled.
    var canEject: Bool { ejectableVolume != nil }

    /// The Eject button: takes the volume off the desktop and answers it,
    /// for the host to unmount. A picker that was looking at it shows the
    /// next volume, or the desktop when none is left. paramErr when there is
    /// nothing to eject.
    @discardableResult
    mutating func eject() throws(MacError) -> FileBrowserVolume {
        guard let volume = ejectableVolume, let index = volumes.firstIndex(of: volume) else { throw .parameter }
        let wasInside = currentVolume == volume
        volumes.remove(at: index)
        if wasInside, !volumes.isEmpty, (try? go(to: .folder(volumes[index % volumes.count].rootPath))) != nil {
            return volume
        }
        if wasInside { location = .desktop }
        rebuild()
        return volume
    }

    /// Adds a volume to the desktop, as when a disk is inserted while the
    /// dialog is up. volOnLinErr if its reference number is there already.
    mutating func insert(_ volume: FileBrowserVolume) throws(MacError) {
        guard !volumes.contains(where: { $0.reference == volume.reference }) else { throw .volumeOnLine }
        volumes.append(volume)
        if location == .desktop { rebuild() }
    }
}

// MARK: Saving

/// What a name typed into a save dialog names, in the folder being looked
/// at.
public enum FileBrowserSaveTarget: Hashable, Sendable {
    /// No item of the name: a new file.
    case new(FileSpec)
    /// A file of the name, which saving would replace.
    case existingFile(FileSpec)
    /// A folder of the name, which the dialog opens instead.
    case folder(path: String)
}

public extension FileBrowser {

    /// The most bytes in a file's name on an HFS volume.
    static var maximumFileNameLength: Int { 31 }

    /// A name for a new file, as MacRoman: bdNamErr if it is empty, longer
    /// than 31 bytes, has a colon, or has characters MacRoman doesn't.
    static func validatedFileName(_ name: String) throws(MacError) -> PascalString {
        guard let bytes = MacRoman.encode(name), !bytes.isEmpty, bytes.count <= maximumFileNameLength,
              !bytes.contains(UInt8(ascii: ":")) else { throw .badName }
        return PascalString(bytes: bytes)
    }

    /// The folder a new file goes in: the one being looked at, or the
    /// desktop folder from the desktop. dirNFErr on a desktop without one.
    var saveFolder: String {
        get throws(MacError) {
            switch location {
            case .folder(let path): return path
            case .desktop:
                guard let desktopFolder else { throw .directoryNotFound }
                return desktopFolder
            }
        }
    }

    /// What a name would save to.
    func saveTarget(named name: String) throws(MacError) -> FileBrowserSaveTarget {
        _ = try Self.validatedFileName(name)
        let folder = try saveFolder
        // The item's name as its folder spells it: a file system that tells
        // no case apart finds it however it is typed.
        let wanted = FileNames.posix(name)
        let names = (try? fileSystem.contents(ofFolder: folder)) ?? []
        let match = names.first { $0 == wanted } ?? names.first { $0.lowercased() == wanted.lowercased() }
        guard let match, let info = try? fileSystem.catalogInfo(at: NavigationPaths.appending(match, to: folder)) else {
            return .new(fileSystem.spec(forPath: NavigationPaths.appending(wanted, to: folder)))
        }
        let found = NavigationPaths.appending(match, to: folder)
        return info.isDirectory ? .folder(path: found) : .existingFile(fileSystem.spec(forPath: found))
    }

    /// The New Folder button: makes a folder in the one being looked at and
    /// opens it. dupFNErr if the name is taken.
    mutating func makeFolder(named name: String) throws(MacError) {
        _ = try Self.validatedFileName(name)
        let path = NavigationPaths.appending(FileNames.posix(name), to: try saveFolder)
        try fileSystem.createDirectory(at: path)
        try go(to: .folder(path))
    }
}

/// POSIX paths, as far as a picker needs them.
enum NavigationPaths {

    /// Without a slash at the end, except the root's.
    static func trimmed(_ path: String) -> String {
        var path = path
        while path.count > 1, path.hasSuffix("/") { path.removeLast() }
        return path
    }

    static func parent(of path: String) -> String {
        guard let slash = path.lastIndex(of: "/"), slash != path.startIndex else { return "/" }
        return String(path[..<slash])
    }

    static func name(of path: String) -> String {
        guard let slash = path.lastIndex(of: "/") else { return path }
        return String(path[path.index(after: slash)...])
    }

    static func appending(_ name: String, to folder: String) -> String {
        folder.hasSuffix("/") ? folder + name : folder + "/" + name
    }

    /// Whether a path is below a folder, not the folder itself.
    static func isInside(_ path: String, _ folder: String) -> Bool {
        folder == "/" ? path.count > 1 && path.hasPrefix("/") : path.hasPrefix(folder + "/")
    }
}
