// Volumes beside the POSIX one: read-only snapshot catalogs mounted in a
// FileSystem. Graphite routes each call to the volume it names: volume 0 is
// the default volume (HGetVol's), and folder 0 its default folder or, on
// another volume, that volume's root. A full pathname ("Volume:Folder:File")
// goes to the volume it names, whatever volume the call gave.

import GraphiteCore

public extension FileSystem {

    /// Mounts a catalog as a volume: volOnLinErr if its reference number is
    /// already a mounted volume's, the POSIX volume's included.
    func mount(_ catalog: SnapshotCatalog) throws(MacError) {
        guard catalog.volume != volume.reference else { throw .volumeOnLine }
        try state.withLock { state throws(MacError) in
            guard !state.catalogs.contains(where: { $0.volume == catalog.volume }) else { throw .volumeOnLine }
            state.catalogs.append(catalog)
        }
    }

    /// Unmounts a catalog volume: nsvErr if none is mounted with the number,
    /// paramErr for the POSIX volume, fBsyErr while a fork of it is open. If
    /// it was the default volume, the POSIX volume's folder is again.
    func unmount(volume reference: Int16) throws(MacError) {
        guard reference != volume.reference else { throw .parameter }
        try state.withLock { state throws(MacError) in
            guard let index = state.catalogs.firstIndex(where: { $0.volume == reference }) else { throw .noSuchVolume }
            guard !state.forks.values.contains(where: { $0.volume == reference }) else { throw .fileBusy }
            state.catalogs.remove(at: index)
            if state.defaultCatalog?.volume == reference { state.defaultCatalog = nil }
        }
    }

    /// The mounted volumes' reference numbers: the POSIX volume's, then the
    /// catalogs' in the order they were mounted, as indexed calls list them.
    var mountedVolumes: [Int16] {
        [volume.reference] + state.withLock { $0.catalogs.map(\.volume) }
    }

    /// The catalog mounted with a reference number, if any.
    func catalog(volume reference: Int16) -> SnapshotCatalog? {
        state.withLock { $0.catalogs.first { $0.volume == reference } }
    }

    /// HGetVol's volume: a mounted catalog's, or the POSIX volume's.
    var defaultVolume: Int16 {
        state.withLock { $0.defaultCatalog?.volume } ?? volume.reference
    }

    /// FSpOpenDF, FSpOpenRF: opens a fork of the file a spec names, on
    /// whichever volume it is. dirNFErr if the spec's folder is not known.
    func open(_ spec: FileSpec, fork kind: ForkKind, permission: ForkPermission) throws(MacError) -> (reference: Int16, fork: Fork) {
        if let catalog = catalog(volume: spec.volume) {
            return try open(spec, in: catalog, fork: kind, permission: permission)
        }
        guard spec.volume == volume.reference else { throw .noSuchVolume }
        guard let path = path(of: spec) else { throw .directoryNotFound }
        return try open(path, fork: kind, permission: permission)
    }

    /// The catalog and folder a volume, folder and name give, or nil when
    /// they are the POSIX volume's.
    internal func routedCatalog(volume: Int16, directory: Int32,
                                name: PascalString) -> (SnapshotCatalog, DirectoryID)? {
        let (catalogs, defaultCatalog) = state.withLock { ($0.catalogs, $0.defaultCatalog) }
        guard !catalogs.isEmpty else { return nil }
        // A full pathname names its volume, whatever volume the call gave.
        if let colon = name.bytes.firstIndex(of: UInt8(ascii: ":")), colon != name.bytes.startIndex {
            let volumeName = PascalString(bytes: Array(name.bytes[..<colon]))
            if let match = catalogs.first(where: { SnapshotCatalog.sameName($0.volumeName, volumeName) }) {
                return (match, .root)
            }
        }
        let reference = volume == 0 ? (defaultCatalog?.volume ?? self.volume.reference) : volume
        guard let catalog = catalogs.first(where: { $0.volume == reference }) else { return nil }
        if directory != 0 { return (catalog, DirectoryID(UInt32(bitPattern: directory))) }
        if let defaultCatalog, defaultCatalog.volume == reference { return (catalog, defaultCatalog.directory) }
        return (catalog, .root)
    }
}
