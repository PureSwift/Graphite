// A four-character code as the string a uniform type identifier's OSType
// tag holds, the way UTCreateStringForOSType and UTGetOSTypeFromString go
// between the two. FourCharCodeStringsTests records what they answer on
// macOS 27.0.1: four MacRoman characters, zero bytes included, for any code
// but zero, whose string is empty; and back, the first four UTF-16 units of
// a string, padded with zero bytes, or zero when one has no MacRoman byte.

extension FourCharCode {

    /// The code's four characters, or no characters for a code of zero.
    public var tagString: String {
        rawValue == 0 ? "" : string
    }

    /// The code of a string's first four UTF-16 units, with zero bytes after
    /// a shorter string; zero when one of them isn't a MacRoman character.
    public init(tagString: String) {
        let first = String(decoding: Array(tagString.utf16.prefix(4)), as: UTF16.self)
        guard let bytes = MacRoman.encode(first), bytes.count <= 4 else {
            self.init(rawValue: 0)
            return
        }
        self.init(rawValue: (0..<4).reduce(0) { $0 << 8 | UInt32($1 < bytes.count ? bytes[$1] : 0) })
    }
}
