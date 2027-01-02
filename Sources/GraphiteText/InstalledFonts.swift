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
        /// Every font that has had a number, and the fonts by their numbers.
        /// A font keeps its number while the process runs, also when it is
        /// deactivated and activated again.
        var fonts: [FontFinder.Entry: UInt32] = [:]
        var entries: [UInt32: FontFinder.Entry] = [:]
        /// The numbers of the fonts there are now.
        var active: Set<UInt32> = []
        var faces: [UInt32: InstalledFontFace] = [:]
        var generation: UInt32 = 1
        /// The generation each font came in, which is its own.
        var arrived: [UInt32: UInt32] = [:]
    }

    private let state = Mutex(State())

    public init(finder: FontFinder = FontFinder()) {
        self.finder = finder
        registry = FontRegistry(lookUp: finder.lookUp, style: { finder.face(family: $0, style: $1) })
        registry.register(SystemFont.shared, number: FontRegistry.systemFont)
    }

    /// The fonts installed, by family, each family with a number.
    public var catalog: FontCatalog<FontFinder.Entry> {
        while true {
            let (known, generation) = state.withLock { ($0.catalog, $0.generation) }
            if let known { return known }
            let found = finder.fonts
            for family in Set(found.map(\.family)).sorted() { registry.number(naming: family) }
            let made = FontCatalog(members: found.map {
                FontCatalog.Member(font: $0, family: $0.family, style: TextStyle(styleName: $0.style))
            }, registry: registry)
            let stored: FontCatalog<FontFinder.Entry>? = state.withLock { state in
                if let known = state.catalog { return known }
                // Fonts came or went while these were read: read them again.
                guard state.generation == generation else { return nil }
                state.catalog = made
                let before = state.active
                state.active = []
                for entry in found {
                    let number = state.fonts[entry] ?? UInt32(state.fonts.count + 1)
                    state.fonts[entry] = number
                    state.entries[number] = entry
                    if !before.contains(number) { state.arrived[number] = state.generation }
                    state.active.insert(number)
                }
                return made
            }
            if let stored { return stored }
        }
    }

    // MARK: A program's own fonts

    /// FMGetGeneration: 1 at first, and one more each time fonts are
    /// activated or deactivated.
    public var generation: UInt32 { state.withLock { $0.generation } }

    /// FMActivateFonts: adds a font file's faces, or those of the font
    /// files in a folder, each with a number after every other's. False
    /// for a path that adds none.
    @discardableResult
    public func activate(path: String) -> Bool {
        guard !finder.activate(path: path).isEmpty else { return false }
        state.withLock { state in
            state.catalog = nil
            state.generation &+= 1
        }
        return true
    }

    /// FMDeactivateFonts: takes away the faces activated from a file or a
    /// folder; their numbers are no font's until they are activated again.
    /// False for a path none was activated from. Text already drawn in a
    /// family may keep its face.
    @discardableResult
    public func deactivate(path: String) -> Bool {
        let removed = finder.deactivate(path: path)
        guard !removed.isEmpty else { return false }
        state.withLock { state in
            state.catalog = nil
            state.generation &+= 1
            for entry in removed { if let number = state.fonts[entry] { state.faces[number] = nil } }
        }
        return true
    }

    /// FMGetFontGeneration: the generation a font came in, the last time it
    /// did; nil for a number that is no font's.
    public func generation(of font: UInt32) -> UInt32? {
        _ = catalog
        return state.withLock { $0.active.contains(font) ? $0.arrived[font] : nil }
    }

    // MARK: Fonts

    /// A font file's FMFont: from 1, 0 being no font.
    public func reference(_ entry: FontFinder.Entry) -> UInt32 {
        _ = catalog
        return state.withLock { state in state.fonts[entry].flatMap { state.active.contains($0) ? $0 : nil } ?? 0 }
    }

    /// The font file an FMFont is of; nil for a number that is none.
    public func entry(_ font: UInt32) -> FontFinder.Entry? {
        _ = catalog
        return state.withLock { $0.active.contains(font) ? $0.entries[font] : nil }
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
