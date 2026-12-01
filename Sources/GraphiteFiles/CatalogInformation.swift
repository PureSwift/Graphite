// PBGetCatInfo on any mounted volume, with Graphite deciding which item a
// call names and what it reports. The host decodes the guest's CInfoPBRec,
// reads the name at ioNamePtr when ioFDirIndex is 0, writes back the record's
// `results`, and copies the outcome's `name` to ioNamePtr when that is not
// nil and ioNamePtr is not 0.

import GraphiteCore

public extension FileSystem {

    /// A finished PBGetCatInfo call.
    struct CatalogInfoOutcome: Hashable, Sendable {
        public var param: CatalogInfoParam
        /// The item's name, which the call returns when ioFDirIndex is not 0.
        public var name: PascalString?
        /// The guest completion routine an asynchronous call names.
        public var completion: UInt32?

        public var result: MacError { MacError(Int32(param.result)) }
    }

    /// The item a volume, folder, name and index name, on whichever volume:
    /// the folder itself for a negative index, the folder's item at a
    /// position (from 1, in HFS catalog order) for a positive one, and the item the name gives,
    /// as FSMakeFSSpec resolves it, for 0. fnfErr if there is none.
    func catalogInfo(volume: Int16, directory: Int32, name: PascalString,
                     index: Int16) throws(MacError) -> (name: PascalString, info: CatalogInfo) {
        if let (catalog, folder) = routedCatalog(volume: volume, directory: directory, name: index == 0 ? name : "") {
            let spec: FileSpec
            if index < 0 {
                spec = try catalog.spec(ofFolder: folder)
            } else if index > 0 {
                spec = try catalog.item(at: Int(index), inFolder: folder)
            } else {
                let made = try catalog.makeSpec(volume: catalog.volume, directory: folder, name: name)
                guard made.exists else { throw .fileNotFound }
                spec = made.spec
            }
            return (spec.name, try catalog.catalogInfo(spec))
        }
        let path: String
        if index == 0 {
            let made = try makeSpec(volume: volume, directory: directory, name: name)
            guard made.exists, let found = self.path(of: made.spec) else { throw .fileNotFound }
            path = found
        } else {
            guard let folder = folder(volume: volume, directory: directory) else { throw .directoryNotFound }
            if index < 0 {
                path = folder
            } else {
                // As an HFS catalog lists a folder: by the items' Mac names,
                // in RelString's order.
                let items = try contents(ofFolder: folder).map { name in
                    let path = Paths.appending(name, to: folder)
                    return (path: path, name: spec(forPath: path).name)
                }.sorted {
                    TextUtilities.relString($0.name, $1.name, caseSensitive: false, diacriticSensitive: true) < 0
                }
                guard Int(index) <= items.count else { throw .fileNotFound }
                path = items[Int(index) - 1].path
            }
        }
        return (spec(forPath: path).name, try catalogInfo(at: path))
    }

    /// PBGetCatInfo. `name` is the string at ioNamePtr, which the host reads
    /// only when ioFDirIndex is 0; nil or empty names the folder ioDirID.
    func getCatalogInfo(_ param: CatalogInfoParam, name: PascalString? = nil,
                        asynchronous: Bool = false) -> CatalogInfoOutcome {
        var result = param
        let completion = asynchronous && param.completion != 0 ? param.completion : nil
        let found: (name: PascalString, info: CatalogInfo)
        do throws(MacError) {
            found = try catalogInfo(volume: param.volume, directory: Int32(bitPattern: param.directoryID),
                                    name: name ?? "", index: param.directoryIndex)
        } catch {
            result.result = Int16(truncatingIfNeeded: error.code)
            return CatalogInfoOutcome(param: result, name: nil, completion: completion)
        }
        let info = found.info
        result.result = 0
        result.forkReference = 0
        result.zero(26 ..< 28)
        result.attributes = (info.isDirectory ? CatalogInfoParam.Attribute.directory : 0)
            | (info.isLocked ? CatalogInfoParam.Attribute.locked : 0)
        result.zero(31 ..< 32)
        result.finderInfo = info.finderInfo
        result.directoryID = info.nodeID
        result.zero(52 ..< 72)
        if info.isDirectory {
            result.folderItemCount = UInt16(clamping: info.valence)
        } else {
            result.dataLogicalLength = Int32(clamping: info.dataLogicalSize)
            result.dataPhysicalLength = Int32(clamping: info.dataPhysicalSize)
            result.resourceLogicalLength = Int32(clamping: info.resourceLogicalSize)
            result.resourcePhysicalLength = Int32(clamping: info.resourcePhysicalSize)
        }
        result.created = info.created.classicSeconds
        result.modified = info.contentModified.classicSeconds
        result.backedUp = 0
        result.parentID = info.parentID.rawValue
        result.zero(104 ..< CatalogInfoParam.byteCount)
        return CatalogInfoOutcome(param: result, name: param.directoryIndex != 0 ? found.name : nil,
                                  completion: completion)
    }
}
