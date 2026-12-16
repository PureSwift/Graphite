// User data ('udta'): items by type, kept as atoms. Those whose types start
// with '©' hold text in one or more languages, each with its length and a
// language code before it.

import struct Foundation.Data
import GraphiteCore

public struct MovieText: Hashable, Sendable {
    public var language: UInt16
    /// The bytes in the language's script, MacRoman for the Macintosh language codes.
    public var bytes: Data

    public init(language: UInt16 = 0, bytes: Data) {
        self.language = language
        self.bytes = bytes
    }
}

public extension Atom {

    /// A '©' item's strings.
    var movieTexts: [MovieText] {
        var reader = BigEndianReader(data)
        var texts: [MovieText] = []
        while reader.remaining >= 4, let length = try? reader.read(UInt16.self),
              let language = try? reader.read(UInt16.self), let bytes = try? reader.readBytes(Int(length)) {
            texts.append(MovieText(language: language, bytes: bytes))
        }
        return texts
    }

    /// A '©' item of strings, each cut to the 65,535 bytes its length can say.
    init(_ type: FourCharCode, texts: [MovieText]) {
        var writer = BigEndianWriter()
        for text in texts {
            let bytes = text.bytes.prefix(Int(UInt16.max))
            writer.write(UInt16(bytes.count))
            writer.write(text.language)
            writer.write(bytes: bytes)
        }
        self.init(type, data: Data(writer.bytes))
    }
}
