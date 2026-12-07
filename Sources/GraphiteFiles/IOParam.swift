// The IOParam variant of the File Manager's ParamBlockRec, as a program
// passes it to PBRead, PBSetFPos and the other I/O calls, and its 50-byte
// guest representation. Guest addresses stay opaque 32-bit values: Graphite
// never dereferences them, the host does.

import GraphiteCore

/// An IOParam's fields, by their Inside Macintosh names.
public struct IOParam: Hashable, Sendable {

    /// qLink: the next queue element, a guest address.
    public var queueLink: UInt32

    /// qType.
    public var queueType: Int16

    /// ioTrap: the trap word the call came through.
    public var trap: UInt16

    /// ioCmdAddr: a guest address.
    public var commandAddress: UInt32

    /// ioCompletion: the completion routine for an asynchronous call, a guest
    /// address; 0 for none.
    public var completion: UInt32

    /// ioResult.
    public var result: Int16

    /// ioNamePtr: a guest address.
    public var namePointer: UInt32

    /// ioVRefNum.
    public var volume: Int16

    /// ioRefNum.
    public var reference: Int16

    /// ioVersNum.
    public var version: Int8

    /// ioPermssn.
    public var permission: Int8

    /// ioMisc: a guest address or value.
    public var miscellaneous: UInt32

    /// ioBuffer: a guest address.
    public var buffer: UInt32

    /// ioReqCount.
    public var requestCount: Int32

    /// ioActCount.
    public var actualCount: Int32

    /// ioPosMode.
    public var positionMode: UInt16

    /// ioPosOffset.
    public var positionOffset: Int32

    public init(queueLink: UInt32 = 0, queueType: Int16 = 0, trap: UInt16 = 0, commandAddress: UInt32 = 0,
                completion: UInt32 = 0, result: Int16 = 0, namePointer: UInt32 = 0, volume: Int16 = 0,
                reference: Int16 = 0, version: Int8 = 0, permission: Int8 = 0, miscellaneous: UInt32 = 0,
                buffer: UInt32 = 0, requestCount: Int32 = 0, actualCount: Int32 = 0,
                positionMode: UInt16 = 0, positionOffset: Int32 = 0) {
        self.queueLink = queueLink
        self.queueType = queueType
        self.trap = trap
        self.commandAddress = commandAddress
        self.completion = completion
        self.result = result
        self.namePointer = namePointer
        self.volume = volume
        self.reference = reference
        self.version = version
        self.permission = permission
        self.miscellaneous = miscellaneous
        self.buffer = buffer
        self.requestCount = requestCount
        self.actualCount = actualCount
        self.positionMode = positionMode
        self.positionOffset = positionOffset
    }
}

/// The 50-byte Classic guest representation of an IOParam. Fields are
/// big-endian and two-byte aligned: ioPosOffset, a 32-bit field, begins at
/// byte 46, so each field is assembled from bytes and never loaded whole.
public enum IOParamGuestCodec {

    public static let byteCount = 50

    /// Byte offsets of the fields a synchronous call writes back.
    public enum Offset {
        public static let result = 16
        public static let miscellaneous = 28
        public static let actualCount = 40
        public static let positionOffset = 46
    }

    /// Rejects truncated records. Trailing bytes are ignored, so a record can
    /// be decoded from a larger guest buffer.
    public static func decode(_ bytes: some Collection<UInt8>) throws(MacError) -> IOParam {
        let data = Array(bytes.prefix(byteCount))
        guard data.count == byteCount else { throw .parameter }
        func u16(_ at: Int) -> UInt16 { UInt16(data[at]) << 8 | UInt16(data[at + 1]) }
        func u32(_ at: Int) -> UInt32 { UInt32(u16(at)) << 16 | UInt32(u16(at + 2)) }
        return IOParam(
            queueLink: u32(0), queueType: Int16(bitPattern: u16(4)), trap: u16(6), commandAddress: u32(8),
            completion: u32(12), result: Int16(bitPattern: u16(16)), namePointer: u32(18),
            volume: Int16(bitPattern: u16(22)), reference: Int16(bitPattern: u16(24)),
            version: Int8(bitPattern: data[26]), permission: Int8(bitPattern: data[27]),
            miscellaneous: u32(28), buffer: u32(32), requestCount: Int32(bitPattern: u32(36)),
            actualCount: Int32(bitPattern: u32(40)), positionMode: u16(44),
            positionOffset: Int32(bitPattern: u32(46))
        )
    }

    /// Encodes a complete record.
    public static func encode(_ param: IOParam) -> [UInt8] {
        var data: [UInt8] = []
        data.reserveCapacity(byteCount)
        func u16(_ value: UInt16) { data += [UInt8(truncatingIfNeeded: value >> 8), UInt8(truncatingIfNeeded: value)] }
        func u32(_ value: UInt32) { u16(UInt16(truncatingIfNeeded: value >> 16)); u16(UInt16(truncatingIfNeeded: value)) }
        u32(param.queueLink)
        u16(UInt16(bitPattern: param.queueType))
        u16(param.trap)
        u32(param.commandAddress)
        u32(param.completion)
        u16(UInt16(bitPattern: param.result))
        u32(param.namePointer)
        u16(UInt16(bitPattern: param.volume))
        u16(UInt16(bitPattern: param.reference))
        data.append(UInt8(bitPattern: param.version))
        data.append(UInt8(bitPattern: param.permission))
        u32(param.miscellaneous)
        u32(param.buffer)
        u32(UInt32(bitPattern: param.requestCount))
        u32(UInt32(bitPattern: param.actualCount))
        u16(param.positionMode)
        u32(UInt32(bitPattern: param.positionOffset))
        return data
    }

    /// The fields a synchronous call writes back, as (offset, bytes) pairs:
    /// ioResult, ioActCount and ioPosOffset, and ioMisc for a call that
    /// returns a value there (PBGetEOF). A host writes only these, so a call
    /// never rewrites the program's own fields.
    public static func results(_ param: IOParam,
                               includingMiscellaneous: Bool = false) -> [(offset: Int, bytes: [UInt8])] {
        let record = encode(param)
        func field(_ offset: Int, _ count: Int) -> (offset: Int, bytes: [UInt8]) {
            (offset, Array(record[offset ..< offset + count]))
        }
        var fields = [field(Offset.result, 2)]
        if includingMiscellaneous { fields.append(field(Offset.miscellaneous, 4)) }
        fields += [field(Offset.actualCount, 4), field(Offset.positionOffset, 4)]
        return fields
    }
}

/// A Carbon I/O completion UPP holds the callback's address. The host
/// supplies the dispatcher because the callback follows the guest ABI.
public struct IOCompletionUPP: Sendable {
    public let address: UInt

    public init(address: UInt) {
        self.address = address
    }

    public func invoke(parameterBlock: UInt, using dispatcher: (UInt, UInt) -> Void) {
        guard address != 0 else { return }
        dispatcher(address, parameterBlock)
    }
}
