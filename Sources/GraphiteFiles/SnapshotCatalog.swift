// A read-only volume of host-provided files: a catalog of folders and files
// whose forks are immutable bytes, such as an application's forks extracted
// from a MacBinary archive. Graphite owns its catalog IDs, how names compare
// and how FSSpecs and partial pathnames resolve; the host supplies the bytes.
//
// IDs are as HFS numbers them: the root's parent is 1, the root 2, and the
// other folders and files share catalog node IDs from 16, given depth-first
// in the order the host lists them. Names compare as HFS compares them: case
// does not matter, diacritics do. A folder lists its items as an HFS catalog
// does, in RelString's order of their names, whatever order the host gave.

import GraphiteCore

public struct SnapshotCatalog: Sendable {

    /// A file the host provides.
    public struct File: Hashable, Sendable {

        /// At most 31 bytes, with no colon.
        public var name: PascalString

        public var dataFork: [UInt8]

        public var resourceFork: [UInt8]

        public var finderInfo: FinderInfo

        public init(name: PascalString, dataFork: [UInt8] = [], resourceFork: [UInt8] = [],
                    finderInfo: FinderInfo = FinderInfo()) {
            self.name = name
            self.dataFork = dataFork
            self.resourceFork = resourceFork
            self.finderInfo = finderInfo
        }
    }

    /// A file or a folder of more entries, as the host lists them.
    public indirect enum Entry: Hashable, Sendable {
        case file(File)
        case folder(PascalString, [Entry])
    }

    /// An item in the catalog, by its catalog node ID.
    public enum Item: Hashable, Sendable {
        case folder(DirectoryID)
        case file(UInt32)
    }

    /// The most bytes in a file or folder name on HFS.
    public static var nameLength: Int { 31 }

    /// The most bytes in an HFS volume name.
    public static var volumeNameLength: Int { 27 }

    /// The first catalog node ID HFS gives an item of its own.
    static var firstNodeID: UInt32 { 16 }

    public let volume: Int16

    public let volumeName: PascalString

    private struct Node: Sendable {
        var name: PascalString
        var parent: DirectoryID
        var file: File?
        var children: [UInt32]
    }

    private let nodes: [UInt32: Node]

    /// - Throws: bdNamErr for an empty or too long name, or one with a
    ///   colon; dupFNErr for two names in a folder that HFS compares equal.
    public init(volume: Int16, name: PascalString, contents: [Entry]) throws(MacError) {
        guard volume < 0 else { throw .parameter }
        guard Self.isValid(name, length: Self.volumeNameLength) else { throw .badName }
        self.volume = volume
        volumeName = name
        var nodes: [UInt32: Node] = [
            DirectoryID.root.rawValue: Node(name: name, parent: .rootParent, file: nil, children: [])
        ]
        var next = Self.firstNodeID
        try Self.add(contents, to: .root, nodes: &nodes, next: &next)
        self.nodes = nodes
    }

    private static func add(_ entries: [Entry], to folder: DirectoryID,
                            nodes: inout [UInt32: Node], next: inout UInt32) throws(MacError) {
        for entry in entries {
            let name: PascalString
            switch entry {
            case .file(let file): name = file.name
            case .folder(let folderName, _): name = folderName
            }
            guard isValid(name, length: nameLength) else { throw .badName }
            let siblings = nodes[folder.rawValue]!.children
            guard !siblings.contains(where: { sameName(nodes[$0]!.name, name) }) else { throw .duplicateFileName }
            guard next != 0 else { throw .directoryFull }
            let id = next
            next &+= 1
            nodes[folder.rawValue]!.children.append(id)
            switch entry {
            case .file(let file):
                nodes[id] = Node(name: name, parent: folder, file: file, children: [])
            case .folder(_, let contents):
                nodes[id] = Node(name: name, parent: folder, file: nil, children: [])
                try add(contents, to: DirectoryID(id), nodes: &nodes, next: &next)
            }
        }
        // HFS keeps a folder's items in its catalog's key order: names by
        // RelString, case-insensitive and diacritic-sensitive. Names equal by
        // that comparison were rejected above, so the order is total.
        let named = nodes
        nodes[folder.rawValue]!.children.sort { first, second in
            TextUtilities.relString(named[first]!.name, named[second]!.name,
                                    caseSensitive: false, diacriticSensitive: true) < 0
        }
    }

    private static func isValid(_ name: PascalString, length: Int) -> Bool {
        !name.isEmpty && name.count <= length && !name.bytes.contains(UInt8(ascii: ":"))
    }

