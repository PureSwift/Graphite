// A font's glyphs by number, read from its sfnt tables: each glyph's advance
// and left side bearing ('hmtx'), its box and its outline ('loca', 'glyf'),
// in font units. ATSUI asks for glyphs by number (ATSUGlyphGetIdealMetrics,
// ATSUGlyphGetScreenMetrics, ATSUGlyphGetCurvePaths), where QuickDraw asks
// for characters; any face that gives its tables answers.

import GraphiteCore

/// Big-endian fields of a table's bytes; nil past its end.
struct SfntBytes {
    let bytes: [UInt8]

    func u8(_ at: Int) -> UInt8? { at >= 0 && at < bytes.count ? bytes[at] : nil }
    func u16(_ at: Int) -> UInt16? {
        at >= 0 && at + 2 <= bytes.count ? UInt16(bytes[at]) << 8 | UInt16(bytes[at + 1]) : nil
    }
    func i16(_ at: Int) -> Int16? { u16(at).map { Int16(bitPattern: $0) } }
    func u32(_ at: Int) -> UInt32? {
        guard let high = u16(at), let low = u16(at + 2) else { return nil }
        return UInt32(high) << 16 | UInt32(low)
    }
    func i32(_ at: Int) -> Int32? { u32(at).map { Int32(bitPattern: $0) } }
}

public struct SfntGlyphs: Sendable {

    /// A glyph's box in font units, y up.
    public struct Box: Hashable, Sendable {
        public var xMin: Int
        public var yMin: Int
        public var xMax: Int
        public var yMax: Int
    }

    /// A point of a contour in font units, y up; off the curve for a
    /// quadratic curve's control point.
    public struct Point: Hashable, Sendable {
        public var x: Double
        public var y: Double
        public var onCurve: Bool
    }

    public let unitsPerEm: Int
    public let glyphCount: Int
    private let hmtx: SfntBytes
    private let metricCount: Int
    /// Where each glyph's outline is in 'glyf'; none for a font of cubic
    /// outlines ('CFF ').
    private let locations: [Int]?
    private let glyf: SfntBytes?

    /// The glyphs of a face's tables; nil for a face without 'head',
    /// 'hhea' and 'hmtx', as a bitmap font has none. Without `outlines`
    /// only the advances and bearings are read, not 'glyf'.
    public init?(outlines: Bool = true, table: (FourCharCode) -> [UInt8]?) {
        guard let head = table("head").map(SfntBytes.init), let hhea = table("hhea").map(SfntBytes.init),
              let hmtx = table("hmtx"), let unitsPerEm = head.u16(18), unitsPerEm > 0,
              let metricCount = hhea.u16(34), metricCount > 0 else { return nil }
        self.unitsPerEm = Int(unitsPerEm)
        self.hmtx = SfntBytes(bytes: hmtx)
        self.metricCount = Int(metricCount)
        let maxp = table("maxp").map(SfntBytes.init)
        let count = maxp?.u16(4).map(Int.init) ?? Int(metricCount)
        glyphCount = count
        if outlines, let loca = table("loca").map(SfntBytes.init), let glyf = table("glyf"), let format = head.i16(50) {
            let long = format == 1
            locations = (0 ... count).compactMap { index in
                long ? loca.u32(index * 4).map(Int.init) : loca.u16(index * 2).map { Int($0) * 2 }
            }
            self.glyf = SfntBytes(bytes: glyf)
        } else {
            locations = nil
            glyf = nil
        }
    }

    /// Whether the outlines are quadratic curves (TrueType's), as
    /// ATSUGetNativeCurveType tells: kATSQuadCurveType; else cubic.
    public var hasQuadraticOutlines: Bool { glyf != nil }

    /// How far the pen moves after a glyph; nil for a glyph the font hasn't.
    public func advance(_ glyph: UInt16) -> Int? {
        guard Int(glyph) < glyphCount else { return nil }
        return hmtx.u16(min(Int(glyph), metricCount - 1) * 4).map(Int.init)
    }

    public func leftSideBearing(_ glyph: UInt16) -> Int? {
        guard Int(glyph) < glyphCount else { return nil }
        if Int(glyph) < metricCount { return hmtx.i16(Int(glyph) * 4 + 2).map(Int.init) }
        return hmtx.i16(metricCount * 4 + (Int(glyph) - metricCount) * 2).map(Int.init)
    }

