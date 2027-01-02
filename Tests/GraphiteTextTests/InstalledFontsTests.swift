import Foundation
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

    /// A copy of an installed font's file in a new folder, which is removed afterwards.
    private func withCopiedFont(_ body: (_ folder: String, _ file: String, _ faces: Int) throws -> Void) throws {
        let source = try #require(Self.fonts.catalog.members.first { $0.font.path.lowercased().hasSuffix(".ttf") }).font.path
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("InstalledFontsTests-\(UUID().uuidString)").path
        try FileManager.default.createDirectory(atPath: folder + "/Inner", withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(atPath: folder) }
        let file = folder + "/Inner/Copied.ttf"
        try FileManager.default.copyItem(atPath: source, toPath: file)
        try Data("not a font".utf8).write(to: URL(fileURLWithPath: folder + "/Notes.ttf"))
        try body(folder, file, Self.fonts.catalog.members.filter { $0.font.path == source }.count)
    }

    @Test(.enabled(if: Self.hasFont)) func anActivatedFileAddsItsFontsAfterTheOthers() throws {
        try withCopiedFont { _, file, faces in
            let fonts = InstalledFonts()
            let before = fonts.catalog.members.count
            #expect(fonts.generation == 1 && fonts.generation(of: 1) == 1)
            #expect(fonts.activate(path: file))
            #expect(fonts.generation == 2)
            let members = fonts.catalog.members
            #expect(members.count == before + faces)
            let added = try #require(members.last).font
            #expect(added.path == file)
            let number = fonts.reference(added)
            #expect(number == UInt32(members.count) && fonts.entry(number) == added)
            #expect(fonts.generation(of: number) == 2 && fonts.generation(of: 1) == 1)
            #expect(fonts.face(number) != nil)
            // The fonts there were keep their numbers.
            #expect(fonts.reference(members[0].font) == 1)
            // A file is activated once.
            #expect(!fonts.activate(path: file) && fonts.generation == 2)
        }
    }

    @Test(.enabled(if: Self.hasFont)) func aDeactivatedFontsNumberIsNoFontsUntilItIsActivatedAgain() throws {
        try withCopiedFont { _, file, _ in
            let fonts = InstalledFonts()
            #expect(fonts.activate(path: file))
            let added = try #require(fonts.catalog.members.last).font
            let number = fonts.reference(added), before = fonts.catalog.members.count
            #expect(fonts.deactivate(path: file))
            #expect(fonts.generation == 3)
            #expect(fonts.catalog.members.count < before)
            #expect(fonts.entry(number) == nil && fonts.reference(added) == 0 && fonts.face(number) == nil)
            #expect(fonts.generation(of: number) == nil)
            #expect(!fonts.deactivate(path: file) && fonts.generation == 3)
            #expect(fonts.activate(path: file))
            #expect(fonts.reference(added) == number && fonts.generation(of: number) == 4)
        }
    }

    @Test(.enabled(if: Self.hasFont)) func aFolderActivatesTheFontFilesInIt() throws {
        try withCopiedFont { folder, file, faces in
            let fonts = InstalledFonts()
            let before = fonts.catalog.members.count
            #expect(fonts.activate(path: folder))
            // The file that isn't a font adds nothing.
            #expect(fonts.catalog.members.count == before + faces)
            #expect(fonts.catalog.members.last?.font.path == file)
            #expect(fonts.deactivate(path: folder))
            #expect(fonts.catalog.members.count == before)
        }
    }

    @Test(.enabled(if: Self.hasFont)) func onlyActivatedFontsAreDeactivated() throws {
        let fonts = InstalledFonts()
        let installed = try #require(fonts.catalog.members.first).font.path
        #expect(!fonts.activate(path: installed))
        #expect(!fonts.deactivate(path: installed))
        #expect(!fonts.activate(path: "/no/such/font/file") && !fonts.deactivate(path: "/no/such/font/file"))
        #expect(fonts.generation == 1 && fonts.entry(1) != nil)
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
