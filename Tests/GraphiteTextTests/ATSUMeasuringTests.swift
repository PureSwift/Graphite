import Testing
import GraphiteCore
@testable import GraphiteText

// The answers are Mac OS X 10.5.8's: ReferenceTests/Carbon/ATSUI2-macos-10.5.8-ppc.txt,
// whose layouts are set in Helvetica Bold Oblique at 12 points and Times Bold
// Italic at 18. The faces here have the metrics 10.5 measured those in: the
// advances in 2048ths of an em, the ascent, descent and italic angle.

/// A face of sfnt tables built here: an advance for each character, and one
/// glyph (the first, "C") with an outline.
final class TableFace: FontFace {

    static let advances: [(Unicode.Scalar, UInt16)] = [
        ("C", 1479), ("a", 1139), ("f", 682), ("e", 1139), (" ", 569), ("u", 1251), ("l", 569), ("i", 569),
        ("t", 682), ("m", 1821), ("o", 1251), ("n", 1251), (",", 569), ("c", 1139), ("r", 797), ("s", 1139), (".", 569),
    ]

    let familyName: String
    let italicAngle: Double
    let ascent: Double
    let descent: Double

    init(familyName: String = "Helvetica", italicAngle: Double = -12, ascent: Double = 1577.0 / 2048, descent: Double = -471.0 / 2048) {
        self.familyName = familyName
        self.italicAngle = italicAngle
        self.ascent = ascent
        self.descent = descent
    }

    func metrics(size: Int) -> FontMetrics {
        FontMetrics(ascent: Int16((ascent * Double(size)).rounded()), descent: Int16((-descent * Double(size)).rounded()), widMax: 0, leading: 0)
    }

    func glyph(for character: Unicode.Scalar, size: Int) -> GlyphImage? {
        guard let advance = Self.advances.first(where: { $0.0 == character })?.1 else { return nil }
        let width = Int(Double(advance) * Double(size) / 2048)
        let ink = character == " " ? 0 : width
        return GlyphImage(width: ink, height: ink == 0 ? 0 : size * 3 / 4, left: 0, top: size * 3 / 4,
                          coverage: [UInt8](repeating: 255, count: ink * (ink == 0 ? 0 : size * 3 / 4)), advance: width)
    }

    func glyphID(for character: Unicode.Scalar) -> UInt16 {
        Self.advances.firstIndex { $0.0 == character }.map { UInt16($0 + 1) } ?? 0
    }

    var horizontalMetrics: HorizontalFontMetrics? {
        HorizontalFontMetrics(ascent: ascent, descent: descent, italicAngle: italicAngle)
    }

    static func u16(_ value: Int) -> [UInt8] { [UInt8(value >> 8 & 0xFF), UInt8(value & 0xFF)] }

    /// "C"'s outline: a square of four points, the second off the curve.
    static let outline: [UInt8] = u16(1) + u16(100) + u16(0) + u16(1300) + u16(1400) + u16(3)   // 1 contour, box
        + u16(0)                                                                                 // no instructions
        + [1, 0, 1, 1]                                                                           // flags: on, off, on, on
        + u16(100) + u16(1100) + u16(0) + u16(65536 - 1100)                                      // x deltas
        + u16(0) + u16(1400) + u16(0) + u16(65536 - 1400)                                        // y deltas

    func table(_ tag: FourCharCode) -> [UInt8]? {
        let count = Self.advances.count + 1
        switch tag {
        case "head":
            var head = [UInt8](repeating: 0, count: 54)
            head[18 ..< 20] = ArraySlice(Self.u16(2048))
            return head
        case "hhea":
            var hhea = [UInt8](repeating: 0, count: 36)
            hhea[34 ..< 36] = ArraySlice(Self.u16(count))
            return hhea
        case "maxp": return [0, 0, 0x50, 0] + Self.u16(count)
        case "hmtx": return Self.u16(0) + Self.u16(0) + Self.advances.flatMap { Self.u16(Int($0.1)) + Self.u16($0.0 == "C" ? 171 : 50) }
        case "loca": return [0, 0] + Self.u16(0) + Self.u16(Self.outline.count / 2) + Array(repeating: Self.u16(Self.outline.count / 2), count: count - 1).flatMap { $0 }
        case "glyf": return Self.outline
        case "feat":
            // One feature, ligatures (1), named 256, with one setting named 257.
            return [0, 1, 0, 0] + Self.u16(1) + [0, 0, 0, 0, 0, 0] + Self.u16(1) + Self.u16(1) + [0, 0, 0, 24] + Self.u16(0x8000) + Self.u16(256)
                + Self.u16(2) + Self.u16(257)
        default: return nil
        }
    }
}