    private func outline(_ glyph: UInt16) -> SfntBytes? {
        guard let locations, let glyf, Int(glyph) + 1 < locations.count else { return nil }
        let start = locations[Int(glyph)], end = locations[Int(glyph) + 1]
        guard start < end, end <= glyf.bytes.count else { return nil }
        return SfntBytes(bytes: Array(glyf.bytes[start ..< end]))
    }

    /// A glyph's box; nil for one that draws nothing, or a font without
    /// 'glyf'.
    public func box(_ glyph: UInt16) -> Box? {
        guard let outline = outline(glyph), let xMin = outline.i16(2), let yMin = outline.i16(4),
              let xMax = outline.i16(6), let yMax = outline.i16(8) else { return nil }
        return Box(xMin: Int(xMin), yMin: Int(yMin), xMax: Int(xMax), yMax: Int(yMax))
    }

    /// A glyph's contours as the font draws them, a composite glyph's parts
    /// placed and scaled as it says; nil for a font without 'glyf', none for
    /// a glyph that draws nothing.
    public func contours(_ glyph: UInt16) -> [[Point]]? {
        guard glyf != nil else { return nil }
        return contours(glyph, depth: 0)
    }

    private func contours(_ glyph: UInt16, depth: Int) -> [[Point]] {
        guard depth < 8, let outline = outline(glyph), let count = outline.i16(0) else { return [] }
        return count >= 0 ? simple(outline, contours: Int(count)) : composite(outline, depth: depth)
    }

    private func simple(_ outline: SfntBytes, contours count: Int) -> [[Point]] {
        var ends: [Int] = []
        for index in 0 ..< count {
            guard let end = outline.u16(10 + index * 2) else { return [] }
            ends.append(Int(end))
        }
        guard let last = ends.last, let instructions = outline.u16(10 + count * 2) else { return [] }
        let points = last + 1
        var at = 12 + count * 2 + Int(instructions)
        var flags: [UInt8] = []
        while flags.count < points {
            guard let flag = outline.u8(at) else { return [] }
            at += 1
            flags.append(flag)
            if flag & 8 != 0 {
                guard let repeats = outline.u8(at) else { return [] }
                at += 1
                flags += Array(repeating: flag, count: Int(repeats))
            }
        }
        flags = Array(flags.prefix(points))
        func coordinates(short: UInt8, same: UInt8) -> [Int]? {
            var value = 0, values: [Int] = []
            for flag in flags {
                if flag & short != 0 {
                    guard let delta = outline.u8(at) else { return nil }
                    at += 1
                    value += flag & same != 0 ? Int(delta) : -Int(delta)
                } else if flag & same == 0 {
                    guard let delta = outline.i16(at) else { return nil }
                    at += 2
                    value += Int(delta)
                }
                values.append(value)
            }
            return values
        }
        guard let xs = coordinates(short: 2, same: 16), let ys = coordinates(short: 4, same: 32) else { return [] }
        var result: [[Point]] = []
        var start = 0
        for end in ends where end >= start && end < points {
            result.append((start ... end).map { Point(x: Double(xs[$0]), y: Double(ys[$0]), onCurve: flags[$0] & 1 != 0) })
            start = end + 1
        }
        return result
    }

