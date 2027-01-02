/// The identifiers of types made up for a tag: "dyn." and a letter, then the tag and what the type conforms
/// to, as text five bits a character.
///
/// QUIRK: the format is not documented, but programs store these identifiers and exchange them with others.
/// It was read from the identifiers UTType returns on macOS 27 for chosen tags and types. The text is
/// `?0=<types>:<class>=<tags>`, with a comma between values and a backslash before `:`, `=`, `,` and `\`
/// in them. Common types and classes are written as a number. `dynamicIdentifiersMatchTheSystem` pins it.
enum UniformTypeDynamicIdentifier {
    static let prefix = "dyn."
    private static let alphabet = Array("abcdefghkmnpqrstuvwxyz0123456789".utf8)
    private static let conformance = "?0"

    /// What stands for a class or type in the text, by number in hexadecimal.
    private static let abbreviations = [
        "1": UniformTypeTagClass.filenameExtension, "2": UniformTypeTagClass.osType, "3": UniformTypeTagClass.mimeType, "4": UniformTypeTagClass.pasteboardType,
        "5": "public.url-scheme", "6": "public.data", "7": "public.text", "8": "public.plain-text", "9": "public.utf16-plain-text",
        "B": "public.image", "C": "public.video", "D": "public.audio", "E": "public.directory", "F": "public.folder",
        "10": "com.apple.package", "11": "public.url", "12": "public.utf16-external-plain-text", "13": "public.content",
        "14": "com.apple.device-model-code",
    ]
    private static let numbers = Dictionary(uniqueKeysWithValues: abbreviations.map { ($1, $0) })

    static func identifier(tag: String, tagClass: String, conformingTo type: String?) -> String {
        var text = type.map { "\(conformance)=\(escaped(numbers[$0.lowercased()] ?? $0)):" } ?? ""
        text += "\(numbers[tagClass] ?? escaped(tagClass))=\(escaped(tag))"
        return prefix + "a" + encode(text)
    }

    /// The type an identifier stands for. One that doesn't hold a tag is still a dynamic type, about which nothing is known.
    static func record(_ identifier: String) -> UniformType? {
        guard identifier.utf8.count > prefix.utf8.count, identifier.lowercased().hasPrefix(prefix) else { return nil }
        var record = UniformType(identifier: identifier, isDynamic: true, isDeclared: false)
        guard identifier.hasPrefix(prefix + "a"), let text = decode(identifier.utf8.dropFirst(prefix.utf8.count + 1)) else { return record }
        for part in split(text, at: ":") {
            let pieces = split(part, at: "=")
            guard pieces.count == 2 else { continue }
            let key = unescaped(pieces[0]), values = split(pieces[1], at: ",").map(unescaped)
            if key == conformance {
                record.conformsTo = values.map { abbreviations[$0] ?? $0 }
            } else {
                record.tags[abbreviations[key] ?? key] = values
            }
        }
        return record
    }

    // MARK: Text

    private static func escaped(_ value: String) -> String {
        value.reduce(into: "") { result, character in
            if ":=,\\".contains(character) { result.append("\\") }
            result.append(character)
        }
    }

    private static func unescaped(_ value: String) -> String {
        var result = "", isEscaped = false
        for character in value {
            if character == "\\", !isEscaped { isEscaped = true; continue }
            result.append(character)
            isEscaped = false
        }
        return result
    }

    /// The parts between separators that have no backslash before them, still escaped.
    private static func split(_ text: String, at separator: Character) -> [String] {
        var parts = [""], isEscaped = false
        for character in text {
            if character == separator, !isEscaped {
                parts.append("")
                continue
            }
            parts[parts.count - 1].append(character)
            isEscaped = character == "\\" && !isEscaped
        }
        return parts
    }

    // MARK: Five bits a character

    private static func encode(_ text: String) -> String {
        var output: [UInt8] = [], buffer = 0, bits = 0
        for byte in text.utf8 {
            buffer = (buffer << 8 | Int(byte)) & 0xFFFF
            bits += 8
            while bits >= 5 {
                bits -= 5
                output.append(alphabet[buffer >> bits & 31])
            }
        }
        if bits > 0 { output.append(alphabet[buffer << (5 - bits) & 31]) }
        return String(decoding: output, as: UTF8.self)
    }

    private static func decode(_ code: Substring.UTF8View) -> String? { decode(Array(code)) }

    private static func decode(_ code: [UInt8]) -> String? {
        var output: [UInt8] = [], buffer = 0, bits = 0
        for character in code {
            guard let value = alphabet.firstIndex(of: character) else { return nil }
            buffer = (buffer << 5 | value) & 0xFFFF
            bits += 5
            if bits >= 8 {
                bits -= 8
                output.append(UInt8(truncatingIfNeeded: buffer >> bits))
            }
        }
        return String(validating: output, as: UTF8.self)
    }
}
