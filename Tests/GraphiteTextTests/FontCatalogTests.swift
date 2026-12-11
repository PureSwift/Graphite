import Testing
import GraphiteCore
import GraphiteText

@Suite struct FontCatalogTests {

    /// A face with a name and nothing to draw.
    final class Face: FontFace {
        let familyName: String
        init(_ familyName: String) { self.familyName = familyName }
        func metrics(size: Int) -> FontMetrics { FontMetrics(ascent: 1, descent: 1, widMax: 1, leading: 0) }
        func glyph(for character: Unicode.Scalar, size: Int) -> GlyphImage? { nil }
    }

    typealias Member = FontCatalog<Int>.Member

    /// Times with four fonts, one of them a second plain one; a family the
    /// host numbers; and Helvetica drawn in a family of another name.
    private func catalog() -> FontCatalog<Int> {
        let registry = FontRegistry()
        registry.register(Face("Times"))
        registry.register(Face("Arial"), number: 21)
        let members = [
            Member(font: 1, family: "Times", style: []), Member(font: 2, family: "Times", style: .bold),
            Member(font: 3, family: "Times", style: []), Member(font: 4, family: "Times", style: [.bold, .italic]),
            Member(font: 5, family: "Liberation Mono", style: []), Member(font: 6, family: "Arial", style: []),
        ]
        return FontCatalog(members: members, registry: registry,
                           number: { $0.lowercased() == "liberation mono" ? 0x4000 : nil },
                           name: { $0 == 0x4000 ? "Liberation Mono" : nil })
    }

    @Test func aFamilyHasOneFontAStyle() {
        let instances = catalog().instances(of: 20)
        #expect(instances.map(\.font) == [1, 2, 4])
        #expect(instances.map(\.style) == [[], .bold, [.bold, .italic]])
    }

    @Test func theFontOfAStyleIsTheNearest() throws {
        let catalog = catalog()
        let bold = try #require(catalog.instance(of: 20, style: .bold))
        #expect(bold.font == 2)
        #expect(bold.style == .bold)
        // No italic font: the plain one, the style left to QuickDraw.
        let italic = try #require(catalog.instance(of: 20, style: .italic))
        #expect(italic.font == 1)
        #expect(italic.style.isEmpty)
        // Underline is never a font's.
        #expect(catalog.instance(of: 20, style: [.bold, .underline])?.font == 2)
        #expect(catalog.instance(of: 12345, style: []) == nil)
    }

    @Test func aFontIsOfItsClassicFamily() throws {
        let catalog = catalog()
        let bold = try #require(catalog.instance(of: 2))
        #expect(bold.family == 20)
        #expect(bold.style == .bold)
        #expect(catalog.instance(of: 5)?.family == 0x4000)
        // Arial is what Helvetica is drawn in.
        #expect(catalog.instance(of: 6)?.family == 21)
        #expect(catalog.instance(of: 99) == nil)
    }

    @Test func familiesAreTheClassicOnesThenTheRest() {
        let catalog = catalog()
        let families = catalog.families
        #expect(families.contains(20))
        #expect(families.last == 0x4000)
        #expect(Set(families).count == families.count)
        #expect(catalog.isFamily(20))
        #expect(catalog.isFamily(0x4000))
        #expect(!catalog.isFamily(12345))
        #expect(catalog.number(ofFamilyNamed: "times") == 20)
        #expect(catalog.number(ofFamilyNamed: "Liberation Mono") == 0x4000)
        #expect(catalog.number(ofFamilyNamed: "No Such Font") == nil)
        #expect(catalog.installedFamily(21) == "Arial")
    }

    @Test func aStyleNameSaysBoldAndItalic() {
        #expect(TextStyle(styleName: "Regular").isEmpty)
        #expect(TextStyle(styleName: "Bold Oblique") == [.bold, .italic])
        #expect(TextStyle(styleName: "Black") == .bold)
        #expect(TextStyle(styleName: "Italic") == .italic)
    }

    @Test func anIteratorGoesOnSayingItIsDone() {
        var iterator = FontIterator([20, 21])
        #expect(iterator.next() == 20)
        #expect(iterator.next() == 21)
        #expect(iterator.next() == nil)
        #expect(iterator.next() == nil)
        iterator.reset(to: [3])
        #expect(iterator.next() == 3)
        #expect(iterator.next() == nil)
    }
}