/// "Cafe\u{301} au lait\tmon ami, encore une fois.": a combining accent at 4,
/// a tab at 13.
let probeText = Array("Cafe\u{301} au lait\tmon ami, encore une fois.".utf16)

@Suite struct ATSUTypesetterTests {

    static let helvetica = ATSUTypesetter.Font(face: TableFace(), size: 12)
    static let times = ATSUTypesetter.Font(face: TableFace(familyName: "Times", italicAngle: -15, ascent: 0.75, descent: -0.217), size: 18)

    let plain = ATSUTypesetter(characters: probeText, range: 0 ..< 39, runs: [.init(range: 0 ..< 39, font: helvetica)])
    let two = ATSUTypesetter(characters: probeText, range: 0 ..< 39, runs: [.init(range: 0 ..< 13, font: helvetica), .init(range: 13 ..< 39, font: times)])

    func near(_ value: Double, _ expected: Double, _ tolerance: Double = 0.005) -> Bool { abs(value - expected) <= tolerance }

    @Test func glyphs() {
        #expect(probeText.count == 39)
        let info = plain.glyphInfo(of: 0 ..< 39)
        #expect(info.count == 39)
        #expect(info.map(\.offset) == Array(0 ..< 39))
        // The accent: no glyph in the font, so deleted, not advancing, its
        // caret halfway across the e.
        #expect(info[4].glyphID == 0xFFFF)
        #expect(near(info[4].idealX, 19.336))
        #expect(info[4].caretX == 22)
        #expect(near(info[5].idealX, 26.010))
        #expect(near(info[13].idealX, 64.020, 0.01))
        #expect(near(info[14].idealX, 67.354, 0.01))
        // Flags: the character's size, and white space for spaces and the tab.
        #expect(info[0].flags == 2)
        #expect(info[5].flags == 0x0004_0002)
        #expect(info[13].flags == 0x0004_0002)
        #expect(info.map(\.screenX)[0 ... 3] == [0, 9, 15, 19])
    }

    @Test func measuring() throws {
        func bounds(_ layout: ATSUTypesetter, _ offset: UInt32, _ length: UInt32) throws -> ATSUTypesetter.Bounds {
            layout.bounds(of: try layout.characters(offset: offset, length: length))
        }
        let all = try bounds(plain, 0, 39)
        #expect(near(all.after, 215.385, 0.01))
        #expect(all.before == 0 && all.ascent == 9 && all.descent == 3)
        #expect(try bounds(plain, 0xFFFF_FFFF, 0xFFFF_FFFF) == all)
        #expect(near(try bounds(plain, 0, 4).after, 26.010))
        #expect(near(try bounds(plain, 0, 5).after, 26.010))
        #expect(try bounds(plain, 4, 1).after == 0)
        #expect(near(try bounds(plain, 13, 1).after, 3.334))
        #expect(near(try bounds(plain, 12, 2).after, 7.330))
        #expect(try bounds(plain, 0, 0) == ATSUTypesetter.Bounds(before: 0, after: 0, ascent: 0, descent: 0))
        #expect(throws: ATSUError.invalidTextRange) { try bounds(plain, 30, 20) }
        let first = try bounds(two, 0, 13), second = try bounds(two, 13, 26)
        #expect(near(first.after, 64.020, 0.01) && first.ascent == 9 && first.descent == 3)
        #expect(second.ascent == 14 && second.descent == 4)
    }

