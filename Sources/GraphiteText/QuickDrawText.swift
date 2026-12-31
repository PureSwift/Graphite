// QuickDraw's text: DrawString, DrawText and DrawChar at the pen in the
// port's font, face, size and mode, and TextWidth, StringWidth, CharWidth,
// MeasureText and GetFontInfo, as Mac OS 9.2.2 gave and drew them
// (ReferenceTests/Retro68/Text-macos-9.2.2-ppc.txt).
//
// The characters are drawn into a strip of their own at the face's size,
// styled there, stretched if the face has only another size, and then put on
// the port in the text mode. Styles a face hasn't are drawn from its plain
// glyphs: bold twice a pixel apart and a pixel wider; italic a pixel to the
// right for every two above the baseline; underline below the baseline,
// broken around descenders; outline and shadow around the glyphs; condense
// and extend a pixel narrower and wider.

import GraphiteCore
import Graphite2D

public extension Port {

    /// GetFontInfo for the port's font, size and face.
    func fontInfo(fonts: FontRegistry) -> FontMetrics {
        let style = TextStyle(rawValue: text.face)
        let face = fonts.face(family: text.font, style: style)
        let size = requestedSize
        let native = face.strikeSize ?? size
        var metrics = face.metrics(size: native)
        let synthesized = synthesizedStyle(for: face)
        if synthesized.contains(.bold) { metrics.widMax += 1 }
        if synthesized.contains(.condense) { metrics.widMax -= 1 }
        if synthesized.contains(.extend) { metrics.widMax += 1 }
        let around = Int16(surround(synthesized))
        if around > 0 {
            metrics.ascent += 1
            metrics.descent += around
            metrics.widMax += around
        }
        func scaled(_ value: Int16) -> Int16 { Int16(clamping: (Int(value) * size + native / 2) / native) }
        return FontMetrics(ascent: scaled(metrics.ascent), descent: scaled(metrics.descent),
                           widMax: scaled(metrics.widMax), leading: scaled(metrics.leading))
    }

    /// TextWidth, StringWidth and CharWidth: how far drawing the characters
    /// moves the pen, in whole pixels.
    func textWidth(_ characters: some Sequence<Unicode.Scalar>, fonts: FontRegistry) -> Int {
        let layout = layOut(characters, fonts: fonts)
        return Int(layout.scaled(layout.width).rounded(.down))
    }

    /// TextWidth of MacRoman text, as programs pass it.
    func textWidth(macRoman bytes: some Sequence<UInt8>, fonts: FontRegistry) -> Int {
        textWidth(MacRoman.decode(bytes).unicodeScalars, fonts: fonts)
    }

    /// MeasureText: where each character starts from the pen, and where the
    /// last ends.
    func measureText(_ characters: some Sequence<Unicode.Scalar>, fonts: FontRegistry) -> [Int] {
        let layout = layOut(characters, fonts: fonts)
        return (layout.glyphs.map(\.x) + [layout.width]).map { Int(layout.scaled($0).rounded(.down)) }
    }

    /// DrawText, DrawString and DrawChar: the characters at the pen, which
    /// moves past them. A hidden pen draws nothing.
    func drawText(_ characters: some Sequence<Unicode.Scalar>, fonts: FontRegistry) {
        let layout = layOut(characters, fonts: fonts)
        let origin = pen.location
        defer { pen.location.h &+= Int16(clamping: Int((layout.scaled(layout.width) + 0.5).rounded(.down))) }
        guard let pixels, pen.visibility >= 0, !layout.glyphs.isEmpty else { return }
        let (strip, cell) = render(layout)
        put(strip, cell: cell, outlined: surround(layout.style) > 0, at: origin, in: pixels)
    }

    /// DrawString of MacRoman bytes, a Pascal string's.
    func drawText(macRoman bytes: some Sequence<UInt8>, fonts: FontRegistry) {
        drawText(MacRoman.decode(bytes).unicodeScalars, fonts: fonts)
    }

