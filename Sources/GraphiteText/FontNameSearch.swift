// Fonts by the names in their own 'name' tables, as ATSUI finds them
// (ATSUFindFontFromName).

import GraphiteCore

public extension InstalledFonts {

    /// The names an installed font has; nil for a number that is none.
    func names(_ font: UInt32) -> FontNames? {
        guard let face = face(font) else { return nil }
        return FontNames(table: face.table("name") ?? [])
    }

    /// The font until a style has one: Lucida Grande, or the first installed
    /// one without it; nil on a machine without fonts.
    var defaultFont: UInt32? {
        let catalog = catalog
        if let family = catalog.number(ofFamilyNamed: "Lucida Grande"), let found = catalog.instance(of: family, style: []) {
            return reference(found.font)
        }
        return catalog.members.first.map { reference($0.font) }
    }

    /// The font that has a name. Only the fonts whose family starts the name
    /// have their tables read, so that looking one up doesn't open them all.
    func font(named name: [UInt8], code: UInt32, platform: UInt32 = FontNames.any, script: UInt32 = FontNames.any,
              language: UInt32 = FontNames.any) -> UInt32? {
        let isUnicode = platform == 0 || platform == 3
        let text = isUnicode ? Self.utf16(name) : MacRoman.decode(name)
        let squeezed = Self.squeezed(text)
        guard !squeezed.isEmpty else { return nil }
        for member in catalog.members where squeezed.hasPrefix(Self.squeezed(member.family)) {
            let font = reference(member.font)
            if names(font)?.contains(name, code: code, platform: platform, script: script, language: language) == true { return font }
        }
        return nil
    }

    private static func utf16(_ bytes: [UInt8]) -> String {
        String(decoding: stride(from: 0, to: bytes.count - 1, by: 2).map { UInt16(bytes[$0]) << 8 | UInt16(bytes[$0 + 1]) }, as: UTF16.self)
    }

    /// Without case, spaces and hyphens, which a PostScript name has otherwise.
    private static func squeezed(_ name: String) -> String { String(name.lowercased().filter { $0 != " " && $0 != "-" }) }
}
