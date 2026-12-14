// A font's 'name' table: its names (family, style, full name, PostScript
// name...) as records of a name code, a platform, a script (the platform's
// encoding) and a language, which ATSUI lists and searches
// (ATSUCountFontNames, ATSUGetIndFontName, ATSUFindFontName,
// ATSUFindFontFromName).

import GraphiteCore

public struct FontNames: Hashable, Sendable {

    /// kFontNoNameCode, kFontNoPlatformCode, kFontNoScriptCode and
    /// kFontNoLanguageCode: any.
    public static var any: UInt32 { 0xFFFF_FFFF }

    public struct Record: Hashable, Sendable {
        /// kFontCopyrightName 0, kFontFamilyName 1, kFontStyleName 2,
        /// kFontUniqueName 3, kFontFullName 4, kFontVersionName 5,
        /// kFontPostscriptName 6...
        public var code: UInt16
        /// kFontUnicodePlatform 0, kFontMacintoshPlatform 1,
        /// kFontMicrosoftPlatform 3.
        public var platform: UInt16
        public var script: UInt16
        public var language: UInt16
        /// The name's bytes, in its platform's encoding.
        public var bytes: [UInt8]

        public init(code: UInt16, platform: UInt16, script: UInt16, language: UInt16, bytes: [UInt8]) {
            self.code = code
            self.platform = platform
            self.script = script
            self.language = language
            self.bytes = bytes
        }

        /// The name as text: UTF-16 for the Unicode and Microsoft
        /// platforms, Mac Roman (its ASCII) for the Macintosh one.
        public var text: String {
            if platform == 1 {
                return String(decoding: bytes.map { $0 < 0x80 ? $0 : UInt8(ascii: "?") }, as: UTF8.self)
            }
            let units = stride(from: 0, to: bytes.count - 1, by: 2).map { UInt16(bytes[$0]) << 8 | UInt16(bytes[$0 + 1]) }
            return String(decoding: units, as: UTF16.self)
        }

        func matches(code: UInt32, platform: UInt32, script: UInt32, language: UInt32) -> Bool {
            (code == FontNames.any || UInt32(self.code) == code)
                && (platform == FontNames.any || UInt32(self.platform) == platform)
                && (script == FontNames.any || UInt32(self.script) == script)
                && (language == FontNames.any || UInt32(self.language) == language)
        }
    }

    /// The records in the table's order.
    public let records: [Record]

    public init(records: [Record]) {
        self.records = records
    }

    /// A 'name' table's records; none for a table that isn't one.
    public init(table: [UInt8]) {
        func u16(_ offset: Int) -> UInt16? {
            offset >= 0 && offset + 2 <= table.count ? UInt16(table[offset]) << 8 | UInt16(table[offset + 1]) : nil
        }
        guard let count = u16(2), let storage = u16(4) else {
            records = []
            return
        }
        records = (0 ..< Int(count)).compactMap { index in
            let at = 6 + index * 12
            guard let platform = u16(at), let script = u16(at + 2), let language = u16(at + 4), let code = u16(at + 6),
                  let length = u16(at + 8), let offset = u16(at + 10) else { return nil }
            let start = Int(storage) + Int(offset), end = start + Int(length)
            guard end <= table.count else { return nil }
            return Record(code: code, platform: platform, script: script, language: language, bytes: Array(table[start ..< end]))
        }
    }

    /// ATSUFindFontName: the first record that matches, and its index; any
    /// of the four may be `any`.
    public func find(code: UInt32, platform: UInt32 = any, script: UInt32 = any, language: UInt32 = any) -> (index: Int, record: Record)? {
        records.enumerated().first { $0.element.matches(code: code, platform: platform, script: script, language: language) }
            .map { ($0.offset, $0.element) }
    }

    /// Whether a name matches one of the records: the same bytes, or the
    /// same text, case aside.
    public func contains(_ name: [UInt8], code: UInt32, platform: UInt32 = any, script: UInt32 = any, language: UInt32 = any) -> Bool {
        let text = String(decoding: name, as: UTF8.self).lowercased()
        return records.contains { record in
            record.matches(code: code, platform: platform, script: script, language: language)
                && (record.bytes == name || record.text.lowercased() == text)
        }
    }
}