    // MARK: Layout

    private struct Placed {
        var glyph: GlyphImage
        /// From the pen, in the strike's pixels.
        var x: Double
    }

    private struct Layout {
        var face: any FontFace
        /// The styles the face leaves to be drawn from its glyphs.
        var style: TextStyle
        var glyphs: [Placed]
        var width: Double
        /// The size asked for, and the size the glyphs are drawn at.
        var size: Int
        var native: Int

        /// By the sizes' ratio in 16.16 fixed point, cut short as the Mac
        /// had it.
        func scaled(_ value: Double) -> Double { value * Double((size << 16) / native) / 65536 }

        /// A position in the strike as a whole pixel.
        func column(_ x: Double) -> Int { Int((x + 0.5).rounded(.down)) }
    }

    /// TextSize 0 is 12 points.
    private var requestedSize: Int { text.size <= 0 ? 12 : Int(text.size) }

    private func synthesizedStyle(for face: any FontFace) -> TextStyle {
        let style = TextStyle(rawValue: text.face)
        return TextStyle(rawValue: style.rawValue & ~(face.hasStyle(style) ? style.rawValue : 0))
    }

    /// How far outline and shadow reach below and right of a glyph.
    private func surround(_ style: TextStyle) -> Int {
        (style.contains(.outline) ? 1 : 0) + (style.contains(.shadow) ? 2 : 0)
    }

    /// Where each character goes from the pen: its advance, the style's
    /// extra, SpaceExtra for spaces and CharExtra for the others, which is how
    /// Imaging With QuickDraw has them. A carriage return takes no room.
    private func layOut(_ characters: some Sequence<Unicode.Scalar>, fonts: FontRegistry) -> Layout {
        let face = fonts.face(family: text.font, style: TextStyle(rawValue: text.face))
        let style = synthesizedStyle(for: face)
        let size = requestedSize
        let native = face.strikeSize ?? size
        var extra = surround(style)
        if style.contains(.bold) { extra += 1 }
        if style.contains(.condense) { extra -= 1 }
        if style.contains(.extend) { extra += 1 }
        // CharExtra and SpaceExtra are in the port's pixels.
        let toNative = Double(native) / Double(size)
        let characterExtra = Double(text.characterExtra.rawValue) / 65536 * toNative
        let spaceExtra = Double(text.spaceExtra.rawValue) / 65536 * toNative
        var x = 0.0
        var glyphs: [Placed] = []
        for character in characters {
            if character == "\r" {
                glyphs.append(Placed(glyph: .blank(advance: 0), x: x))
                continue
            }
            guard let glyph = face.glyph(for: character, size: native) ?? SystemFont.shared.glyph(for: character, size: native) else { continue }
            glyphs.append(Placed(glyph: glyph, x: x))
            x += Double(glyph.advance + extra) + (character == " " ? spaceExtra : characterExtra)
        }
        return Layout(face: face, style: style, glyphs: glyphs, width: max(0, x), size: size, native: native)
    }

    // MARK: Rendering