    /// HFS's comparison: case-insensitive and diacritic-sensitive.
    static func sameName(_ first: PascalString, _ second: PascalString) -> Bool {
        TextUtilities.equalString(first, second, caseSensitive: false, diacriticSensitive: true)
    }

    // MARK: Statistics

    /// What PBHGetVInfo reports of the catalog.
    public struct Statistics: Hashable, Sendable {
        /// Files directly in the root folder.
        public var rootFileCount: Int
        /// Files on the volume.
        public var fileCount: Int
        /// Folders on the volume, not counting the root.
        public var folderCount: Int
        /// Both forks of every file, in bytes.
        public var byteCount: Int
        /// The catalog node ID the next item would have.
        public var nextCatalogID: UInt32
    }

    public var statistics: Statistics {
        let files = nodes.values.filter { $0.file != nil }
        return Statistics(
            rootFileCount: nodes[DirectoryID.root.rawValue]!.children.filter { nodes[$0]!.file != nil }.count,
            fileCount: files.count,
            folderCount: nodes.count - files.count - 1,
            byteCount: files.reduce(0) { $0 + $1.file!.dataFork.count + $1.file!.resourceFork.count },
            nextCatalogID: max(Self.firstNodeID, (nodes.keys.max() ?? 0) &+ 1)
        )
    }

    // MARK: Items

    /// The item a spec names, if it is in the catalog.
    public func item(_ spec: FileSpec) -> Item? {
        guard spec.volume == volume else { return nil }
        if spec.parent == .rootParent {
            return Self.sameName(spec.name, volumeName) ? .folder(.root) : nil
        }
        guard let id = child(named: spec.name, in: spec.parent) else { return nil }
        return nodes[id]!.file == nil ? .folder(DirectoryID(id)) : .file(id)
    }

    /// The file a spec names: fnfErr if there is none, or it is a folder.
    public func file(_ spec: FileSpec) throws(MacError) -> File {
        guard spec.volume == volume else { throw .noSuchVolume }
        guard spec.parent == .rootParent || isFolder(spec.parent) else { throw .directoryNotFound }
        guard case .file(let id) = item(spec), let file = nodes[id]?.file else { throw .fileNotFound }
        return file
    }

    /// The spec of a folder: the volume's own for the root.
    public func spec(ofFolder id: DirectoryID) throws(MacError) -> FileSpec {
        guard isFolder(id), let node = nodes[id.rawValue] else { throw .directoryNotFound }
        return FileSpec(volume: volume, parent: node.parent, name: node.name)
    }

    /// The items in a folder, in HFS catalog order.
    public func contents(ofFolder id: DirectoryID) throws(MacError) -> [FileSpec] {
        guard isFolder(id), let node = nodes[id.rawValue] else { throw .directoryNotFound }
        return node.children.map { FileSpec(volume: volume, parent: id, name: nodes[$0]!.name) }
    }

    /// The item at a position in a folder, from 1, in HFS catalog order:
    /// dirNFErr if the folder is not there, fnfErr past its last item.
    public func item(at index: Int, inFolder id: DirectoryID) throws(MacError) -> FileSpec {
        let items = try contents(ofFolder: id)
        guard index >= 1, index <= items.count else { throw .fileNotFound }
        return items[index - 1]
    }

    /// What PBGetCatInfo reports of an item. The catalog has no dates, and
    /// its files are not locked one by one: the volume is (see
    /// `FileSystem.volumeInformation`).
    public func catalogInfo(_ spec: FileSpec) throws(MacError) -> CatalogInfo {
        guard spec.volume == volume else { throw .noSuchVolume }
        guard let item = item(spec) else {
            guard spec.parent == .rootParent || isFolder(spec.parent) else { throw .directoryNotFound }
            throw .fileNotFound
        }
        let never = MacDate(seconds: 0)
        func physical(_ count: Int) -> Int64 { Int64((count + 511) / 512 * 512) }
        switch item {
        case .folder(let id):
            let node = nodes[id.rawValue]!
            return CatalogInfo(isDirectory: true, parentID: node.parent, nodeID: id.rawValue,
                               created: never, contentModified: never, attributeModified: never, accessed: never,
                               valence: UInt32(node.children.count))
        case .file(let id):
            let node = nodes[id]!, file = node.file!
            return CatalogInfo(isDirectory: false, parentID: node.parent, nodeID: id,
                               created: never, contentModified: never, attributeModified: never, accessed: never,
                               dataLogicalSize: Int64(file.dataFork.count), dataPhysicalSize: physical(file.dataFork.count),
                               resourceLogicalSize: Int64(file.resourceFork.count),
                               resourcePhysicalSize: physical(file.resourceFork.count),
                               finderInfo: file.finderInfo)
        }
    }

