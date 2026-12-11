// The Font Manager as QuickDraw asks things of it: whether a family has a
// size (RealFont) or is drawn from outlines (IsOutline), what is left for
// QuickDraw to make of a style (FMSwapFont), a font's measures and widths
// (FontMetrics), its glyphs' boxes (OutlineMetrics, QDTextBounds), and the
// switches programs set. The answers are Mac OS X 10.5.8's and Mac OS
// 9.2.2's (ReferenceTests/Carbon/FontManager-macos-10.5.8-ppc.txt,
// ReferenceTests/Retro68/FontManager-macos-9.2.2-ppc.txt).

import Synchronization
import GraphiteCore
import Graphite2D

public final class FontManager: Sendable {

    /// The families and their faces.
    public let fonts: FontRegistry

    private struct Switches {
        var outlinePreferred = false
        var preserveGlyph = false
        var fractionalWidths = false
        var scalingDisabled = false
        var antiAliased = true
        var antiAliasMinimumSize: Int16 = 12
    }

    private let switches = Mutex(Switches())

    public init(fonts: FontRegistry) {
        self.fonts = fonts
    }

    // MARK: Errors

    /// kFMIterationCompleted: an iterator has given its last.
    public static var iterationCompleted: Int32 { -980 }
    /// kFMInvalidFontFamilyErr.
    public static var invalidFontFamily: Int32 { -981 }
    /// kFMInvalidFontErr. Mac OS X 10.5 answers paramErr (-50) for an FMFont
    /// that is none, and this for nothing the captures show.
    public static var invalidFont: Int32 { -982 }
    /// kFMIterationScopeModifiedErr.
    public static var iterationScopeModified: Int32 { -983 }
    /// kFMFontTableAccessErr: the font hasn't the table.
    public static var fontTableAccess: Int32 { -984 }
    /// kFMFontContainerAccessErr: the font has no file.
    public static var fontContainerAccess: Int32 { -985 }

    // MARK: Switches

    /// SetOutlinePreferred and GetOutlinePreferred: off until set.
    public var outlinePreferred: Bool {
        get { switches.withLock { $0.outlinePreferred } }
        set { switches.withLock { $0.outlinePreferred = newValue } }
    }

    /// SetPreserveGlyph and GetPreserveGlyph: off until set.
    public var preserveGlyph: Bool {
        get { switches.withLock { $0.preserveGlyph } }
        set { switches.withLock { $0.preserveGlyph = newValue } }
    }

    /// SetFractEnable. Kept; text is measured in whole pixels.
    public var fractionalWidths: Bool {
        get { switches.withLock { $0.fractionalWidths } }
        set { switches.withLock { $0.fractionalWidths = newValue } }
    }

    /// SetFScaleDisable. Kept; a font is drawn at the size asked for.
    public var scalingDisabled: Bool {
        get { switches.withLock { $0.scalingDisabled } }
        set { switches.withLock { $0.scalingDisabled = newValue } }
    }

    /// IsAntiAliasedTextEnabled: on, from 12 points up, until set.
    public var antiAliasing: (enabled: Bool, minimumSize: Int16) {
        switches.withLock { ($0.antiAliased, $0.antiAliasMinimumSize) }
    }

    /// SetAntiAliasedTextEnabled.
    public func setAntiAliasing(enabled: Bool, minimumSize: Int16) {
        switches.withLock {
            $0.antiAliased = enabled
            $0.antiAliasMinimumSize = minimumSize
        }
    }

    // MARK: Fonts

    /// RealFont: whether a family has a size. An outline font has every
    /// size, a bitmap font its strike's; a number no family has, none.
    public func realFont(family: Int16, size: Int16) -> Bool {
        guard fonts.name(of: family) != nil else { return false }
        guard let strike = fonts.face(family: family).strikeSize else { return true }
        return strike == Int(size)
    }

    /// IsOutline: whether a family's text is drawn from outlines. A number
    /// no family has is drawn in whatever stands in for it.
    public func isOutline(family: Int16) -> Bool {
        fonts.face(family: family).strikeSize == nil
    }

    /// GetFontInfo and FetchFontInfo for a family, size and style.
    public func fontInfo(family: Int16, size: Int16, style: TextStyle = []) -> FontMetrics {
        measuring(family: family, size: size, style: style).fontInfo(fonts: fonts)
    }

    /// The styles of a request that the family's face hasn't, which are
    /// QuickDraw's to make from its glyphs.
    public func synthesizedStyle(family: Int16, style: TextStyle) -> TextStyle {
        fonts.face(family: family, style: style).hasStyle(style) ? [] : style
    }

    /// A port with no pixels, to measure a family's text with.
    private func measuring(family: Int16, size: Int16, style: TextStyle) -> Port {
        let port = Port(portRect: .zero)
        port.text = TextSettings(font: family, face: style.rawValue, size: size)
        return port
    }

    // MARK: FMSwapFont