    /// The characters styled and at the size asked for, around a pen at
    /// (0, 0), and the cell that is theirs.
    private func render(_ layout: Layout) -> (Strip, GraphiteCore.Rect) {
        let style = layout.style
        let metrics = layout.face.metrics(size: layout.native)
        let ascent = Int(metrics.ascent), descent = Int(metrics.descent)
        let around = surround(style)
        let end = layout.column(layout.width)

        // The right edge: past the advance as far as the last glyph reaches.
        let last = layout.glyphs[layout.glyphs.count - 1]
        var image = max(end, layout.column(last.x) + last.glyph.left + last.glyph.inkWidth)
        if style.contains(.underline), around > 0 {
            image = end - around
        } else if style.contains(.italic) {
            image += (ascent >> 1) - (style.contains(.bold) ? 1 : 0) - around
        } else if style.contains(.extend), !style.contains(.condense) {
            image -= 1
        }
        let right = image

        var left = min(layout.face.kerning, 0), width = right, top = -ascent, bottom = descent
        for placed in layout.glyphs {
            let x = layout.column(placed.x) + placed.glyph.left
            left = min(left, x)
            width = max(width, x + placed.glyph.width)
            top = min(top, -placed.glyph.top)
            bottom = max(bottom, placed.glyph.height - placed.glyph.top)
        }
        // Room for the slant, and for what is drawn around.
        var strip = Strip(left: left - ascent - 4, top: top - 2, right: width + ascent + 8, bottom: bottom + 5)
        for placed in layout.glyphs {
            let glyph = placed.glyph
            for row in 0 ..< glyph.height {
                for column in 0 ..< glyph.width {
                    strip.cover(layout.column(placed.x) + glyph.left + column, row - glyph.top, glyph.coverage(column: column, row: row))
                }
            }
        }

        if style.contains(.bold) {
            let plain = strip
            plain.forEach { x, y, coverage in strip.cover(x + 1, y, coverage) }
        }
        // The columns an underline leaves out: those beside a descender,
        // before the slant and after it.
        var descenders: Set<Int> = []
        func findDescenders() {
            strip.forEach { x, y, coverage in
                guard (1 ... 2).contains(y), coverage >= 128 else { return }
                descenders.formUnion(x - 1 ... x + 1)
            }
        }
        findDescenders()
        if style.contains(.italic) {
            let upright = strip
            strip.clear()
            upright.forEach { x, y, coverage in strip.cover(x + ((-y) >> 1), y, coverage) }
            findDescenders()
        }
        if style.contains(.underline) {
            let start = around > 0 ? -1 : 0
            for x in start ..< max(start, right + around) where !descenders.contains(x) { strip.cover(x, 1, 255) }
        }
        if around > 0 {
            let solid = strip
            strip.clear()
            solid.forEach { x, y, coverage in
                guard coverage >= 128 else { return }
                for dy in -1 ... around {
                    for dx in -1 ... around { strip.cover(x + dx, y + dy, 255) }
                }
            }
            solid.forEach { x, y, coverage in
                if coverage >= 128 { strip.hollow(x, y) }
            }
        }
        strip.clip(left: around > 0 ? -1 : strip.left, right: right)

        var cell = GraphiteCore.Rect(top: Int16(clamping: -ascent), left: 0, bottom: Int16(clamping: descent),
                                     right: Int16(clamping: max(right, end)))
        guard layout.size != layout.native else { return (strip, cell) }

        // Stretched as CopyBits stretches a bitmap, from the font's kerning,
        // by the sizes' ratio.
        let size = layout.size, native = layout.native
        func scaled(_ value: Int) -> Int { (value * size + (value < 0 ? -1 : 1) * (native / 2)) / native }
        let sourceTop = -ascent - (around > 0 ? 1 : 0), sourceBottom = descent + (around > 0 ? 3 : 0)
        let sourceLeft = min(layout.face.kerning, strip.inkLeft ?? 0)
        let sourceWidth = (max(1, right - sourceLeft) + 2 * native - 1) / native * native
        let from = GraphiteCore.Rect(top: Int16(clamping: sourceTop), left: Int16(clamping: sourceLeft),
                                     bottom: Int16(clamping: sourceBottom), right: Int16(clamping: sourceLeft + sourceWidth))
        let toLeft = sourceLeft * size / native
        let to = GraphiteCore.Rect(top: Int16(clamping: scaled(sourceTop)), left: Int16(clamping: toLeft),
                                   bottom: Int16(clamping: scaled(sourceBottom)),
                                   right: Int16(clamping: toLeft + sourceWidth * size / native))
        cell.top = Int16(clamping: scaled(-ascent))
        cell.bottom = Int16(clamping: scaled(descent))
        cell.right = Int16(clamping: Int((layout.scaled(Double(cell.right)) + 0.5).rounded(.down)))
        return (strip.stretched(from: from, to: to), cell)
    }

