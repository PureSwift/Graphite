// A window's record as the guest sees it: the GrafPort and then the window's
// fields, 156 bytes laid out as Mac OS 9.2.2 gave them (ReferenceTests/Retro68/
// WindowRecord-macos-9.2.2-ppc.txt). Regions, the title and the next window are
// handles and pointers in guest memory, so the record holds their addresses.

import GraphiteCore
import Graphite2D

public struct GuestWindowRecord: Hashable, Sendable {

    public static let byteCount = 156

    public var port = GrafPortRecord()
    /// windowKind: 8 (userKind) for a program's own window, 2 for a dialog.
    public var kind: Int16 = 8
    public var isVisible = false
    public var isHighlighted = false
    public var hasGoAway = false
    /// spareFlag: set for a window that zooms.
    public var zooms = false
    public var structureRegion: UInt32 = 0
    public var contentRegion: UInt32 = 0
    public var updateRegion: UInt32 = 0
    public var definitionProc: UInt32 = 0
    public var dataHandle: UInt32 = 0
    public var titleHandle: UInt32 = 0
    public var titleWidth: Int16 = 0
    public var controlList: UInt32 = 0
    public var nextWindow: UInt32 = 0
    public var picture: UInt32 = 0
    public var referenceConstant: UInt32 = 0

    public init() {}

    /// The record's bytes. A Boolean is a byte, 0xFF when true, as the Window
    /// Manager stores one.
    public var bytes: [UInt8] {
        var writer = BigEndianWriter(capacity: Self.byteCount)
        writer.write(bytes: port.bytes)
        writer.write(kind)
        for flag in [isVisible, isHighlighted, hasGoAway, zooms] { writer.write(UInt8(flag ? 0xFF : 0)) }
        for value in [structureRegion, contentRegion, updateRegion, definitionProc, dataHandle, titleHandle] {
            writer.write(value)
        }
        writer.write(titleWidth)
        for value in [controlList, nextWindow, picture, referenceConstant] { writer.write(value) }
        return writer.bytes
    }

    /// A record read from bytes; the first 156 of them.
    public init(bytes: [UInt8]) throws(MacError) {
        guard bytes.count >= Self.byteCount else { throw .parameter }
        self.init()
        port = try GrafPortRecord(bytes: bytes)
        var offset = GrafPortRecord.byteCount
        func word() -> UInt16 {
            defer { offset += 2 }
            return UInt16(bytes[offset]) << 8 | UInt16(bytes[offset + 1])
        }
        func long() -> UInt32 {
            let high = word()
            return UInt32(high) << 16 | UInt32(word())
        }
        func flag() -> Bool {
            defer { offset += 1 }
            return bytes[offset] != 0
        }
        kind = Int16(bitPattern: word())
        isVisible = flag()
        isHighlighted = flag()
        hasGoAway = flag()
        zooms = flag()
        structureRegion = long()
        contentRegion = long()
        updateRegion = long()
        definitionProc = long()
        dataHandle = long()
        titleHandle = long()
        titleWidth = Int16(bitPattern: word())
        controlList = long()
        nextWindow = long()
        picture = long()
        referenceConstant = long()
    }
}