    @Test func carets() {
        let slope = 1.912 / 9
        for (offset, x) in [(0, 0.0), (1, 9), (2, 15), (3, 19), (4, 22), (5, 26), (13, 64), (39, 215)] {
            let caret = plain.caret(at: offset)
            #expect(near(caret.x, x + 1.912, 0.01), "offset \(offset)")
            #expect(near(caret.deltaX, x - 0.637, 0.01))
            #expect(caret.y == -9 && caret.deltaY == 3)
            #expect(near(caret.x - caret.deltaX, slope * 12, 0.01))
        }
        // At the second run, its font's ascent and lean.
        let caret = two.caret(at: 13)
        #expect(near(caret.x, 67.753, 0.01))
        #expect(caret.y == -14 && caret.deltaY == 4)
    }

    @Test func hitTesting() {
        // Before the line, at its start; past it, at its end. (10.5 splits a
        // character at other points than its halves.)
        #expect(plain.hit(x: -10, y: 0) == .init(primary: 0, isLeading: true, secondary: 0))
        #expect(plain.hit(x: -3, y: 0) == .init(primary: 0, isLeading: true, secondary: 0))
        #expect(plain.hit(x: 11, y: 0) == .init(primary: 1, isLeading: true, secondary: 2))
        #expect(plain.hit(x: 214, y: 0) == .init(primary: 39, isLeading: false, secondary: 38))
        #expect(plain.hit(x: 221, y: 0) == .init(primary: 39, isLeading: false, secondary: 39))
        #expect(plain.hit(x: 30, y: 0, movement: .word) == .init(primary: 6, isLeading: true, secondary: 6))
    }

    @Test func cursorMovement() {
        func moves(_ movement: ATSUTypesetter.CursorMovement, next: Bool) -> [Int] {
            (0 ... 39).map { next ? plain.next(after: $0, movement: movement) : plain.previous(before: $0, movement: movement) }
        }
        #expect(moves(.character, next: true) == Array(1 ... 39) + [39])
        #expect(moves(.character, next: false) == [0] + Array(0 ... 38))
        let cluster = [1, 2, 3, 5, 5] + Array(6 ... 39) + [39]
        let clusterBack = [0, 0, 1, 2, 3, 3] + Array(5 ... 38)
        #expect(moves(.typographicCluster, next: true) == cluster)
        #expect(moves(.typographicCluster, next: false) == clusterBack)
        #expect(moves(.characterCluster, next: true) == cluster)
        #expect(moves(.characterCluster, next: false) == clusterBack)
        #expect(moves(.word, next: true) == [5, 5, 5, 5, 5, 6, 8, 8, 9, 13, 13, 13, 13, 14, 17, 17, 17, 18, 21, 21, 21, 22, 23, 29, 29, 29, 29, 29, 29, 30, 33, 33, 33, 34, 38, 38, 38, 38, 39, 39])
        #expect(moves(.word, next: false) == [0, 0, 0, 0, 0, 0, 5, 6, 6, 8, 9, 9, 9, 9, 13, 14, 14, 14, 17, 18, 18, 18, 21, 22, 23, 23, 23, 23, 23, 23, 29, 30, 30, 30, 33, 34, 34, 34, 34, 38])
    }

    @Test func breakingLines() {
        for (width, offset, inWord) in [(20.0, 3, true), (50, 9, false), (80, 13, false), (110, 18, false), (140, 23, false),
                                        (170, 30, false), (200, 34, false), (3, 0, true)] {
            let result = plain.breakLine(from: 0, width: width)
            #expect(result.offset == offset && result.inWord == inWord, "width \(width)")
        }
        #expect(plain.breakLine(from: 0, width: nil) == (39, false))
        #expect(plain.breakLine(from: 14, width: 50).offset == 18)
        #expect(plain.batchBreaks(in: 0 ..< 39, width: 80, kept: []) == [13, 23, 34])
        // A break set by hand stays, and the lines after it start there.
        #expect(plain.batchBreaks(in: 0 ..< 39, width: 140, kept: [13]) == [13, 34])
    }

