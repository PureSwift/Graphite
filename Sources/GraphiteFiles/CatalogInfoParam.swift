// The File Manager's CInfoPBRec, as a program passes it to PBGetCatInfo: its
// 108 guest bytes, with HFileInfo's and DirInfo's fields over them. Offsets
// are those of Retro68's Multiversal interfaces. The two variants share the
// record from ioFlAttrib on, and several 32-bit fields (ioFlLgLen at 54,
// ioFlPyLen at 58, ioFlRLgLen at 64) are only two-byte aligned, so the record
// stays bytes and each field is read and written a byte at a time.

import GraphiteCore

public struct CatalogInfoParam: Hashable, Sendable {

    public static let byteCount = 108

    /// The record's big-endian guest bytes.
    public private(set) var bytes: [UInt8]

    /// An empty record.
    public init() {
        bytes = [UInt8](repeating: 0, count: Self.byteCount)
    }

    /// A record from guest bytes: paramErr if there are fewer than 108.
    /// Trailing bytes are ignored.
    public init(bytes: some Collection<UInt8>) throws(MacError) {
        let data = Array(bytes.prefix(Self.byteCount))
        guard data.count == Self.byteCount else { throw .parameter }
        self.bytes = data
    }

    // MARK: Fields

    private func u16(_ at: Int) -> UInt16 { UInt16(bytes[at]) << 8 | UInt16(bytes[at + 1]) }
    private func u32(_ at: Int) -> UInt32 { UInt32(u16(at)) << 16 | UInt32(u16(at + 2)) }
    private mutating func set16(_ at: Int, _ value: UInt16) {
        bytes[at] = UInt8(truncatingIfNeeded: value >> 8)
        bytes[at + 1] = UInt8(truncatingIfNeeded: value)
    }
    private mutating func set32(_ at: Int, _ value: UInt32) {
        set16(at, UInt16(truncatingIfNeeded: value >> 16))
        set16(at + 2, UInt16(truncatingIfNeeded: value))
    }

    /// ioCompletion, a guest address.
    public var completion: UInt32 { get { u32(12) } set { set32(12, newValue) } }
    /// ioResult.
    public var result: Int16 { get { Int16(bitPattern: u16(16)) } set { set16(16, UInt16(bitPattern: newValue)) } }
    /// ioNamePtr, a guest address.
    public var namePointer: UInt32 { get { u32(18) } set { set32(18, newValue) } }
    /// ioVRefNum.
    public var volume: Int16 { get { Int16(bitPattern: u16(22)) } set { set16(22, UInt16(bitPattern: newValue)) } }
    /// ioFRefNum.
    public var forkReference: Int16 { get { Int16(bitPattern: u16(24)) } set { set16(24, UInt16(bitPattern: newValue)) } }
    /// ioFDirIndex: an item's position in its folder (from 1), 0 to use
    /// ioNamePtr, or negative for the folder ioDirID itself.
    public var directoryIndex: Int16 { get { Int16(bitPattern: u16(28)) } set { set16(28, UInt16(bitPattern: newValue)) } }
    /// ioFlAttrib.
    public var attributes: UInt8 { get { bytes[30] } set { bytes[30] = newValue } }
    /// ioDirID / ioDrDirID: on input the folder; on output a folder's own ID
    /// or a file's ID.
    public var directoryID: UInt32 { get { u32(48) } set { set32(48, newValue) } }
    /// FInfo or DInfo (bytes 32-47) followed by FXInfo or DXInfo (84-99).
    public var finderInfo: FinderInfo {
        get { FinderInfo(bytes: bytes[32 ..< 48] + bytes[84 ..< 100]) }
        set {
            bytes.replaceSubrange(32 ..< 48, with: newValue.bytes[0 ..< 16])
            bytes.replaceSubrange(84 ..< 100, with: newValue.bytes[16 ..< 32])
        }
    }
    /// ioFlCrDat / ioDrCrDat.
    public var created: UInt32 { get { u32(72) } set { set32(72, newValue) } }
    /// ioFlMdDat / ioDrMdDat.
    public var modified: UInt32 { get { u32(76) } set { set32(76, newValue) } }
    /// ioFlBkDat / ioDrBkDat.
    public var backedUp: UInt32 { get { u32(80) } set { set32(80, newValue) } }
    /// ioFlParID / ioDrParID.
    public var parentID: UInt32 { get { u32(100) } set { set32(100, newValue) } }

    // HFileInfo's

    /// ioFlLgLen.
    public var dataLogicalLength: Int32 { get { Int32(bitPattern: u32(54)) } set { set32(54, UInt32(bitPattern: newValue)) } }
    /// ioFlPyLen.
    public var dataPhysicalLength: Int32 { get { Int32(bitPattern: u32(58)) } set { set32(58, UInt32(bitPattern: newValue)) } }
    /// ioFlRLgLen.
    public var resourceLogicalLength: Int32 { get { Int32(bitPattern: u32(64)) } set { set32(64, UInt32(bitPattern: newValue)) } }
    /// ioFlRPyLen.
    public var resourcePhysicalLength: Int32 { get { Int32(bitPattern: u32(68)) } set { set32(68, UInt32(bitPattern: newValue)) } }
    /// ioFlClpSiz.
    public var clumpSize: Int32 { get { Int32(bitPattern: u32(104)) } set { set32(104, UInt32(bitPattern: newValue)) } }

    // DirInfo's

    /// ioDrNmFls: the items in a folder.
    public var folderItemCount: UInt16 { get { u16(52) } set { set16(52, newValue) } }

    /// Zeros a range of the record, such as a variant's fields the other
    /// variant does not have.
    mutating func zero(_ range: Range<Int>) {
        bytes.replaceSubrange(range, with: repeatElement(0, count: range.count))
    }

    // MARK: Results

    /// ioFlAttrib's bits.
    public enum Attribute {
        /// The file is locked.
        public static let locked: UInt8 = 0x01
        /// The item is a folder.
        public static let directory: UInt8 = 0x10
    }

    /// The fields PBGetCatInfo writes back, as (offset, bytes) pairs: ioResult,
    /// then ioFRefNum through ioFlClpSiz except the program's ioFDirIndex. A
    /// failed call writes only ioResult.
    public var results: [(offset: Int, bytes: [UInt8])] {
        let result = (16, Array(bytes[16 ..< 18]))
        guard self.result == 0 else { return [result] }
        return [result, (24, Array(bytes[24 ..< 28])), (30, Array(bytes[30 ..< Self.byteCount]))]
    }
}
