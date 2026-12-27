// The fonts of the machine as the Font Manager gives them to programs: the
// registry QuickDraw draws from, the catalog of families and fonts, and an
// FMFont, a number, for each font file's face.

import Synchronization
import GraphiteCore

public final class InstalledFonts: Sendable {

    /// The machine's fonts, for the whole process.
    public static let shared = InstalledFonts()

    /// The families, by number. The system font is the built-in one, as the
    /// controls and menus drawn here have it; the others are looked for among
    /// the fonts installed when text is drawn in them.
    public let registry: FontRegistry

    private let finder: FontFinder

    private struct State {
        var catalog: FontCatalog<FontFinder.Entry>?
        var fonts: [FontFinder.Entry: UInt32] = [:]
        var faces: [UInt32: InstalledFontFace] = [:]
    }

    private let state = Mutex(State())

    public init(finder: FontFinder = FontFinder()) {
        self.finder = finder
        registry = FontRegistry(lookUp: finder.lookUp, style: { finder.face(family: $0, style: $1) })
        registry.register(SystemFont.shared, number: FontRegistry.systemFont)
    }

    /// The fonts installed, by family, each family with a number.
    public var catalog: FontCatalog<FontFinder.Entry> {
        if let known = state.withLock({ $0.catalog }) { return known }
        let found = finder.fonts
        for family in Set(found.map(\.family)).sorted() { registry.number(naming: family) }
        let made = FontCatalog(members: found.map {
            FontCatalog.Member(font: $0, family: $0.family, style: TextStyle(styleName: $0.style))
        }, registry: registry)
        return state.withLock { state in
            if let known = state.catalog { return known }
            state.catalog = made
            for (index, entry) in found.enumerated() { state.fonts[entry] = UInt32(index + 1) }
            return made
        }
    }

    // MARK: Fonts

    /// A font file's FMFont: from 1, 0 being no font.
    public func reference(_ entry: FontFinder.Entry) -> UInt32 {
        _ = catalog
        return state.withLock { $0.fonts[entry] ?? 0 }
    }

    /// The font file an FMFont is of; nil for a number that is none.
    public func entry(_ font: UInt32) -> FontFinder.Entry? {
        let members = catalog.members
        return font > 0 && font <= UInt32(members.count) ? members[Int(font) - 1].font : nil
    }

    /// An FMFont's face, for its tables; nil for no font, or a file that
    /// isn't one any more.
    public func face(_ font: UInt32) -> InstalledFontFace? {
        if let known = state.withLock({ $0.faces[font] }) { return known }
        guard let entry = entry(font), let face = try? InstalledFontFace(path: entry.path, index: entry.index) else { return nil }
        state.withLock { $0.faces[font] = face }
        return face
    }

    // MARK: Tables

    /// FMGetFontTableDirectory: the font's directory as its file has it.
    public func tableDirectory(_ font: UInt32) -> [UInt8]? { face(font)?.tableDirectory }

    /// FMGetFontFormat's answer.
    public func format(_ font: UInt32) -> FourCharCode? {
        tableDirectory(font).map { FontManager.format(scalerType: FourCharCode(SfntBytes(bytes: $0).u32(0) ?? 0)) }
    }
}