    /// FMOutput: what QuickDraw needs to draw a family at a size in a style.
    public struct Output: Hashable, Sendable {
        /// The pixels bold smears a glyph by.
        public var boldPixels: UInt8
        /// Always 0: neither system slants by a count given here.
        public var italicPixels: UInt8
        public var underlineOffset: UInt8
        public var underlineShadow: UInt8
        public var underlineThickness: UInt8
        /// 1 for outline and 2 for shadow, 3 for both.
        public var shadowPixels: UInt8
        /// What the styles add to each character's width.
        public var extra: Int8
        public var ascent: UInt8
        public var descent: UInt8
        public var widMax: UInt8
        public var leading: Int8
        /// The styles left for QuickDraw to make.
        public var curStyle: TextStyle
        /// The scale left for QuickDraw to apply, in 256ths: none.
        public var numer: Point
        public var denom: Point

        /// The record as a classic program reads it: 26 bytes, big-endian,
        /// with the font's handle where the caller has one.
        public func classicBytes(fontHandle: UInt32 = 0) -> [UInt8] {
            var bytes: [UInt8] = [0, 0]                                 // errNum
            bytes += [UInt8(fontHandle >> 24), UInt8(fontHandle >> 16 & 0xFF), UInt8(fontHandle >> 8 & 0xFF), UInt8(fontHandle & 0xFF)]
            bytes += [boldPixels, italicPixels, underlineOffset, underlineShadow, underlineThickness, shadowPixels]
            bytes += [UInt8(bitPattern: extra), ascent, descent, widMax, UInt8(bitPattern: leading), curStyle.rawValue]
            for value in [numer.v, numer.h, denom.v, denom.h] {
                bytes += [UInt8(truncatingIfNeeded: value >> 8), UInt8(truncatingIfNeeded: value)]
            }
            return bytes
        }
    }

    /// FMSwapFont. Bold or italic that the family has a face for costs
    /// nothing and is left out of `curStyle`; bold it hasn't is 1 pixel and
    /// 1 extra. Underline is 1, 1, 1. Outline and shadow are 1 and 2 shadow
    /// pixels, with 2 extra for either and 3 for both. Condense is -2 extra
    /// and extend 2.
    public func swapFont(family: Int16, size: Int16, style: TextStyle) -> Output {
        let made = synthesizedStyle(family: family, style: style)
        let metrics = fontInfo(family: family, size: size, style: style)
        var extra = made.contains(.outline) && made.contains(.shadow) ? 3 : made.contains(.outline) || made.contains(.shadow) ? 2 : 0
        if made.contains(.bold) { extra += 1 }
        if made.contains(.condense) { extra -= 2 }
        if made.contains(.extend) { extra += 2 }
        let underline: UInt8 = made.contains(.underline) ? 1 : 0
        let whole = Point(v: 0x0100, h: 0x0100)
        return Output(boldPixels: made.contains(.bold) ? 1 : 0, italicPixels: 0,
                      underlineOffset: underline, underlineShadow: underline, underlineThickness: underline,
                      shadowPixels: (made.contains(.shadow) ? 2 : 0) + (made.contains(.outline) ? 1 : 0),
                      extra: Int8(clamping: extra), ascent: UInt8(clamping: metrics.ascent), descent: UInt8(clamping: metrics.descent),
                      widMax: UInt8(clamping: metrics.widMax), leading: Int8(clamping: metrics.leading),
                      curStyle: made, numer: whole, denom: whole)
    }

    // MARK: FontMetrics

    /// The Font Manager's width table: each MacRoman character's width, and
    /// what was asked for.
    public struct WidthTable: Hashable, Sendable {
        /// 256 widths.
        public var widths: [Fixed]
        public var family: Int16
        public var size: Int16
        public var style: TextStyle
        public var numer: Point
        public var denom: Point

        /// The size of the table's handle on Mac OS X.
        public static var handleSize: Int { 2048 }

        /// The table as a classic program reads it: big-endian, 1072 bytes
        /// of fields in a handle of `handleSize`.
        public func classicBytes() -> [UInt8] {
            var bytes: [UInt8] = []
            func put<Value: FixedWidthInteger>(_ value: Value) { withUnsafeBytes(of: value.bigEndian) { bytes.append(contentsOf: $0) } }
            for width in widths { put(width.rawValue) }
            put(UInt32(0))                                              // tabFont
            put(Int32(0)); put(Int32(0))                                // sExtra, style
            put(family); put(size); put(Int16(style.rawValue)); put(Int16(0))
            put(numer.v); put(numer.h); put(denom.v); put(denom.h)
            put(family)                                                 // aFID
            put(UInt32(0))                                              // fHand
            put(UInt8(0)); put(style.rawValue)                          // usedFam, aFace
            for _ in 0 ..< 4 { put(Int16(0x0100)) }                     // vOutput, hOutput, vFactor, hFactor
            put(size <= 0 ? Int16(12) : size)                           // aSize
            put(Int16(Self.handleSize))                                 // tabSize
            return bytes + [UInt8](repeating: 0, count: Self.handleSize - bytes.count)
        }
    }

