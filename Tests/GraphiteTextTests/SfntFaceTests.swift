import Testing
import GraphiteCore
import GraphiteText

@Suite struct SfntFaceTests {

    /// Big-endian 16-bit fields, one after another.
    private static func words(_ values: [Int]) -> [UInt8] {
        values.flatMap { [UInt8(truncatingIfNeeded: $0 >> 8), UInt8(truncatingIfNeeded: $0)] }
    }

    /// A glyph of one contour, each point's coordinates whole words.
    private static func glyph(_ points: [(x: Int, y: Int, onCurve: Bool)]) -> [UInt8] {
        let xs = points.map(\.x), ys = points.map(\.y)
        var bytes = words([1, xs.min()!, ys.min()!, xs.max()!, ys.max()!, points.count - 1, 0])
        bytes += points.map { $0.onCurve ? 1 : 0 }
        for values in [xs, ys] {
            var last = 0
            for value in values {
                bytes += words([value - last])
                last = value
            }
        }
        return bytes + (bytes.count % 2 == 0 ? [] : [0])
    }

    /// 'cmap' format 4 for 'A' to 'C', glyphs 1 to 3.
    private static let segments = words([0, 1, 3, 1, 0, 12, 4, 32, 0, 4, 4, 1, 0, 67, 0xFFFF, 0, 65, 0xFFFF, 1 - 65, 1, 0, 0])

    /// A font of 1000 units to the em, 800 above the baseline and 200 below:
    /// 'A' a square of 500, 'B' a circle of 1000 across, its control points at
    /// the corners, and 'C' nothing.
    private static func font(characters: [UInt8] = segments, macStyle: Int = 0) -> [UInt8] {
        let square = glyph([(100, 0, true), (100, 500, true), (600, 500, true), (600, 0, true)])
        let circle = glyph([(0, 0, false), (0, 1000, false), (1000, 1000, false), (1000, 0, false)])
        let family = Array("Test Sans".utf8), style = Array("Bold".utf8)
        let names = words([0, 2, 30, 1, 0, 0, 1, family.count, 0, 1, 0, 0, 2, style.count, family.count]) + family + style
        var head = [UInt8](repeating: 0, count: 54)
        head.replaceSubrange(18 ..< 20, with: words([1000]))
        head.replaceSubrange(44 ..< 46, with: words([macStyle]))
        var hhea = [UInt8](repeating: 0, count: 36)
        hhea.replaceSubrange(4 ..< 12, with: words([800, -200, 100, 1100]))
        hhea.replaceSubrange(34 ..< 36, with: words([4]))
        let locations = [0, 0, square.count, square.count + circle.count, square.count + circle.count].map { $0 / 2 }
        let tables: [(FourCharCode, [UInt8])] = [
            ("cmap", characters), ("glyf", square + circle), ("head", head), ("hhea", hhea),
            ("hmtx", words([500, 0, 700, 100, 1100, 0, 300, 0])), ("loca", words(locations)),
            ("maxp", words([1, 0, 4])), ("name", names),
        ]
        var writer = BigEndianWriter()
        writer.write(UInt32(0x0001_0000))
        writer.write(UInt16(tables.count))
        writer.writeZeros(6)
        var offset = 12 + 16 * tables.count
        for (tag, bytes) in tables {
            writer.write(tag.rawValue)
            writer.write(UInt32(0))
            writer.write(UInt32(offset))
            writer.write(UInt32(bytes.count))
            offset += bytes.count
        }
        for (_, bytes) in tables { writer.write(bytes: bytes) }
        return writer.bytes
    }

    @Test func readsNamesAndStyles() throws {
        let face = try SfntFace(data: Self.font(macStyle: 1))
        #expect(face.familyName == "Test Sans")
        #expect(face.styleName == "Bold")
        #expect(face.styles == .bold)
        #expect(face.hasStyle(.bold))
        #expect(!face.hasStyle(.italic))
        #expect(face.faceCount == 1)
        #expect(face.strikeSize == nil)
    }

    @Test func measuresTheFont() throws {
        let face = try SfntFace(data: Self.font())
        #expect(face.metrics(size: 10) == FontMetrics(ascent: 8, descent: 2, widMax: 11, leading: 1))
        #expect(face.metrics(size: 0) == face.metrics(size: 12))
        let metrics = try #require(face.horizontalMetrics)
        #expect(metrics.ascent == 0.8)
        #expect(metrics.descent == -0.2)
        #expect(metrics.leading == 0.1)
        #expect(metrics.maximumAdvance == 1.1)
    }

    @Test func drawsASquareExactly() throws {
        let face = try SfntFace(data: Self.font())
        let image = try #require(face.glyph(for: "A", size: 10))
        #expect(image == GlyphImage(width: 5, height: 5, left: 1, top: 5, coverage: [UInt8](repeating: 255, count: 25), advance: 7))
        // Half a pixel more on each side at 15: 1.5 to 9, and 7.5 high.
        let larger = try #require(face.glyph(for: "A", size: 15))
        #expect((larger.width, larger.height, larger.left, larger.top) == (8, 8, 1, 8))
        #expect(larger.coverage(column: 0, row: 0) == 64)
        #expect(larger.coverage(column: 0, row: 4) == 128)
        #expect(larger.coverage(column: 4, row: 0) == 128)
        #expect(larger.coverage(column: 7, row: 7) == 255)
    }

