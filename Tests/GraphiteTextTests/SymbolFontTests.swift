import Graphite2D
import GraphiteCore
import GraphiteText
import Testing

/// The Symbol font's codes, drawn from a face that has its characters by
/// their Unicode values.
@Suite struct SymbolFontTests {

    /// Has the characters it is made with, each as wide as its place among
    /// them.
    private final class Face: FontFace {
        let familyName: String
        let characters: [Unicode.Scalar]
        init(_ familyName: String, _ characters: [Unicode.Scalar]) { (self.familyName, self.characters) = (familyName, characters) }
        func metrics(size: Int) -> FontMetrics { FontMetrics(ascent: 9, descent: 3, widMax: 9, leading: 1) }
        func glyph(for character: Unicode.Scalar, size: Int) -> GlyphImage? {
            characters.firstIndex(of: character).map { .blank(advance: $0 + 1) }
        }
    }

    @Test func codesAreTheFontsOwn() {
        #expect(SymbolEncoding.character(of: 0x71) == "θ")
        #expect(SymbolEncoding.character(of: 0x70) == "π")
        #expect(SymbolEncoding.character(of: 0x31) == "1")
        #expect(SymbolEncoding.character(of: 0xA3) == "≤")
        #expect(SymbolEncoding.character(of: 0xB3) == "≥")
        #expect(SymbolEncoding.character(of: 0xA5) == "∞")
        #expect(SymbolEncoding.character(of: 0xD6) == "√")
        #expect(SymbolEncoding.character(of: 0xE5) == "∑")
        #expect(SymbolEncoding.character(of: 0xF2) == "∫")
        #expect(SymbolEncoding.character(of: 0xF0) == nil)
        #expect(SymbolEncoding.character(of: 0x80) == nil)
    }

    @Test func aCodeDrawsItsCharacter() {
        let found = Face("Symbol", ["π", "q", "θ"])
        let registry = FontRegistry(lookUp: { $0 == "Symbol" ? found : nil })
        let port = Port(portRect: Rect(top: 0, left: 0, bottom: 20, right: 20))
        port.text.font = 23
        // 'q' is the third, theta, and no q.
        #expect(port.textWidth(macRoman: Array("q".utf8), fonts: registry) == 3)
        #expect(port.textWidth(macRoman: Array("pq".utf8), fonts: registry) == 4)
        #expect(registry.face(named: "Symbol").glyph(for: "θ", size: 12)?.advance == 3)
    }

    @Test func aSubstitutesOwnTextStaysItsOwn() {
        let serif = Face("Times New Roman", ["q", "θ"])
        let registry = FontRegistry(lookUp: { $0 == "Times New Roman" ? serif : nil })
        #expect(registry.face(named: "Times New Roman").glyph(for: "q", size: 12)?.advance == 1)
        #expect(registry.face(named: "Symbol").glyph(for: "q", size: 12)?.advance == 2)
        #expect(registry.face(named: "Times New Roman").glyph(for: "q", size: 12)?.advance == 1)
    }

    @Test func aProgramsOwnSymbolKeepsItsCodes() {
        let own = Face("Symbol", ["q"])
        let registry = FontRegistry(lookUp: { _ in Issue.record("looked for"); return nil })
        registry.register(own)
        #expect(registry.face(family: 23) === own)
        // And so does one found whose characters are by code.
        let coded = FontRegistry(lookUp: { $0 == "Symbol" ? own : nil })
        #expect(coded.face(family: 23).glyph(for: "q", size: 12)?.advance == 1)
    }
}
