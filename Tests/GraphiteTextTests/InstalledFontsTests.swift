import Testing
import GraphiteCore
import GraphiteText

@Suite struct InstalledFontsTests {

    static let fonts = InstalledFonts()
    static let hasFont = !fonts.catalog.members.isEmpty

    @Test func theSystemFontIsTheBuiltInOne() {
        let fonts = InstalledFonts()
        #expect(fonts.registry.face(family: 0) === SystemFont.shared)
        #expect(fonts.registry.name(of: 0) == "Chicago")
        #expect(fonts.entry(0) == nil)
        #expect(fonts.face(0) == nil)
        #expect(fonts.format(0) == nil)
        #expect(fonts.entry(.max) == nil)
    }

    @Test(.enabled(if: Self.hasFont)) func everyFontHasANumberAndAFamily() throws {
        let catalog = Self.fonts.catalog
        for member in catalog.members.prefix(200) {
            let reference = Self.fonts.reference(member.font)
            #expect(reference > 0)
            #expect(Self.fonts.entry(reference) == member.font)
            let family = try #require(catalog.number(ofFamilyNamed: member.family))
            #expect(catalog.isFamily(family))
            #expect(catalog.instance(of: member.font)?.family == family)
        }
    }

    @Test(.enabled(if: Self.hasFont)) func givesAFontsTables() throws {
        let member = try #require(Self.fonts.catalog.members.first { $0.font.path.hasSuffix(".ttf") })
        let font = Self.fonts.reference(member.font)
        #expect(Self.fonts.format(font) == "true")
        let directory = try #require(Self.fonts.tableDirectory(font))
        #expect(directory.count == 12 + 16 * (Int(directory[4]) << 8 | Int(directory[5])))
        #expect(Self.fonts.face(font)?.table("head")?.count == 54)
    }

    @Test func aFamilyGivenANumberKeepsIt() {
        let registry = FontRegistry()
        let number = registry.number(naming: "Test Sans")
        #expect(registry.number(naming: "TEST SANS") == number)
        #expect(registry.name(of: number) == "Test Sans")
        #expect(registry.number(naming: "geneva") == 3)
    }

    @Test func boldIsLookedForBeforeItIsMadeFromThePlainFace() {
        let plain = SystemFont.shared
        final class Bold: FontFace {
            let familyName = "Test Sans"
            func hasStyle(_ style: TextStyle) -> Bool { style == .bold }
            func metrics(size: Int) -> FontMetrics { FontMetrics(ascent: 1, descent: 1, widMax: 1, leading: 0) }
            func glyph(for character: Unicode.Scalar, size: Int) -> GlyphImage? { nil }
        }
        let bold = Bold()
        let registry = FontRegistry(lookUp: { _ in plain }, style: { $0 == "Test Sans" && $1 == .bold ? bold : nil })
        #expect(registry.face(named: "Test Sans") === plain)
        #expect(registry.face(named: "Test Sans", style: .bold) === bold)
        #expect(registry.face(named: "Test Sans", style: .italic) === plain)
        #expect(registry.face(named: "Test Sans", style: [.bold, .underline]) === plain)
    }
}
