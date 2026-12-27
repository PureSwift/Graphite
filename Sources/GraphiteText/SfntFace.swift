// Faces from TrueType fonts, read and drawn here, with no library: for
// builds without FreeType, and for programs that want none. A font of cubic
// outlines ('CFF ') or of bitmaps alone isn't read. Outlines are drawn as the
// font has them: its instructions, which fit them to the pixels, aren't run.

import protocol Foundation.ContiguousBytes
import struct Foundation.Data
import struct Foundation.URL
import Synchronization
import GraphiteCore

public final class SfntFace: FontFace, Sendable {

    public enum LoadError: Error, Equatable {
        case unreadable
    }

    public let familyName: String

    /// The style name the font says ("Regular", "Bold Italic").
    public let styleName: String

    /// The styles the font itself is: its bold and italic bits.
    public let styles: TextStyle

    /// How many faces the font file has: more than 1 for a collection (.ttc).
    public let faceCount: Int

    private let tables: SfntTables
    private let unitsPerEm: Double

    /// What drawing needs, read when a character is first asked for, so that
    /// listing fonts reads only their names.
    private struct Drawing: Sendable {
        var glyphs: SfntGlyphs?
        var characters: CharacterMap?
    }

    private struct Key: Hashable {
        var glyph: UInt16
        var size: Int
    }

    private struct State {
        var drawing: Drawing?
        var images: [Key: GlyphImage] = [:]
    }

    private let state = Mutex(State())

    /// A font in memory: `index` picks the face of a collection.
    public init(data bytes: some ContiguousBytes, index: Int = 0) throws(LoadError) {
        let font = Data(zeroBased: bytes)
        guard let tables = try? SfntTables(font: font, index: index),
              tables.tags.contains("glyf"), tables.tags.contains("loca"), tables.tags.contains("cmap"),
              let unitsPerEm = tables.unitsPerEm, unitsPerEm > 0 else { throw .unreadable }
        self.tables = tables
        self.unitsPerEm = Double(unitsPerEm)
        styles = tables.styles
        let names = FontNames(table: tables.table("name") ?? [])
        // The family of any number of styles, and the one of four.
        familyName = Self.name(names, codes: [16, 1]) ?? "Unknown"
        styleName = Self.name(names, codes: [17, 2]) ?? ""
        faceCount = Self.faceCount(font)
    }

    /// A font file by its path, mapped into memory.
    public convenience init(path: String, index: Int = 0) throws(LoadError) {
        guard let font = try? Data(contentsOf: URL(fileURLWithPath: path), options: .alwaysMapped) else { throw .unreadable }
        try self.init(data: font, index: index)
    }

    private static func faceCount(_ font: Data) -> Int {
        let reader = BigEndianReader(font)
        guard (try? reader.peek(UInt32.self, at: 0)) == FourCharCode("ttcf").rawValue,
              let count = try? reader.peek(UInt32.self, at: 8) else { return 1 }
        return max(1, min(Int(clamping: count), (font.count - 12) / 4))
    }

    /// The first of some names the font has, in English where it says so.
    private static func name(_ names: FontNames, codes: [UInt32]) -> String? {
        for code in codes {
            let found = names.find(code: code, platform: 3, language: 0x409) ?? names.find(code: code, platform: 1, language: 0)
                ?? names.find(code: code, platform: 0) ?? names.find(code: code)
            if let text = found?.record.text, !text.isEmpty { return text }
        }
        return nil
    }

    private func withDrawing<Result>(_ body: (inout State, Drawing) -> Result) -> Result {
        state.withLock { state in
            let drawing = state.drawing ?? Drawing(glyphs: SfntGlyphs(table: tables.table),
                                                   characters: tables.table("cmap").flatMap(CharacterMap.init(table:)))
            state.drawing = drawing
            return body(&state, drawing)
        }
    }

    // MARK: FontFace

    /// The font is its own plain face: bold and italic ones say so, and the
    /// rest are drawn from its glyphs.
    public func hasStyle(_ style: TextStyle) -> Bool {
        style == styles || style.isEmpty
    }

    public func table(_ tag: FourCharCode) -> [UInt8]? { tables.table(tag) }

    /// The font's table directory as its file has it.
    public var tableDirectory: [UInt8]? { tables.directoryBytes }

    public func glyphID(for character: Unicode.Scalar) -> UInt16 {
        withDrawing { $1.characters?.glyph(for: character) ?? 0 }
    }

