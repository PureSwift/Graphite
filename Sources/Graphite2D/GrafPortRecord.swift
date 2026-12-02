// A GrafPort as the guest sees it: the 108 bytes a program reads fields from
// (portRect, pnLoc, txFont and the rest). Their layout and what the calls
// that change them leave in each field are what Mac OS 9.2.2 gave
// (ReferenceTests/Retro68/GrafPort-macos-9.2.2-ppc.txt). The two regions are
// handles in guest memory, so a record holds their addresses, not them.

import GraphiteCore

public struct GrafPortRecord: Hashable, Sendable {

    public static let byteCount = 108

    public var device: Int16 = 0
    /// portBits: where the pixels are, their row width, and their bounds.
    public var baseAddress: UInt32 = 0
    public var rowBytes: UInt16 = 0
    public var bounds = Rect.zero
    public var portRect = Rect.zero
    /// visRgn and clipRgn: handles.
    public var visibleRegion: UInt32 = 0
    public var clipRegion: UInt32 = 0
    public var backPattern = Pattern.white
    public var fillPattern = Pattern.black
    public var pen = PenState()
    public var text = TextSettings()
    /// fgColor and bkColor: the old QuickDraw color constants.
    public var foreColor: Int32 = 33
    public var backColor: Int32 = 30
    public var colorBit: Int16 = 0
    public var patternStretch: Int16 = 0
    public var pictureSave: UInt32 = 0
    public var regionSave: UInt32 = 0
    public var polygonSave: UInt32 = 0
    public var procedures: UInt32 = 0

    public init() {}

    /// What OpenPort and InitPort leave: the pixels of a screen, all of it
    /// showing, the pen at the top left with a 1 by 1 black pattern, and the
    /// system font. A new port's visRgn is its pixels' bounds and its clipRgn
    /// as wide as can be.
    public init(baseAddress: UInt32, rowBytes: UInt16, bounds: Rect) {
        self.baseAddress = baseAddress
        self.rowBytes = rowBytes
        self.bounds = bounds
        portRect = bounds
    }

    /// The record's bytes.
    public var bytes: [UInt8] {
        var writer = BigEndianWriter(capacity: Self.byteCount)
        func rect(_ value: Rect) {
            for part in [value.top, value.left, value.bottom, value.right] { writer.write(part) }
        }
        func point(_ value: Point) {
            writer.write(value.v)
            writer.write(value.h)
        }
        writer.write(device)
        writer.write(baseAddress)
        writer.write(rowBytes)
        rect(bounds)
        rect(portRect)
        writer.write(visibleRegion)
        writer.write(clipRegion)
        writer.write(bytes: backPattern.rows)
        writer.write(bytes: fillPattern.rows)
        point(pen.location)
        point(pen.size)
        writer.write(pen.mode.rawValue)
        writer.write(bytes: pen.pattern.rows)
        writer.write(pen.visibility)
        writer.write(text.font)
        writer.write(text.face)
        writer.write(UInt8(0))
        writer.write(text.mode.rawValue)
        writer.write(text.size)
        writer.write(text.spaceExtra.rawValue)
        writer.write(foreColor)
        writer.write(backColor)
        writer.write(colorBit)
        writer.write(patternStretch)
        writer.write(pictureSave)
        writer.write(regionSave)
        writer.write(polygonSave)
        writer.write(procedures)
        return writer.bytes
    }

    /// A record read from bytes; the first 108 of them.
    public init(bytes: [UInt8]) throws(MacError) {
        guard bytes.count >= Self.byteCount else { throw .parameter }
        var offset = 0
        func integer<T: FixedWidthInteger>(_ type: T.Type) -> T {
            var value: T = 0
            for _ in 0 ..< MemoryLayout<T>.size {
                value = value << 8 | T(truncatingIfNeeded: bytes[offset])
                offset += 1
            }
            return value
        }
        func rect() -> Rect {
            let top = integer(Int16.self), left = integer(Int16.self)
            let bottom = integer(Int16.self), right = integer(Int16.self)
            return Rect(top: top, left: left, bottom: bottom, right: right)
        }
        func point() -> Point {
            let v = integer(Int16.self), h = integer(Int16.self)
            return Point(v: v, h: h)
        }
        func pattern() -> Pattern {
            defer { offset += 8 }
            return Pattern(bytes[offset ..< offset + 8])
        }
        self.init()
        device = integer(Int16.self)
        baseAddress = integer(UInt32.self)
        rowBytes = integer(UInt16.self)
        self.bounds = rect()
        portRect = rect()
        visibleRegion = integer(UInt32.self)
        clipRegion = integer(UInt32.self)
        backPattern = pattern()
        fillPattern = pattern()
        pen.location = point()
        pen.size = point()
        pen.mode = TransferMode(rawValue: integer(Int16.self))
        pen.pattern = pattern()
        pen.visibility = integer(Int16.self)
        text.font = integer(Int16.self)
        text.face = integer(UInt8.self)
        offset += 1
        text.mode = TransferMode(rawValue: integer(Int16.self))
        text.size = integer(Int16.self)
        text.spaceExtra = Fixed(rawValue: integer(Int32.self))
        foreColor = integer(Int32.self)
        backColor = integer(Int32.self)
        colorBit = integer(Int16.self)
        patternStretch = integer(Int16.self)
        pictureSave = integer(UInt32.self)
        regionSave = integer(UInt32.self)
        polygonSave = integer(UInt32.self)
        procedures = integer(UInt32.self)
    }
}

public extension Port {

    /// PortSize: the port rectangle's width and height; its top left, its
    /// pixels and its regions stay as they are.
    func resize(width: Int16, height: Int16) {
        portRect.right = portRect.left &+ width
        portRect.bottom = portRect.top &+ height
    }

    /// MovePortTo: the port rectangle's top left is at (left, top) on the
    /// device. Its pixels' bounds move to say so, keeping their size; the
    /// port rectangle and the regions stay.
    func move(toGlobalLeft left: Int16, top: Int16) {
        let size = (width: pixelBounds.right &- pixelBounds.left, height: pixelBounds.bottom &- pixelBounds.top)
        let origin = Point(v: portRect.top &- top, h: portRect.left &- left)
        pixelBounds = Rect(top: origin.v, left: origin.h, bottom: origin.v &+ size.height, right: origin.h &+ size.width)
    }

    /// The port's fields in a record, over its other fields (addresses, which
    /// the port doesn't have, are kept).
    func store(in record: inout GrafPortRecord) {
        record.bounds = pixelBounds
        record.portRect = portRect
        record.backPattern = backPattern
        record.fillPattern = fillPattern
        record.pen = pen
        record.text = text
    }

    /// The record's fields in the port, as a program that wrote them into the
    /// record directly would have them: the rectangles, patterns, pen and
    /// text, and the colors that are the classic constants.
    func apply(_ record: GrafPortRecord) {
        pixelBounds = record.bounds
        portRect = record.portRect
        backPattern = record.backPattern
        fillPattern = record.fillPattern
        pen = record.pen
        text = record.text
        if let color = RGBColor(classic: record.foreColor) { foreColor = color }
        if let color = RGBColor(classic: record.backColor) { backColor = color }
    }
}
