import Testing
import GraphiteCore
@testable import GraphiteText

@Suite struct GlyphOutlinesTests {

    private typealias Position = SfntGlyphs.Outline.Position

    @Test func aCubicCurveHasTheQuadraticOnesShape() throws {
        let segment = SfntGlyphs.Outline.Segment(start: Position(x: 0, y: 0), control: Position(x: 3, y: 6), end: Position(x: 6, y: 0))
        let controls = try #require(segment.cubicControls)
        #expect(controls.0 == Position(x: 2, y: 4) && controls.1 == Position(x: 4, y: 4))
        #expect(SfntGlyphs.Outline.Segment(start: Position(x: 0, y: 0), control: nil, end: Position(x: 1, y: 0)).cubicControls == nil)
    }

    /// Every installed outline closes, and its segments follow each other.
    @Test func outlinesAreClosed() {
        for entry in InstalledFonts.shared.catalog.fonts.prefix(3) {
            guard let face = InstalledFonts.shared.face(InstalledFonts.shared.reference(entry)), let glyphs = SfntGlyphs(table: { face.table($0) }),
                  let outlines = glyphs.outlines(face.glyphID(for: "o"), size: 100) else { continue }
            for outline in outlines {
                #expect(outline.segments.first?.start == outline.start && outline.segments.last?.end == outline.start)
                for (segment, next) in zip(outline.segments, outline.segments.dropFirst()) { #expect(segment.end == next.start) }
            }
        }
    }
}
