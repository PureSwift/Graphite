import GraphiteCore

/// The plain text flavors a pasteboard can give in place of one another:
/// the same characters in another encoding. Which flavors stand in for
/// which is this library's choice; Apple's pasteboard documentation only
/// says that a flavor may be offered by translation from another.
enum TextFlavor: CaseIterable {
    /// Listed in the order a text to translate from is looked for.
    case utf16, utf8, utf16External, macRoman

    var identifier: String {
        switch self {
        case .utf16: "public.utf16-plain-text"
        case .utf8: "public.utf8-plain-text"
        case .utf16External: "public.utf16-external-plain-text"
        case .macRoman: "com.apple.traditional-mac-plain-text"
        }
    }

    init?(identifier: String) {
        guard let found = TextFlavor.allCases.first(where: { $0.identifier == identifier }) else { return nil }
        self = found
    }

    private static let littleEndian = UInt16(1).littleEndian == 1

    /// UTF-16 units from bytes. A byte order mark settles the order and is
    /// left out; without one the order is the one given.
    private static func units(_ bytes: [UInt8], littleEndian: Bool) -> [UInt16] {
        var little = littleEndian, start = 0
        if bytes.count >= 2 {
            if bytes[0] == 0xFF, bytes[1] == 0xFE { little = true; start = 2 }
            if bytes[0] == 0xFE, bytes[1] == 0xFF { little = false; start = 2 }
        }
        return stride(from: start, to: bytes.count - 1, by: 2).map {
            little ? UInt16(bytes[$0]) | UInt16(bytes[$0 + 1]) << 8 : UInt16(bytes[$0]) << 8 | UInt16(bytes[$0 + 1])
        }
    }

    private static func bytes(_ units: some Sequence<UInt16>, littleEndian: Bool) -> [UInt8] {
        units.flatMap { littleEndian ? [UInt8($0 & 0xFF), UInt8($0 >> 8)] : [UInt8($0 >> 8), UInt8($0 & 0xFF)] }
    }

    /// The text of a flavor's bytes.
    func text(_ bytes: [UInt8]) -> String {
        switch self {
        case .utf16: String(decoding: TextFlavor.units(bytes, littleEndian: TextFlavor.littleEndian), as: UTF16.self)
        case .utf16External: String(decoding: TextFlavor.units(bytes, littleEndian: false), as: UTF16.self)
        case .utf8: String(decoding: bytes, as: UTF8.self)
        case .macRoman: MacRoman.decode(bytes)
        }
    }

    /// A text as the flavor's bytes: UTF-16 in the processor's order with
    /// no mark, the external form with a mark and the high byte first, and
    /// in MacRoman a question mark for a character it doesn't have.
    func bytes(_ text: String) -> [UInt8] {
        switch self {
        case .utf16: TextFlavor.bytes(text.utf16, littleEndian: TextFlavor.littleEndian)
        case .utf16External: [0xFE, 0xFF] + TextFlavor.bytes(text.utf16, littleEndian: false)
        case .utf8: Array(text.utf8)
        case .macRoman: text.map { MacRoman.byte($0) ?? 0x3F }
        }
    }
}