    /// The pixels of an em: 12 where no size is asked for, as QuickDraw's
    /// default is.
    private func scale(_ size: Int) -> Double { Double(size <= 0 ? 12 : size) / unitsPerEm }

    public func metrics(size: Int) -> FontMetrics {
        let scale = scale(size), lines = lines
        let ascent = Int((Double(lines.ascent) * scale).rounded(.up)), descent = Int((Double(-lines.descent) * scale).rounded(.up))
        let height = Int((Double(lines.ascent - lines.descent + lines.gap) * scale).rounded(.up))
        return FontMetrics(ascent: Int16(clamping: ascent), descent: Int16(clamping: descent),
                           widMax: Int16(clamping: Int((Double(tables.maximumAdvance ?? 0) * scale).rounded(.up))),
                           leading: Int16(clamping: max(0, height - ascent - descent)))
    }

    /// The ascent, descent (negative) and line gap in font units: 'hhea''s,
    /// or the 'OS/2' typographic ones where it has none.
    private var lines: (ascent: Int, descent: Int, gap: Int) {
        func fields(_ tag: FourCharCode, at offset: Int) -> (Int, Int, Int)? {
            let table = SfntBytes(bytes: tables.table(tag) ?? [])
            guard let ascent = table.i16(offset), let descent = table.i16(offset + 2), let gap = table.i16(offset + 4),
                  ascent != 0 || descent != 0 else { return nil }
            return (Int(ascent), Int(descent), Int(gap))
        }
        return fields("hhea", at: 4) ?? fields("OS/2", at: 68) ?? (0, 0, 0)
    }

    public var horizontalMetrics: HorizontalFontMetrics? {
        let lines = lines
        func ems(_ units: Int?) -> Double? { units.map { Double($0) / unitsPerEm } }
        let ascent = Double(lines.ascent) / unitsPerEm
        var metrics = HorizontalFontMetrics(ascent: ascent, descent: Double(lines.descent) / unitsPerEm,
                                            leading: max(0, Double(lines.gap) / unitsPerEm))
        metrics.maximumAdvance = ems(tables.maximumAdvance) ?? 0
        metrics.minimumLeftSideBearing = ems(tables.minimumLeftSideBearing) ?? 0
        if let underline = tables.underline {
            metrics.underlinePosition = Double(underline.position) / unitsPerEm
            metrics.underlineThickness = Double(underline.thickness) / unitsPerEm
        }
        metrics.averageAdvance = ems(tables.averageAdvance) ?? metrics.maximumAdvance / 2
        metrics.capHeight = ems(tables.capHeight) ?? ascent
        metrics.xHeight = ems(tables.xHeight) ?? ascent / 2
        metrics.italicAngle = tables.italicAngle ?? 0
        return metrics
    }

    public func glyphMetrics(for character: Unicode.Scalar, size: Int) -> GlyphMetrics? {
        withDrawing { _, drawing in
            guard let glyph = drawing.characters?.glyph(for: character), glyph != 0,
                  let advance = drawing.glyphs?.advance(glyph) else { return nil }
            let scale = scale(size)
            guard let box = drawing.glyphs?.box(glyph) else {
                return GlyphMetrics(advance: Double(advance) * scale, leftSideBearing: 0, top: 0, width: 0, height: 0)
            }
            return GlyphMetrics(advance: Double(advance) * scale, leftSideBearing: Double(box.xMin) * scale, top: Double(box.yMax) * scale,
                                width: Double(box.xMax - box.xMin) * scale, height: Double(box.yMax - box.yMin) * scale)
        }
    }

    /// The images kept: enough for the characters of a text in a few sizes.
    private static let imageLimit = 2048

    public func glyph(for character: Unicode.Scalar, size: Int) -> GlyphImage? {
        withDrawing { state, drawing in
            guard let glyph = drawing.characters?.glyph(for: character), glyph != 0, let glyphs = drawing.glyphs,
                  let advance = glyphs.advance(glyph) else { return nil }
            let key = Key(glyph: glyph, size: size)
            if let image = state.images[key] { return image }
            let scale = scale(size)
            let drawn = OutlineCoverage(contours: glyphs.contours(glyph) ?? [], scale: scale)
            let image = GlyphImage(width: drawn.width, height: drawn.height, left: drawn.left, top: drawn.top, coverage: drawn.pixels,
                                   advance: Int((Double(advance) * scale).rounded()))
            if state.images.count >= Self.imageLimit { state.images.removeAll() }
            state.images[key] = image
            return image
        }
    }
}
