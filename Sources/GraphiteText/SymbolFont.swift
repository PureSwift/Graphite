// The Symbol font's characters. Its codes weren't Mac Roman's: 'q' drew a
// theta. A program draws it with those codes, and a font of today has the
// characters by their Unicode values, so the face found for it is asked for
// those.

import GraphiteCore

/// The character codes of the classic Symbol font, as Apple's mapping table to
/// Unicode has them.
public enum SymbolEncoding {

    /// The character a code drew; nil for one the font had nothing at.
    public static func character(of code: UInt8) -> Unicode.Scalar? {
        switch code {
        case 0x20 ... 0x7E: Unicode.Scalar(low[Int(code) - 0x20])
        case 0xA0 ... 0xFE: high[Int(code) - 0xA0] == 0 ? nil : Unicode.Scalar(high[Int(code) - 0xA0])
        default: nil
        }
    }

    private static let low: [UInt16] = [
        0x0020, 0x0021, 0x2200, 0x0023, 0x2203, 0x0025, 0x0026, 0x220D, 0x0028, 0x0029, 0x2217, 0x002B, 0x002C, 0x2212, 0x002E, 0x002F,
        0x0030, 0x0031, 0x0032, 0x0033, 0x0034, 0x0035, 0x0036, 0x0037, 0x0038, 0x0039, 0x003A, 0x003B, 0x003C, 0x003D, 0x003E, 0x003F,
        0x2245, 0x0391, 0x0392, 0x03A7, 0x0394, 0x0395, 0x03A6, 0x0393, 0x0397, 0x0399, 0x03D1, 0x039A, 0x039B, 0x039C, 0x039D, 0x039F,
        0x03A0, 0x0398, 0x03A1, 0x03A3, 0x03A4, 0x03A5, 0x03C2, 0x03A9, 0x039E, 0x03A8, 0x0396, 0x005B, 0x2234, 0x005D, 0x22A5, 0x005F,
        0xF8E5, 0x03B1, 0x03B2, 0x03C7, 0x03B4, 0x03B5, 0x03C6, 0x03B3, 0x03B7, 0x03B9, 0x03D5, 0x03BA, 0x03BB, 0x03BC, 0x03BD, 0x03BF,
        0x03C0, 0x03B8, 0x03C1, 0x03C3, 0x03C4, 0x03C5, 0x03D6, 0x03C9, 0x03BE, 0x03C8, 0x03B6, 0x007B, 0x007C, 0x007D, 0x223C,
    ]

    private static let high: [UInt16] = [
        0x20AC, 0x03D2, 0x2032, 0x2264, 0x2044, 0x221E, 0x0192, 0x2663, 0x2666, 0x2665, 0x2660, 0x2194, 0x2190, 0x2191, 0x2192, 0x2193,
        0x00B0, 0x00B1, 0x2033, 0x2265, 0x00D7, 0x221D, 0x2202, 0x2022, 0x00F7, 0x2260, 0x2261, 0x2248, 0x2026, 0x23D0, 0x23AF, 0x21B5,
        0x2135, 0x2111, 0x211C, 0x2118, 0x2297, 0x2295, 0x2205, 0x2229, 0x222A, 0x2283, 0x2287, 0x2284, 0x2282, 0x2286, 0x2208, 0x2209,
        0x2220, 0x2207, 0x00AE, 0x00A9, 0x2122, 0x220F, 0x221A, 0x22C5, 0x00AC, 0x2227, 0x2228, 0x21D4, 0x21D0, 0x21D1, 0x21D2, 0x21D3,
        0x25CA, 0x3008, 0x00AE, 0x00A9, 0x2122, 0x2211, 0x239B, 0x239C, 0x239D, 0x23A1, 0x23A2, 0x23A3, 0x23A7, 0x23A8, 0x23A9, 0x23AA,
        0x0000, 0x3009, 0x222B, 0x2320, 0x23AE, 0x2321, 0x239E, 0x239F, 0x23A0, 0x23A4, 0x23A5, 0x23A6, 0x23AB, 0x23AC, 0x23AD,
    ]
}

/// A face that has Symbol's characters by their Unicode values, asked for them
/// by the font's own codes. A character that is no code's is itself.
final class SymbolFace: FontFace {

    private let face: any FontFace

    init(_ face: any FontFace) { self.face = face }

    private func character(for character: Unicode.Scalar) -> Unicode.Scalar {
        // Codes come through Mac Roman, as all a port's text does.
        guard let code = MacRoman.encode(String(character))?.first,
              let symbol = SymbolEncoding.character(of: code) else { return character }
        return symbol
    }

    /// The character to ask for: the code's own where the face is one that
    /// keeps the codes.
    private func known(_ asked: Unicode.Scalar, size: Int) -> Unicode.Scalar {
        let symbol = character(for: asked)
        return symbol != asked && face.glyph(for: symbol, size: size) == nil ? asked : symbol
    }

    var familyName: String { face.familyName }
    func hasStyle(_ style: TextStyle) -> Bool { face.hasStyle(style) }
    var strikeSize: Int? { face.strikeSize }
    var kerning: Int { face.kerning }
    func metrics(size: Int) -> FontMetrics { face.metrics(size: size) }
    func glyph(for character: Unicode.Scalar, size: Int) -> GlyphImage? {
        face.glyph(for: known(character, size: size), size: size)
    }
    func table(_ tag: FourCharCode) -> [UInt8]? { face.table(tag) }
    var horizontalMetrics: HorizontalFontMetrics? { face.horizontalMetrics }
    func glyphID(for character: Unicode.Scalar) -> UInt16 { face.glyphID(for: known(character, size: 12)) }
    func glyphMetrics(for character: Unicode.Scalar, size: Int) -> GlyphMetrics? {
        face.glyphMetrics(for: known(character, size: size), size: size)
    }
}