    private func isFolder(_ id: DirectoryID) -> Bool {
        guard let node = nodes[id.rawValue] else { return false }
        return node.file == nil
    }

    private func child(named name: PascalString, in folder: DirectoryID) -> UInt32? {
        guard isFolder(folder) else { return nil }
        return nodes[folder.rawValue]!.children.first { Self.sameName(nodes[$0]!.name, name) }
    }

    // MARK: FSMakeFSSpec

    /// FSMakeFSSpec within this volume, from a folder and a name that may be
    /// a partial pathname (":Folder:File", "::Sibling") or a full one
    /// ("Volume:Folder:File"). An empty name names the folder itself.
    ///
    /// The caller resolves volume 0 and folder 0, the default volume and
    /// folder, before calling. `exists` is false for an item that is not
    /// there in a folder that is, whose spec has the name as given; an item
    /// that is there has its name as the catalog spells it.
    ///
    /// - Throws: nsvErr for another volume or a full pathname naming one,
    ///   dirNFErr for a folder that is not there (or a path through a file
    ///   or above the root), bdNamErr for a name longer than HFS allows.
    ///   Checked against Mac OS 9.2.2 (`ReferenceTests/Retro68`).
    public func makeSpec(volume: Int16, directory: DirectoryID,
                         name: PascalString) throws(MacError) -> (spec: FileSpec, exists: Bool) {
        guard volume == self.volume else { throw .noSuchVolume }
        var folder = directory
        if folder == .rootParent, !name.bytes.contains(UInt8(ascii: ":")) {
            // The root's parent holds only the root, named as the volume.
            guard !name.isEmpty else { throw .directoryNotFound }
            guard Self.sameName(name, volumeName) else {
                return (FileSpec(volume: volume, parent: .rootParent, name: name), false)
            }
            return (FileSpec(volume: volume, parent: .rootParent, name: volumeName), true)
        }
        var bytes = name.bytes[...]
        let colon = UInt8(ascii: ":")
        if let first = bytes.firstIndex(of: colon), first != bytes.startIndex {
            // A full pathname: the volume's name, then the path from its root.
            guard Self.sameName(PascalString(bytes: Array(bytes[..<first])), volumeName) else { throw .noSuchVolume }
            folder = .root
            bytes = bytes[(first + 1)...]
        } else {
            guard isFolder(folder) else { throw .directoryNotFound }
            if bytes.first == colon { bytes = bytes.dropFirst() }
        }
        if bytes.isEmpty { return (try spec(ofFolder: folder), true) }
        let parts = bytes.split(separator: colon, omittingEmptySubsequences: false)
        // Each empty part but a last one ("Folder:") is a step up.
        for (index, part) in parts.enumerated() {
            let isLast = index == parts.count - 1
            if part.isEmpty {
                if isLast { break }
                guard folder != .root, let node = nodes[folder.rawValue] else { throw .directoryNotFound }
                folder = node.parent
                continue
            }
            guard part.count <= Self.nameLength else { throw .badName }
            let partName = PascalString(bytes: Array(part))
            // Mac OS 9.2.2 treats a trailing colon on the last name like none:
            // ":File:" names the file, and ":Missing:" is fnfErr with a spec.
            let trailingColon = index == parts.count - 2 && parts[parts.count - 1].isEmpty
            if isLast || trailingColon {
                guard let id = child(named: partName, in: folder) else {
                    return (FileSpec(volume: volume, parent: folder, name: partName), false)
                }
                return (FileSpec(volume: volume, parent: folder, name: nodes[id]!.name), true)
            }
            guard let id = child(named: partName, in: folder), nodes[id]!.file == nil else {
                throw .directoryNotFound
            }
            folder = DirectoryID(id)
        }
        return (try spec(ofFolder: folder), true)
    }
}

// MARK: - Opening forks

public extension FileSystem {

    /// Opens a fork of a catalog's file, with its own mark and a reference
    /// number from the same table as other open forks. The catalog is read
    /// only: fsCurPerm and fsRdPerm open for reading, and asking to write
    /// fails with permErr, as for a locked file.
    func open(_ spec: FileSpec, in catalog: SnapshotCatalog, fork kind: ForkKind,
              permission: ForkPermission) throws(MacError) -> (reference: Int16, fork: Fork) {
        let file = try catalog.file(spec)
        let bytes = kind == .data ? file.dataFork : file.resourceFork
        let fork = try Fork(snapshot: bytes, kind: kind, permission: permission,
                            path: catalog.volumeName.string + ":" + spec.name.string)
        return try registerOpenFork(fork, volume: catalog.volume)
    }
}
