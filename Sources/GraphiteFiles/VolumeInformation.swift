// PBHGetVInfo: a mounted volume's description, with Graphite deciding which
// volume a call names and what it reports. The host decodes the guest's
// HVolumeParam, reads the name at ioNamePtr when ioVolIndex is negative,
// writes back the fields `HVolumeParamGuestCodec.results` gives, and copies
// the outcome's `name` to ioNamePtr when that is not nil.
//
// Policies:
// - Drive numbers are volumes' positions (from 1); driver reference numbers
//   are 0, as no volume has a driver.
// - A catalog volume is read-only and reports itself locked by hardware (bit
//   7 of ioVAtrb), as a CD-ROM is; it has no free space and no dates.
// - The POSIX volume's space comes from `Volume.space`, in 16-bit block
//   counts; it does not count its files and folders, which are 0.
// - A volume number that is no mounted volume's is the POSIX volume, as for
//   other calls; an index or a name that names none is nsvErr.

import GraphiteCore

public extension FileSystem {

    /// A finished PBHGetVInfo call.
    struct VolumeInformationOutcome: Hashable, Sendable {
        public var param: HVolumeParam
        /// The volume's name, for the host to write as a Str27 at ioNamePtr
        /// if that is not 0. Nil when the call failed.
        public var name: PascalString?
        /// The guest completion routine an asynchronous call names.
        public var completion: UInt32?

        public var result: MacError { MacError(Int32(param.result)) }
    }

    /// HFS's signature word, 'BD'.
    static var hfsSignature: UInt16 { 0x4244 }

    /// ioVAtrb's bit for a volume locked by its hardware.
    static var hardwareLockedAttribute: UInt16 { 0x0080 }

    /// PBHGetVInfo. `name` is the string at ioNamePtr, which the host reads
    /// only when ioVolIndex is negative.
    func volumeInformation(_ param: HVolumeParam, name: PascalString? = nil,
                           asynchronous: Bool = false) -> VolumeInformationOutcome {
        var result = param
        let completion = asynchronous && param.completion != 0 ? param.completion : nil
        guard let reference = volumeReference(index: param.volumeIndex, name: name, volume: param.volume) else {
            result.result = Int16(truncatingIfNeeded: MacError.noSuchVolume.code)
            return VolumeInformationOutcome(param: result, name: nil, completion: completion)
        }
        let position = mountedVolumes.firstIndex(of: reference)! + 1
        result.result = 0
        result.volume = reference
        result.signature = Self.hfsSignature
        result.fileSystemID = 0
        result.driveNumber = Int16(position)
        result.driverReference = 0
        result.firstAllocationBlock = 0
        result.bitmapBlock = 0
        result.allocationPointer = 0
        result.sequenceNumber = 0
        result.writeCount = 0
        result.backupDate = 0
        result.finderInfo = [UInt8](repeating: 0, count: 32)
        let volumeName: PascalString
        if let catalog = catalog(volume: reference) {
            let statistics = catalog.statistics
            let (blockSize, blocks, _) = Volume.Space(total: UInt64(statistics.byteCount), free: 0).classic
            volumeName = catalog.volumeName
            result.creationDate = 0
            result.modificationDate = 0
            result.attributes = Self.hardwareLockedAttribute
            result.rootFileCount = UInt16(clamping: statistics.rootFileCount)
            result.allocationBlocks = max(blocks, 1)
            result.allocationBlockSize = blockSize
            result.clumpSize = blockSize
            result.freeBlocks = 0
            result.nextCatalogID = statistics.nextCatalogID
            result.fileCount = UInt32(clamping: statistics.fileCount)
            result.folderCount = UInt32(clamping: statistics.folderCount)
        } else {
            let space = volume.space ?? Volume.Space(total: 0, free: 0)
            let (blockSize, blocks, free) = space.classic
            volumeName = PascalString(volume.name) ?? "Macintosh HD"
            result.creationDate = 0
            result.modificationDate = 0
            result.attributes = 0
            result.rootFileCount = 0
            result.allocationBlocks = blocks
            result.allocationBlockSize = blockSize
            result.clumpSize = blockSize
            result.freeBlocks = free
            result.nextCatalogID = 0
            result.fileCount = 0
            result.folderCount = 0
        }
        return VolumeInformationOutcome(param: result, name: volumeName, completion: completion)
    }

    /// The volume a call names: by position for a positive index, by name
    /// (the part before a colon) then number for a negative one, and by
    /// number for 0, where 0 is the default volume.
    internal func volumeReference(index: Int16, name: PascalString?, volume reference: Int16) -> Int16? {
        let volumes = mountedVolumes
        if index > 0 {
            return Int(index) <= volumes.count ? volumes[Int(index) - 1] : nil
        }
        if index < 0, let name, !name.isEmpty {
            let bytes = name.bytes
            let volumeName = PascalString(bytes: Array(bytes[..<(bytes.firstIndex(of: UInt8(ascii: ":")) ?? bytes.endIndex)]))
            if !volumeName.isEmpty {
                let posixName = PascalString(volume.name) ?? "Macintosh HD"
                if SnapshotCatalog.sameName(volumeName, posixName) { return volume.reference }
                return volumes.compactMap { catalog(volume: $0) }
                    .first { SnapshotCatalog.sameName($0.volumeName, volumeName) }?.volume
            }
        }
        if reference == 0 { return defaultVolume }
        return volumes.contains(reference) ? reference : volume.reference
    }
}
