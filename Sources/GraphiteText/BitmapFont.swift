// A Macintosh bitmap font: an 'NFNT' or 'FONT' resource, one size's strike
// of 1 bit glyphs, indexed by MacRoman byte. A character it hasn't is drawn
// as its missing symbol.

import GraphiteCore

public final class BitmapFont: FontFace {

    public let familyName: String
    /// The size the strike was drawn for; others are stretched from it.
    public let size: Int

    private let firstCharacter: Int
    private let lastCharacter: Int
    private let widestWidth: Int
    private let maximumKern: Int
    private let height: Int
    private let ascent: Int
    private let descent: Int
    private let leading: Int
    private let rowBytes: Int
    private let image: [UInt8]
    /// Where each glyph starts in the strike, in bits: one a character, the
    /// missing symbol, and the end of it.
    private let locations: [Int]
    /// Each glyph's offset and width; 0xFFFF for one that is missing.
    private let widths: [Int]

    /// The font in a resource's bytes; nil if they aren't a 1 bit font.
    public init?(familyName: String, size: Int, resource data: [UInt8]) {
        func word(_ offset: Int) -> Int? {
            guard offset >= 0, offset + 1 < data.count else { return nil }
            return Int(data[offset]) << 8 | Int(data[offset + 1])
        }
        func signed(_ offset: Int) -> Int? {
            word(offset).map { Int(Int16(bitPattern: UInt16($0))) }
        }
        guard size > 0, let type = word(0), type & 0x000C == 0,
              let first = word(2), let last = word(4), first <= last, last <= 255,
              let widest = signed(6), let kern = signed(8), let height = word(14), let tableWords = word(16),
              let ascent = signed(18), let descent = signed(20), let leading = signed(22), let rowWords = word(24)
        else { return nil }
        let rowBytes = rowWords * 2
        let imageEnd = 26 + rowBytes * height
        // A location and a width for every character, the missing symbol,
        // and one more.
        let count = last - first + 3
        let widthTable = 16 + tableWords * 2
        guard imageEnd + count * 2 <= data.count, widthTable + count * 2 <= data.count else { return nil }
        let locations = (0 ..< count).compactMap { word(imageEnd + $0 * 2) }
        let widths = (0 ..< count).compactMap { word(widthTable + $0 * 2) }
        guard locations.count == count, widths.count == count,
              zip(locations, locations.dropFirst()).dropLast().allSatisfy({ $0 <= $1 && $1 <= rowBytes * 8 })
        else { return nil }
        self.familyName = familyName
        self.size = size
        self.firstCharacter = first
        self.lastCharacter = last
        self.widestWidth = widest
        self.maximumKern = kern
        self.height = height
        self.ascent = ascent
        self.descent = descent
        self.leading = leading
        self.rowBytes = rowBytes
        self.image = Array(data[26 ..< imageEnd])
        self.locations = locations
        self.widths = widths
    }

    public var strikeSize: Int? { size }

    public var kerning: Int { maximumKern }

    public func metrics(size: Int) -> FontMetrics {
        let size = size <= 0 ? 12 : size
        func scaled(_ value: Int) -> Int16 { Int16(clamping: (value * size + self.size / 2) / self.size) }
        return FontMetrics(ascent: scaled(ascent), descent: scaled(descent), widMax: scaled(widestWidth), leading: scaled(leading))
    }

    public func glyph(for character: Unicode.Scalar, size: Int) -> GlyphImage? {
        let size = size <= 0 ? 12 : size
        let code = MacRoman.byte(Character(character)).map(Int.init)
        var index = lastCharacter - firstCharacter + 1
        if let code, code >= firstCharacter, code <= lastCharacter, widths[code - firstCharacter] != 0xFFFF {
            index = code - firstCharacter
        }
        guard widths[index] != 0xFFFF else { return .blank(advance: 0) }
        let offset = widths[index] >> 8, advance = widths[index] & 0xFF
        let start = locations[index], width = max(0, locations[index + 1] - start)
        func scaled(_ value: Int) -> Int { value * size / self.size }
        let columns = scaled(width), rows = scaled(height)
        var coverage = [UInt8](repeating: 0, count: columns * rows)
        for row in 0 ..< rows {
            for column in 0 ..< columns {
                let bit = start + column * self.size / size
                let byte = image[(row * self.size / size) * rowBytes + bit / 8]
                if byte & (0x80 >> (bit % 8)) != 0 { coverage[row * columns + column] = 255 }
            }
        }
        return GlyphImage(width: columns, height: rows, left: scaled(maximumKern + offset), top: scaled(ascent),
                          coverage: coverage, advance: scaled(advance))
    }
}