    private func composite(_ outline: SfntBytes, depth: Int) -> [[Point]] {
        var result: [[Point]] = []
        var at = 10
        while let flags = outline.u16(at), let component = outline.u16(at + 2) {
            at += 4
            let dx: Double, dy: Double
            if flags & 1 != 0 {
                guard let x = outline.i16(at), let y = outline.i16(at + 2) else { break }
                (dx, dy) = (Double(x), Double(y))
                at += 4
            } else {
                guard let x = outline.u8(at), let y = outline.u8(at + 1) else { break }
                (dx, dy) = (Double(Int8(bitPattern: x)), Double(Int8(bitPattern: y)))
                at += 2
            }
            func f2dot14() -> Double? {
                defer { at += 2 }
                return outline.i16(at).map { Double($0) / 16384 }
            }
            var matrix = (a: 1.0, b: 0.0, c: 0.0, d: 1.0)
            if flags & 8 != 0 {
                guard let scale = f2dot14() else { break }
                matrix = (scale, 0, 0, scale)
            } else if flags & 0x40 != 0 {
                guard let x = f2dot14(), let y = f2dot14() else { break }
                matrix = (x, 0, 0, y)
            } else if flags & 0x80 != 0 {
                guard let a = f2dot14(), let b = f2dot14(), let c = f2dot14(), let d = f2dot14() else { break }
                matrix = (a, b, c, d)
            }
            // Offsets that match points instead (ARGS_ARE_XY_VALUES clear) are
            // placed as offsets of 0.
            let (offsetX, offsetY) = flags & 2 != 0 ? (dx, dy) : (0, 0)
            for contour in contours(component, depth: depth + 1) {
                result.append(contour.map { point in
                    Point(x: point.x * matrix.a + point.y * matrix.c + offsetX,
                          y: point.x * matrix.b + point.y * matrix.d + offsetY, onCurve: point.onCurve)
                })
            }
            if flags & 0x20 == 0 { break }
        }
        return result
    }

    // MARK: ATSUI's answers

    /// ATSGlyphIdealMetrics at a size in points: the advance, the left side
    /// bearing and the right one.
    public func idealMetrics(_ glyph: UInt16, size: Double) -> (advance: Double, sideBearing: Double, otherSideBearing: Double)? {
        guard let advance = advance(glyph), let bearing = leftSideBearing(glyph) else { return nil }
        let scale = size / Double(unitsPerEm)
        let right = box(glyph).map { advance - $0.xMax } ?? advance - bearing
        return (Double(advance) * scale, Double(bearing) * scale, Double(right) * scale)
    }

    /// ATSGlyphScreenMetrics at a size: the advance, whole pixels if asked,
    /// and the pixels the glyph's ink covers: its size and its top left
    /// from the pen, y up.
    public func screenMetrics(_ glyph: UInt16, size: Double, wholePixels: Bool)
        -> (advance: Double, width: Int, height: Int, left: Double, top: Double, sideBearing: Double, otherSideBearing: Double)? {
        guard let ideal = idealMetrics(glyph, size: size) else { return nil }
        let scale = size / Double(unitsPerEm)
        let advance = wholePixels ? ideal.advance.rounded() : ideal.advance
        guard let box = box(glyph) else {
            return (advance, 0, 0, 0, 0, ideal.sideBearing, ideal.otherSideBearing)
        }
        let left = (Double(box.xMin) * scale).rounded(.down), right = (Double(box.xMax) * scale).rounded(.up)
        let bottom = (Double(box.yMin) * scale).rounded(.down), top = (Double(box.yMax) * scale).rounded(.up)
        return (advance, Int(right - left), Int(top - bottom), left, top, ideal.sideBearing, ideal.otherSideBearing)
    }

    /// ATSUGlyphGetCurvePaths' ATSUCurvePaths for a glyph at a size: the
    /// contour count, then each contour's point count, a bit for each point
    /// (set for a control point, the first point's bit the first word's
    /// highest) and the points as Float32 pairs in points, y down; nil for a
    /// font without 'glyf'.
    public func curvePaths(_ glyph: UInt16, size: Double, bigEndian: Bool) -> [UInt8]? {
        guard let contours = contours(glyph) else { return nil }
        let scale = size / Double(unitsPerEm)
        var bytes: [UInt8] = []
        func put(_ value: UInt32) {
            let ordered = bigEndian ? value.bigEndian : value.littleEndian
            withUnsafeBytes(of: ordered) { bytes += $0 }
        }
        put(UInt32(contours.count))
        for contour in contours {
            put(UInt32(contour.count))
            var words = [UInt32](repeating: 0, count: (contour.count + 31) / 32)
            for (index, point) in contour.enumerated() where !point.onCurve {
                words[index / 32] |= 0x8000_0000 >> UInt32(index % 32)
            }
            words.forEach(put)
            for point in contour {
                put(Float(point.x * scale).bitPattern)
                put(Float(-point.y * scale).bitPattern)
            }
        }
        return bytes
    }
}