    @Test func lines() {
        let broken = ATSUTypesetter(characters: probeText, range: 0 ..< 39, runs: [.init(range: 0 ..< 39, font: Self.helvetica)], softBreaks: [13, 23, 34])
        #expect(broken.lines.map(\.range) == [0 ..< 13, 13 ..< 23, 23 ..< 34, 34 ..< 39])
        #expect(broken.lines.map(\.baseline) == [0, 12, 24, 36])
        // A line's carets are from its own start and baseline: the tab
        // starting the second advances by a space.
        let caret = broken.caret(at: 14)
        #expect(near(caret.x, 3 + 1.912, 0.01) && caret.y == -9)
        #expect(near(broken.bounds(of: 0 ..< 13).after, 64.020, 0.01))
        #expect(broken.hit(x: 5, y: 14).primary == 14)
    }

    @Test func glyphBounds() {
        let caret = plain.glyphBounds(of: 0 ..< 5, origin: (0, 0), fractional: false)
        #expect(caret.count == 1)
        #expect(near(caret[0].upperLeft.x, 1.912, 0.01) && caret[0].upperLeft.y == -9)
        #expect(near(caret[0].upperRight.x, 27.912, 0.01) && caret[0].upperRight.y == -9)
        #expect(near(caret[0].lowerRight.x, 25.363, 0.01) && caret[0].lowerRight.y == 3)
        #expect(near(caret[0].lowerLeft.x, -0.637, 0.01))
        let fractional = plain.glyphBounds(of: 0 ..< 5, origin: (0, 0), fractional: true)
        #expect(near(fractional[0].upperRight.x, 27.921, 0.01))
        let moved = plain.glyphBounds(of: 0 ..< 5, origin: (10, 20), fractional: true)
        #expect(near(moved[0].upperLeft.x, 11.912, 0.01) && moved[0].upperLeft.y == 11)
        #expect(near(moved[0].lowerRight.x, 35.373, 0.01) && moved[0].lowerRight.y == 23)
        #expect(two.glyphBounds(of: 10 ..< 16, origin: (0, 0), fractional: true).count == 1)
    }

    @Test func highlighting() {
        #expect(plain.highlight(of: 0 ..< 5, origin: (0, 20)) == [Rect(top: 11, left: -1, bottom: 23, right: 28)])
        #expect(plain.highlight(of: 5 ..< 13, origin: (10, 20)) == [Rect(top: 11, left: 35, bottom: 23, right: 76)])
        let whole = two.highlight(of: 0 ..< 39, origin: (0, 20))
        #expect(whole.count == 1 && whole[0].top == 6 && whole[0].left == -1 && whole[0].bottom == 24)
        #expect(plain.highlight(of: 3 ..< 3, origin: (0, 0)).isEmpty)
    }

    @Test func ink() {
        let box = plain.inkBounds(of: 0 ..< 39, origin: (x: 0, y: 0))
        #expect(box?.top == -9 && box?.left == 0)
        #expect(plain.inkBounds(of: 4 ..< 5, origin: (x: 0, y: 0)) == nil)
    }
}

@Suite struct SfntGlyphTests {

    let glyphs = SfntGlyphs { TableFace().table($0) }!

    @Test func metrics() throws {
        #expect(glyphs.unitsPerEm == 2048)
        #expect(glyphs.glyphCount == 18)
        #expect(glyphs.hasQuadraticOutlines)
        let ideal = try #require(glyphs.idealMetrics(1, size: 12))
        #expect(abs(ideal.advance - 8.666) < 0.001)
        #expect(abs(ideal.sideBearing - 1.002) < 0.001)
        #expect(abs(ideal.otherSideBearing - Double(1479 - 1300) * 12 / 2048) < 0.001)
        let screen = try #require(glyphs.screenMetrics(1, size: 12, wholePixels: true))
        #expect(screen.advance == 9 && screen.width == 8 && screen.height == 9 && screen.left == 0 && screen.top == 9)
        #expect(glyphs.box(2) == nil)
        #expect(glyphs.advance(99) == nil)
    }

    @Test func curvePaths() throws {
        let contours = try #require(glyphs.contours(1))
        #expect(contours.count == 1)
        #expect(contours[0].map(\.onCurve) == [true, false, true, true])
        #expect(contours[0].map(\.x) == [100, 1200, 1200, 100])
        #expect(contours[0].map(\.y) == [0, 1400, 1400, 0])
        let bytes = try #require(glyphs.curvePaths(1, size: 2048, bigEndian: true))
        // A contour of 4 points: its count, one word of bits, 4 points.
        #expect(bytes.count == 4 + 4 + 4 + 4 * 8)
        #expect(Array(bytes[0 ..< 12]) == [0, 0, 0, 1, 0, 0, 0, 4, 0x40, 0, 0, 0])
        #expect(Array(bytes[12 ..< 16]) == [0x42, 0xC8, 0, 0])            // 100.0
    }

