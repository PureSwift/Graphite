// The alias record the Alias Manager of the classic Mac OS wrote, which
// programs carry in 'alis' resources. Only what finds the target by name is
// read: the record's user type and size, its version and kind, and the names
// and catalog IDs that follow (Inside Macintosh: Files, the Alias Manager).

import GraphiteCore

public struct ClassicAlias: Hashable, Sendable {

    /// The volume the target was on when the alias was made.
    public var volumeName: PascalString

    public var targetName: PascalString

    /// The folder the target was in.
    public var parent: DirectoryID

    public var isDirectory: Bool

    /// The bytes before the record's variable-length data.
    public static var fixedByteCount: Int { 150 }

    /// An alias from a whole record, as an 'alis' resource holds it: paramErr
    /// for one that is short or not version 2.
    public init(record: some Collection<UInt8>) throws(MacError) {
        let bytes = Array(record)
        guard bytes.count >= Self.fixedByteCount else { throw .parameter }
        func word(_ offset: Int) -> UInt16 { UInt16(bytes[offset]) << 8 | UInt16(bytes[offset + 1]) }
        func string(_ offset: Int, maximum: Int) throws(MacError) -> PascalString {
            let count = Int(bytes[offset])
            guard count <= maximum else { throw .parameter }
            return PascalString(bytes: Array(bytes[offset + 1 ..< offset + 1 + count]))
        }
        guard word(6) == 2 else { throw .parameter }
        isDirectory = word(8) == 1
        volumeName = try string(10, maximum: 27)
        parent = DirectoryID(UInt32(word(46)) << 16 | UInt32(word(48)))
        targetName = try string(50, maximum: 63)
        guard !targetName.isEmpty else { throw .parameter }
    }

    /// ResolveAlias on a catalog: the target by its name, in the folder of the
    /// file the alias is relative to, else in the first folder that has it,
    /// looking level by level from the root. fnfErr when no folder has it.
    public func resolve(from file: FileSpec?, in catalog: SnapshotCatalog) throws(MacError) -> FileSpec {
        func target(in folder: DirectoryID) -> FileSpec? {
            let spec = FileSpec(volume: catalog.volume, parent: folder, name: targetName)
            switch catalog.item(spec) {
            case .file where !isDirectory: return spec
            case .folder where isDirectory: return spec
            default: return nil
            }
        }
        if let file, file.volume == catalog.volume, let found = target(in: file.parent) { return found }
        var folders: [DirectoryID] = [.root]
        var next = 0
        while next < folders.count {
            let folder = folders[next]
            next += 1
            if let found = target(in: folder) { return found }
            for spec in try catalog.contents(ofFolder: folder) {
                if case .folder(let id) = catalog.item(spec) { folders.append(id) }
            }
        }
        throw .fileNotFound
    }
}
