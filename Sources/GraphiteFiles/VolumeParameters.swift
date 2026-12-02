// PBHGetVolParms: what a volume can do, in the GetVolParmsInfoBuffer Mac OS
// 9.2.2 fills (ReferenceTests/Retro68/VolumeParms-macos-9.2.2-ppc.txt). The
// buffer is 24 bytes whatever the caller asks for: a smaller request gets
// its first fields, a field it cuts short reads as zeros (4 bytes gave the
// version and 0x0000, not 0x91E4), and a larger one the 24; ioActCount says
// how many bytes.
// Every volume Graphite mounts is described as the plain HFS volume the
// capture ran from, which names of 31 bytes fit.

import GraphiteCore

/// The GetVolParmsInfoBuffer's fields, version 3.
public struct VolumeParameters: Hashable, Sendable {

    /// vMVersion.
    public var version: Int16 = 3
    /// vMAttrib: HFS's, with a desktop database, catalog search and file IDs;
    /// 0x91E49FFC on the volumes of the capture.
    public var attributes: UInt32 = 0x91E4_9FFC
    /// vMLocalHand: no volume had a handle to its local data.
    public var localHandle: UInt32 = 0
    /// vMServerAdr: no volume was on a server.
    public var serverAddress: Int32 = 0
    /// vMVolumeGrade.
    public var grade: Int32 = 0
    /// vMForeignPrivID.
    public var foreignPrivilegeModel: Int16 = 0
    /// vMExtendedAttributes: 0x120E on an HFS volume (HFS+ API, catalog search,
    /// FSExchangeObjects, file block mapping, symbolic links), 0x127E on an
    /// HFS+ volume, which adds files over 2 GB, long and multi-script names.
    public var extendedAttributes: UInt32 = 0x0000_120E

    public init() {}

    /// The buffer's size in bytes.
    public static let byteCount = 24

    /// The buffer's fields in order, each in the guest's byte order.
    private var fields: [[UInt8]] {
        func u16(_ value: UInt16) -> [UInt8] { [UInt8(truncatingIfNeeded: value >> 8), UInt8(truncatingIfNeeded: value)] }
        func u32(_ value: UInt32) -> [UInt8] { u16(UInt16(truncatingIfNeeded: value >> 16)) + u16(UInt16(truncatingIfNeeded: value)) }
        return [u16(UInt16(bitPattern: version)), u32(attributes), u32(localHandle), u32(UInt32(bitPattern: serverAddress)),
                u32(UInt32(bitPattern: grade)), u16(UInt16(bitPattern: foreignPrivilegeModel)), u32(extendedAttributes)]
    }

    /// The whole buffer, in the guest's byte order.
    public var bytes: [UInt8] { fields.flatMap { $0 } }

    /// What a call for `count` bytes writes: whole fields, and zeros for the
    /// part of a field the count cuts through.
    public func bytes(count: Int) -> [UInt8] {
        var data: [UInt8] = []
        for field in fields where data.count < count {
            let room = count - data.count
            data += room >= field.count ? field : [UInt8](repeating: 0, count: room)
        }
        return data
    }
}

public extension FileSystem {

    /// A finished PBHGetVolParms call.
    struct VolumeParametersOutcome: Hashable, Sendable {
        public var result: MacError
        /// What the host writes at ioBuffer: the first bytes of the buffer, as
        /// many as ioActCount says. Empty when the call failed.
        public var buffer: [UInt8]
        /// ioActCount, for the host to write when the call succeeded.
        public var actualCount: Int32?
    }

    /// PBHGetVolParms for a volume number (0 is the default volume) and an
    /// ioReqCount. nsvErr for a number that is no mounted volume's, and then
    /// the caller's buffer and ioActCount stay as they were. The name at
    /// ioNamePtr is not used.
    func volumeParameters(volume reference: Int16, requestCount: Int32) -> VolumeParametersOutcome {
        guard reference == 0 || mountedVolumes.contains(reference) else {
            return VolumeParametersOutcome(result: .noSuchVolume, buffer: [], actualCount: nil)
        }
        let count = Int(min(max(requestCount, 0), Int32(VolumeParameters.byteCount)))
        return VolumeParametersOutcome(result: .success, buffer: VolumeParameters().bytes(count: count),
                                       actualCount: Int32(count))
    }
}