    @Test func features() {
        let features = FontFeatures(table: TableFace().table("feat"))
        #expect(features.features.map(\.type) == [1])
        #expect(features.features[0].selectors.map(\.selector) == [2])
        #expect(features.features[0].selectors[0].isDefault)
        #expect(features.features[0].isExclusive)
        #expect(features.nameCode(type: 1, selector: 0xFFFF) == 256)
        #expect(features.nameCode(type: 1, selector: 2) == 257)
        #expect(features.nameCode(type: 9, selector: 0xFFFF) == nil)
        #expect(FontFeatures(table: nil).features.isEmpty)
        #expect(FontTracking(table: nil).horizontal.isEmpty)
        #expect(FontVariations(table: nil).axes.isEmpty)
    }

    @Test func names() {
        let names = FontNames(records: [
            .init(code: 1, platform: 1, script: 0, language: 0, bytes: Array("Helvetica".utf8)),
            .init(code: 4, platform: 1, script: 0, language: 0, bytes: Array("Helvetica Bold Oblique".utf8)),
            .init(code: 2, platform: 3, script: 1, language: 1033, bytes: [0, 0x42]),
        ])
        #expect(names.find(code: 4, platform: 1)?.index == 1)
        #expect(names.find(code: 1)?.record.text == "Helvetica")
        #expect(names.find(code: 9999) == nil)
        #expect(names.records[2].text == "B")
        #expect(names.contains(Array("helvetica".utf8), code: 1))
        #expect(!names.contains(Array("Times".utf8), code: 1))
    }
}

@Suite struct ATSUSoftBreakTests {

    func layout() throws -> ATSUTextLayout<Int> {
        var layout = ATSUTextLayout<Int>()
        try layout.setText(address: 1, isHandle: false, offset: 0, length: 39, total: 39)
        return layout
    }

    @Test func settingAndClearing() throws {
        var layout = try layout()
        for offset: UInt32 in [10, 25, 10, 0, 39] { try layout.setSoftBreak(at: offset) }
        #expect(throws: ATSUError.invalidTextRange) { try layout.setSoftBreak(at: 42) }
        #expect(try layout.softBreaks(offset: 0xFFFF_FFFF, length: 0xFFFF_FFFF) == [10, 25, 39])
        try layout.clearSoftBreaks(offset: 5, length: 10)
        #expect(layout.softBreaks == [25, 39])
        try layout.insertText(at: 2, count: 0)
        #expect(layout.softBreaks == [25, 39])
        try layout.setText(address: 1, isHandle: false, offset: 0, length: 39, total: 39)
        #expect(layout.softBreaks.isEmpty)
    }

    @Test func batches() throws {
        var layout = try layout()
        let typesetter = ATSUTypesetter(characters: probeText, range: 0 ..< 39, runs: [.init(range: 0 ..< 39, font: ATSUTypesetterTests.helvetica)])
        // ATSUBreakLine keeping its break, then batches at 80 and at 140.
        try layout.setSoftBreak(at: 13)
        func batch(_ width: Double) throws -> [Int] {
            let kept = try layout.keptBreaks(offset: 0xFFFF_FFFF, length: 0xFFFF_FFFF)
            let breaks = typesetter.batchBreaks(in: 0 ..< 39, width: width, kept: kept)
            return try layout.batchBreaks(breaks, offset: 0xFFFF_FFFF, length: 0xFFFF_FFFF)
        }
        #expect(try batch(80) == [13, 23, 34])
        #expect(try batch(140) == [13, 34])
        #expect(try layout.softBreaks(offset: 0, length: 10).isEmpty)
        try layout.clearSoftBreaks(offset: 0xFFFF_FFFF, length: 0xFFFF_FFFF)
        #expect(layout.softBreaks.isEmpty)
    }
}

@Suite struct ATSUFlatteningTests {