    /// FontMetrics' width table for a family, size and style.
    public func widthTable(family: Int16, size: Int16, style: TextStyle = [], numer: Point = Point(v: 1, h: 1),
                           denom: Point = Point(v: 1, h: 1)) -> WidthTable {
        let port = measuring(family: family, size: size, style: style)
        let widths = (0 ..< 256).map { Fixed(port.textWidth(macRoman: [UInt8($0)], fonts: fonts)) }
        return WidthTable(widths: widths, family: family, size: size, style: style, numer: numer, denom: denom)
    }

    // MARK: Glyphs

    /// OutlineMetrics' answers for some text.
    public struct OutlineMetrics: Hashable, Sendable {
        /// The highest `bottom` and lowest `top` of the boxes.
        public var yMax: Int16
        public var yMin: Int16
        public var advances: [Fixed]
        /// In whole pixels.
        public var leftSideBearings: [Fixed]
        /// Each glyph's box, measured up from the baseline and from the
        /// glyph's left edge: `top` is its lowest row, `bottom` its highest,
        /// `left` 0 and `right` its width.
        public var bounds: [Rect]
    }

    /// The size text is drawn at once scaled by numer over denom.
    private func scaled(_ size: Int16, _ numer: Point, _ denom: Point) -> Int {
        let asked = size <= 0 ? 12 : Int(size)
        guard denom.v != 0, numer.v > 0 else { return asked }
        return max(1, asked * Int(numer.v) / Int(denom.v))
    }

    /// OutlineMetrics; nil for a family that isn't drawn from outlines.
    public func outlineMetrics(_ characters: some Sequence<Unicode.Scalar>, family: Int16, size: Int16,
                               numer: Point = Point(v: 1, h: 1), denom: Point = Point(v: 1, h: 1)) -> OutlineMetrics? {
        let face = fonts.face(family: family)
        guard face.strikeSize == nil else { return nil }
        let size = scaled(size, numer, denom)
        var result = OutlineMetrics(yMax: 0, yMin: 0, advances: [], leftSideBearings: [], bounds: [])
        var highest = 0, lowest = 0
        for (index, character) in characters.enumerated() {
            let glyph = face.glyphMetrics(for: character, size: size) ?? GlyphMetrics(advance: 0, leftSideBearing: 0, top: 0, width: 0, height: 0)
            let top = Int(glyph.top.rounded(.up)), bottom = Int((glyph.top - glyph.height).rounded(.down))
            highest = index == 0 ? top : max(highest, top)
            lowest = index == 0 ? bottom : min(lowest, bottom)
            result.advances.append(Fixed(glyph.advance))
            result.leftSideBearings.append(Fixed(Int(glyph.leftSideBearing.rounded())))
            result.bounds.append(Rect(top: Int16(clamping: bottom), left: 0, bottom: Int16(clamping: top),
                                      right: Int16(clamping: Int(glyph.width.rounded(.up)))))
        }
        result.yMax = Int16(clamping: highest)
        result.yMin = Int16(clamping: lowest)
        return result
    }

    /// QDTextBounds: the box some text would ink from a pen at (0, 0), in
    /// QuickDraw's coordinates; empty for text with no ink.
    public func textBounds(_ characters: some Sequence<Unicode.Scalar>, family: Int16, size: Int16) -> Rect {
        let face = fonts.face(family: family)
        let size = size <= 0 ? 12 : Int(size)
        var pen = 0.0, box: (top: Double, left: Double, bottom: Double, right: Double)?
        for character in characters {
            guard let glyph = face.glyphMetrics(for: character, size: face.strikeSize ?? size) else { continue }
            if glyph.hasInk {
                let top = -glyph.top, left = pen + glyph.leftSideBearing.rounded()
                let bottom = top + glyph.height, right = left + glyph.width
                box = box.map { (min($0.top, top), min($0.left, left), max($0.bottom, bottom), max($0.right, right)) } ?? (top, left, bottom, right)
            }
            pen += glyph.advance
        }
        guard let box else { return .zero }
        return Rect(top: Int16(clamping: Int(box.top.rounded(.down))), left: Int16(clamping: Int(box.left.rounded(.down))),
                    bottom: Int16(clamping: Int(box.bottom.rounded(.up))), right: Int16(clamping: Int(box.right.rounded(.up))))
    }

    // MARK: Tables

    /// FMGetFontFormat: 'typ1' for a font with PostScript outlines, whose
    /// first four bytes are 'OTTO'; 'true' for any other.
    public static func format(scalerType: FourCharCode) -> FourCharCode {
        scalerType == "OTTO" ? "typ1" : "true"
    }

    /// FMGetFontTable's rule: the bytes asked of a table must all be in it,
    /// and paramErr is the answer otherwise. The caller is told the whole
    /// size either way.
    public static func tableRange(size: Int, offset: Int, length: Int) throws(MacError) -> Range<Int> {
        guard offset >= 0, length >= 0, offset <= size, length <= size - offset else { throw .parameter }
        return offset ..< offset + length
    }
}