    // MARK: Pixels

    /// The strip on the port in the text mode. The modes that copy draw the
    /// whole cell; outline and shadow are drawn over what is there, and clear
    /// the glyphs they surround.
    private func put(_ strip: Strip, cell: GraphiteCore.Rect, outlined: Bool, at origin: Point, in pixels: PixelBuffer) {
        let drawable = drawableRegion
        let mode = drawingMode(text.mode).base
        let inverted = mode.rawValue >= TransferMode.notSrcCopy.rawValue && mode.rawValue <= TransferMode.notSrcBic.rawValue
        let outside: TransferMode = mode == .srcCopy ? .srcOr : mode
        let bounds = GraphiteCore.Rect(top: min(cell.top, Int16(clamping: strip.top)), left: min(cell.left, Int16(clamping: strip.left)),
                                       bottom: max(cell.bottom, Int16(clamping: strip.bottom)), right: max(cell.right, Int16(clamping: strip.right)))
        for y in bounds.top ..< bounds.bottom {
            for x in bounds.left ..< bounds.right {
                let point = Point(v: origin.v &+ y, h: origin.h &+ x)
                guard drawable.contains(point), let existing = pixels.color(at: point) else { continue }
                let coverage = strip.coverage(Int(x), Int(y))
                if outlined {
                    if coverage >= 128 {
                        plot(coverage, existing: existing, mode: mode == .srcXor ? .srcOr : outside, at: point, in: pixels)
                    } else if strip.isHollow(Int(x), Int(y)), mode == .srcOr || mode == .srcCopy || mode == .srcXor {
                        pixels.setColor(backColor, at: point)
                    }
                } else if cell.contains(Point(v: y, h: x)), mode == .srcCopy || inverted {
                    let isForeground = coverage >= 128
                    let drawn = mode.booleanOperation != nil || isForeground ? foreColor : backColor
                    pixels.setColor(text.mode.combine(isForeground: isForeground, drawn: drawn, existing: existing,
                                                      fore: foreColor, back: backColor, opColor: opColor), at: point)
                    if mode == .srcCopy, coverage > 0, coverage < 255, !pixels.format.isIndexed {
                        plot(coverage, existing: backColor, mode: .srcOr, at: point, in: pixels)
                    }
                } else if !inverted, coverage > 0 {
                    plot(coverage, existing: existing, mode: outside, at: point, in: pixels)
                }
            }
        }
    }

    /// A glyph pixel: on direct pixels in srcOr, blended by its coverage;
    /// otherwise solid where it is half covered.
    private func plot(_ coverage: UInt8, existing: RGBColor, mode: TransferMode, at point: Point, in pixels: PixelBuffer) {
        if !pixels.format.isIndexed, mode == .srcOr || mode == .grayishTextOr {
            let weight = UInt32(coverage)
            func mix(_ a: UInt16, _ b: UInt16) -> UInt16 { UInt16((UInt32(a) * weight + UInt32(b) * (255 - weight)) / 255) }
            pixels.setColor(RGBColor(red: mix(foreColor.red, existing.red), green: mix(foreColor.green, existing.green),
                                     blue: mix(foreColor.blue, existing.blue)), at: point)
            return
        }
        guard coverage >= 128 else { return }
        if mode == .hilite { return highlight(at: point) }
        let color = mode.combine(isForeground: true, drawn: foreColor, existing: existing, fore: foreColor, back: backColor, opColor: opColor)
        pixels.setColor(color, at: point)
    }
}

/// Coverage around a pen at (0, 0), and the glyph pixels that outline and
/// shadow leave hollow.
private struct Strip {
    let left: Int
    let top: Int
    let right: Int
    let bottom: Int
    private var values: [UInt8]
    private var hollows: [Bool]