    let format = ATSUValueFormat.classic

    func style(font: UInt32, points: Int32, bold: Bool, format: ATSUValueFormat = .classic) throws -> ATSUStyle {
        var style = ATSUStyle()
        try style.set(ATSUStyle.Tag.font, to: format.bytes(font), format: format)
        try style.set(ATSUStyle.Tag.size, to: format.bytes(points << 16), format: format)
        try style.set(ATSUStyle.Tag.boldface, to: [bold ? 1 : 0], format: format)
        return style
    }

    let names: [UInt32: String] = [1: "Helvetica Bold Oblique", 2: "Times Bold Italic"]

    func name(_ font: UInt32) -> [UInt8]? { names[font].map { Array($0.utf8) } }

    func font(_ name: ATSUFlattenedFontName) -> UInt32? {
        names.first { Array($0.value.utf8) == name.name }?.key
    }

    func hex(_ string: String) -> [UInt8] {
        let digits = Array(string.filter { !$0.isWhitespace })
        return stride(from: 0, to: digits.count, by: 2).map { UInt8(String(digits[$0 ... $0 + 1]), radix: 16)! }
    }

    @Test func stream() throws {
        let styles = [try style(font: 1, points: 12, bold: false), try style(font: 2, points: 18, bold: true)]
        let runs = [ATSUStyledText.Run(length: 13, style: 0), .init(length: 26, style: 1)]
        let bytes = ATSUStyledText.flatten(runs: runs, styles: styles, format: format, fontName: name)
        #expect(bytes == hex("""
            00000002000000f8000000000000001400000028000000020000000d00000000
            0000001a00000001000000020000006800000003000000000000000000000100
            000000010000000000000105000000386e616d64000000300000000100000004
            0000000100000000000000000000001648656c76657469636120426f6c64204f
            626c6971756500000000010600000004000c0000000000640000000300000000
            0000000000000100000000010100000000000105000000346e616d640000002c
            00000001000000040000000100000000000000000000001154696d657320426f
            6c64204974616c6963000000000001060000000400120000
            """))
        let empty = ATSUStyledText.flatten(runs: [.init(length: 5, style: 0)], styles: [ATSUStyle()], format: format, fontName: name)
        #expect(empty == hex("00000002000000340000000000000014000000200000000100000005000000000000000100000010000000000000000000000000"))
        let back = try ATSUStyledText.unflatten(bytes, format: format, font: font)
        #expect(back.runs == runs)
        #expect(back.styles.count == 2)
        for (made, original) in zip(back.styles, styles) {
            #expect(made.compare(to: original) == .equals)
            #expect(made.attributes.all.count == 3)
        }
        #expect(throws: ATSUError.badStreamData) { try ATSUStyledText.unflatten(Array(bytes.prefix(10)), format: self.format, font: self.font) }
        // In a little-endian program's format, the same stream.
        let little = ATSUValueFormat(pointerSize: 4, floatSize: 4, bigEndian: false)
        let swapped = [try style(font: 1, points: 12, bold: false, format: little), try style(font: 2, points: 18, bold: true, format: little)]
        let littleBytes = ATSUStyledText.flatten(runs: runs, styles: swapped, format: little, fontName: name)
        #expect(littleBytes == bytes)
        let read = try ATSUStyledText.unflatten(littleBytes, format: little, font: font)
        #expect(read.styles[0].attributes[ATSUStyle.Tag.size] == little.bytes(Int32(12 << 16)))
    }

    @Test func handle() throws {
        let big = try style(font: 2, points: 18, bold: true)
        let bytes = big.handleBytes(format: format, fontName: name)
        #expect(bytes == hex("000000010000004a000000030000000000000000000001000000000101000001050000001908080808001154696d657320426f6c64204974616c69630000000001060000000400120000"))
        var pasted = ATSUStyle()
        try pasted.paste(handle: bytes, format: format, font: font)
        #expect(pasted.compare(to: big) == .equals)
        #expect(throws: ATSUError.badStreamData) { try pasted.paste(handle: Array(bytes.prefix(3)), format: self.format, font: self.font) }
        #expect(ATSUStyle().handleBytes(format: format, fontName: name).count == 20)
    }
}