    @Test func drawsAContourOfControlPointsAlone() throws {
        let face = try SfntFace(data: Self.font())
        let image = try #require(face.glyph(for: "B", size: 60))
        #expect((image.width, image.height, image.left, image.top) == (60, 60, 0, 60))
        // Four quarter curves, each leaving a sixth of its square outside.
        let area = image.coverage.reduce(0) { $0 + Double($1) / 255 }
        #expect(abs(area - 3600 * 5 / 6) < 10)
        #expect(image.coverage(column: 0, row: 0) == 0)
        #expect(image.coverage(column: 30, row: 30) == 255)
        #expect(image.coverage == image.coverage.reversed())
    }

    @Test func aGlyphWithNoOutlineMovesThePen() throws {
        let face = try SfntFace(data: Self.font())
        #expect(face.glyph(for: "C", size: 10) == .blank(advance: 3))
        #expect(face.glyph(for: "D", size: 10) == nil)
        #expect(face.glyphMetrics(for: "D", size: 10) == nil)
        #expect(face.glyphID(for: "B") == 2)
        #expect(face.glyphID(for: "D") == 0)
    }

    @Test func readsEveryKindOfCharacterMap() throws {
        let bytes = Self.words([0, 1, 1, 0, 0, 12, 0, 262, 0]) + (0 ..< 256).map { $0 == 0x80 ? 2 : 0 }
        #expect(try SfntFace(data: Self.font(characters: bytes)).glyphID(for: "Ä") == 2)
        let trimmed = Self.words([0, 1, 0, 3, 0, 12, 6, 14, 0, 0x20AC, 2, 3, 1])
        #expect(try SfntFace(data: Self.font(characters: trimmed)).glyphID(for: "\u{20AD}") == 1)
        let groups = Self.words([0, 1, 3, 10, 0, 12, 12, 0, 0, 40, 0, 0, 0, 2, 0, 65, 0, 65, 0, 1, 1, 0xF600, 1, 0xF601, 0, 2])
        let face = try SfntFace(data: Self.font(characters: groups))
        #expect(face.glyphID(for: "A") == 1)
        #expect(face.glyphID(for: "\u{1F601}") == 3)
        #expect(face.glyphID(for: "\u{1F602}") == 0)
        let symbol = Self.words([0, 1, 3, 0, 0, 12, 6, 12, 0, 0xF041, 1, 2])
        #expect(try SfntFace(data: Self.font(characters: symbol)).glyphID(for: "A") == 2)
    }

    @Test func refusesWhatIsNotATrueTypeFont() {
        #expect(throws: SfntFace.LoadError.unreadable) { try SfntFace(data: [1, 2, 3]) }
        #expect(throws: SfntFace.LoadError.unreadable) { try SfntFace(path: "/nonexistent.ttf") }
    }

    @Test func aFontCutShortDrawsNothingWrong() throws {
        let whole = Self.font()
        for length in stride(from: 0, to: whole.count, by: 7) {
            guard let face = try? SfntFace(data: Array(whole.prefix(length))) else { continue }
            for character in ["A", "B", "C"] as [Unicode.Scalar] { _ = face.glyph(for: character, size: 24) }
            _ = face.metrics(size: 12)
        }
    }
}

#if FreeType
/// Needs fonts on the machine: the same file read by both.
@Suite struct SfntFaceAgainstFreeTypeTests {

    static let entry = FontFinder().fonts.first { ["arial", "dejavu sans", "liberation sans"].contains($0.family.lowercased()) && $0.path.hasSuffix(".ttf") }

    @Test(.enabled(if: Self.entry != nil)) func agreesOnNamesGlyphsAndInk() throws {
        let path = try #require(Self.entry).path
        let ours = try SfntFace(path: path), theirs = try FreeTypeFace(path: path)
        #expect(ours.familyName == theirs.familyName)
        #expect(ours.styleName == theirs.styleName)
        #expect(ours.styles == theirs.styles)
        #expect(ours.horizontalMetrics?.averageAdvance == theirs.horizontalMetrics?.averageAdvance)
        let (one, other) = (ours.metrics(size: 24), theirs.metrics(size: 24))
        #expect(abs(one.ascent - other.ascent) <= 1 && abs(one.descent - other.descent) <= 1)
        for character in "AgQ&8éß.i".unicodeScalars {
            #expect(ours.glyphID(for: character) == theirs.glyphID(for: character))
            // Large, where fitting to pixels changes little.
            let mine = try #require(ours.glyph(for: character, size: 200)), its = try #require(theirs.glyph(for: character, size: 200))
            // Exactly the pixels the font's own box for the glyph touches,
            // which its instructions, run by FreeType alone, change a little.
            let box = try #require(ours.glyphMetrics(for: character, size: 200)).inkBox
            #expect(mine.left == box.left && mine.top == box.top, "\(character)")
            #expect(abs(mine.width - its.width) <= 4 && abs(mine.height - its.height) <= 4, "\(character)")
            #expect(abs(mine.left - its.left) <= 2 && abs(mine.top - its.top) <= 2, "\(character)")
            #expect(abs(mine.advance - its.advance) <= 1, "\(character)")
            let ink = { (image: GlyphImage) in image.coverage.reduce(0) { $0 + Double($1) / 255 } }
            #expect(abs(ink(mine) / ink(its) - 1) < 0.03, "\(character)")
        }
    }
}
#endif