    init(left: Int, top: Int, right: Int, bottom: Int) {
        self.left = left
        self.top = top
        self.right = max(left, right)
        self.bottom = max(top, bottom)
        values = [UInt8](repeating: 0, count: (self.right - left) * (self.bottom - top))
        hollows = [Bool](repeating: false, count: values.count)
    }

    private func index(_ x: Int, _ y: Int) -> Int? {
        guard x >= left, x < right, y >= top, y < bottom else { return nil }
        return (y - top) * (right - left) + (x - left)
    }

    func coverage(_ x: Int, _ y: Int) -> UInt8 { index(x, y).map { values[$0] } ?? 0 }

    func isHollow(_ x: Int, _ y: Int) -> Bool { index(x, y).map { hollows[$0] } ?? false }

    mutating func cover(_ x: Int, _ y: Int, _ coverage: UInt8) {
        guard let index = index(x, y) else { return }
        values[index] = max(values[index], coverage)
    }

    mutating func hollow(_ x: Int, _ y: Int) {
        guard let index = index(x, y) else { return }
        values[index] = 0
        hollows[index] = true
    }

    mutating func clear() {
        values = [UInt8](repeating: 0, count: values.count)
    }

    /// Keeps the columns from `left` up to `right`.
    mutating func clip(left: Int, right: Int) {
        for y in top ..< bottom {
            for x in self.left ..< self.right where x < left || x >= right {
                guard let index = index(x, y) else { continue }
                values[index] = 0
                hollows[index] = false
            }
        }
    }

    /// Every covered pixel.
    func forEach(_ body: (Int, Int, UInt8) -> Void) {
        for y in top ..< bottom {
            for x in left ..< right where coverage(x, y) > 0 { body(x, y, coverage(x, y)) }
        }
    }

    /// The leftmost column covered or hollow.
    var inkLeft: Int? {
        (left ..< right).first { x in (top ..< bottom).contains { coverage(x, $0) > 0 || isHollow(x, $0) } }
    }

    /// The pixels in `from` stretched over `to`, as CopyBits does a bitmap.
    func stretched(from: GraphiteCore.Rect, to: GraphiteCore.Rect) -> Strip {
        func bitmap(_ bounds: GraphiteCore.Rect, _ isSet: (Int, Int) -> Bool) -> PixelBuffer {
            let buffer = PixelBuffer(bounds: bounds, format: .indexed(depth: 1))
            for v in bounds.top ..< bounds.bottom {
                for h in bounds.left ..< bounds.right {
                    buffer.setValue(isSet(Int(h), Int(v)) ? 1 : 0, at: Point(v: v, h: h))
                }
            }
            return buffer
        }
        func copy(_ isSet: (Int, Int) -> Bool) -> PixelBuffer {
            let result = bitmap(to) { _, _ in false }
            Port(pixels: result).copyBits(from: bitmap(from, isSet), sourceRect: from, destinationRect: to)
            return result
        }
        let ink = copy { coverage($0, $1) >= 128 }
        let inside = copy { isHollow($0, $1) }
        var result = Strip(left: Int(to.left), top: Int(to.top), right: Int(to.right), bottom: Int(to.bottom))
        for v in to.top ..< to.bottom {
            for h in to.left ..< to.right {
                if ink.value(at: Point(v: v, h: h)) == 1 { result.cover(Int(h), Int(v), 255) }
                if inside.value(at: Point(v: v, h: h)) == 1 { result.hollow(Int(h), Int(v)) }
            }
        }
        return result
    }
}

private extension GlyphImage {

    /// How many columns of the image reach its rightmost ink.
    var inkWidth: Int {
        (0 ..< width).last { column in (0 ..< height).contains { coverage(column: column, row: $0) > 0 } }.map { $0 + 1 } ?? 0
    }
}
