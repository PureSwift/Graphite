// ATSUI's text drawn in a QuickDraw port: each character's image in its
// run's color, blended by its coverage on direct pixels and solid where it is
// half covered on indexed ones. ATSUI doesn't use the port's text mode.

import GraphiteCore
import Graphite2D

public extension ATSUTypesetter {

    /// A color and how opaque it is, 0 to 1.
    struct Ink: Hashable, Sendable {
        public var color: Graphite2D.RGBColor
        public var alpha: Double

        public init(color: Graphite2D.RGBColor, alpha: Double = 1) {
            self.color = color
            self.alpha = min(1, max(0, alpha))
        }
    }

    /// The characters as far as the end of the line the first is on: what one
    /// ATSUDrawText or ATSUMeasureTextImage is about.
    func onFirstLine(_ characters: Range<Int>) -> Range<Int> {
        let end = lines[lineIndex(of: characters.lowerBound)].range.upperBound
        return characters.lowerBound ..< max(characters.lowerBound, min(characters.upperBound, end))
    }
}

public extension Port {

    /// ATSUDrawText: characters of one line, whose start and baseline are at
    /// `origin`, each in its run's ink.
    func draw(_ typesetter: ATSUTypesetter, characters: Range<Int>, origin: (x: Double, y: Double), inks: [ATSUTypesetter.Ink]) {
        guard let pixels, pen.visibility >= 0, !typesetter.runs.isEmpty, !characters.isEmpty else { return }
        let drawable = drawableRegion
        let characters = typesetter.onFirstLine(characters)
        let line = typesetter.lines[typesetter.lineIndex(of: characters.lowerBound)]
        for index in line.glyphs {
            let glyph = typesetter.glyphs[index]
            guard characters.contains(glyph.offset), glyph.glyphID != ATSUTypesetter.deletedGlyph, glyph.run < inks.count,
                  let scalar = typesetter.scalar(at: glyph.offset), !scalar.properties.isWhitespace else { continue }
            let font = typesetter.runs[glyph.run].font
            guard let image = font.face.glyph(for: scalar, size: max(1, Int(font.size.rounded()))) else { continue }
            let left = Int((origin.x + line.positions[index - line.glyphs.lowerBound]).rounded(.down)) + image.left
            let top = Int(origin.y.rounded()) - line.rise(ofGlyph: index) - image.top
            for row in 0 ..< image.height {
                for column in 0 ..< image.width {
                    let coverage = image.coverage(column: column, row: row)
                    guard coverage > 0, let h = Int16(exactly: left + column), let v = Int16(exactly: top + row) else { continue }
                    let point = Point(v: v, h: h)
                    guard drawable.contains(point), let existing = pixels.color(at: point) else { continue }
                    cover(point, coverage, with: inks[glyph.run], over: existing, in: pixels)
                }
            }
        }
    }

    private func cover(_ point: Point, _ coverage: UInt8, with ink: ATSUTypesetter.Ink, over existing: Graphite2D.RGBColor, in pixels: PixelBuffer) {
        var weight = Double(coverage) / 255 * ink.alpha
        if pixels.format.isIndexed {
            guard weight >= 0.5 else { return }
            weight = 1
        }
        func mix(_ new: UInt16, _ old: UInt16) -> UInt16 { UInt16((Double(new) * weight + Double(old) * (1 - weight)).rounded()) }
        pixels.setColor(Graphite2D.RGBColor(red: mix(ink.color.red, existing.red), green: mix(ink.color.green, existing.green),
                                            blue: mix(ink.color.blue, existing.blue)), at: point)
    }
}
