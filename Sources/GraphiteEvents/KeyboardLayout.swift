import GraphiteCore

/// The keyboard layout keys are typed with: the U.S. one, the layout a host's
/// key events arrive in. It answers the Keyboard Layout API's properties
/// (KLGetKeyboardLayoutProperty) and translates keys as KeyTranslate does
/// with its 'KCHR' resource and UCKeyTranslate with its 'uchr' data.
public struct KeyboardLayout: Hashable, Sendable {

    /// KLPropertyTag: what KLGetKeyboardLayoutProperty reads.
    public struct Property: RawRepresentable, Hashable, Sendable {
        public var rawValue: UInt32
        public init(rawValue: UInt32) { self.rawValue = rawValue }
        public static var kchrData: Property { Property(rawValue: 0) }
        public static var uchrData: Property { Property(rawValue: 1) }
        public static var identifier: Property { Property(rawValue: 2) }
        public static var icon: Property { Property(rawValue: 3) }
        public static var localizedName: Property { Property(rawValue: 4) }
        public static var name: Property { Property(rawValue: 5) }
        public static var groupIdentifier: Property { Property(rawValue: 6) }
        public static var kind: Property { Property(rawValue: 7) }
        public static var languageCode: Property { Property(rawValue: 9) }
    }

    /// KLKind: which resources the layout has.
    public enum Kind: Int32, Hashable, Sendable {
        case kchrAndUchr = 0
        case kchr = 1
        case uchr = 2
    }

    /// The U.S. layout.
    public static let us = KeyboardLayout()

    private init() {}

    /// The 'KCHR' resource ID, the layout's identifier: 0, U.S.
    public var identifier: Int32 { 0 }

    /// The layout's name, its localized name too.
    public var name: String { "U.S." }

    /// The script it types: Roman.
    public var groupIdentifier: Int16 { ScriptManager.romanScript }

    /// The language it is for: langEnglish.
    public var languageCode: Int16 { 0 }

    /// It has both kinds of data.
    public var kind: Kind { .kchrAndUchr }

    /// The characters a Mac virtual key code types, plain and with shift;
    /// nil for a key that types none, such as a modifier.
    public func characters(keyCode: UInt16) -> (plain: String, shifted: String)? {
        KeyboardLayout.keys[keyCode]
    }

    /// The characters a key types with the modifiers of an event record's
    /// high byte (UCKeyTranslate's modifierKeyState): shift (0x02) or caps
    /// lock (0x04), which capitalizes letters alone.
    public func translate(keyCode: UInt16, modifiers: UInt32) -> String {
        guard let (plain, shifted) = characters(keyCode: keyCode) else { return "" }
        let shift = modifiers & 0x02 != 0
        let capsLock = modifiers & 0x04 != 0
        if shift { return shifted }
        if capsLock, plain.count == 1, plain.first?.isLetter == true { return shifted }
        return plain
    }

    /// KeyTranslate's answer for a key code whose bits 8 and up are the
    /// modifiers of an event record (shift 0x200, caps lock 0x400): the
    /// character in MacRoman in the low byte, 0 for a key with none. There
    /// are no dead keys, so the high word, a second character, is 0.
    public func keyTranslate(_ keyCode: UInt16) -> UInt32 {
        let text = translate(keyCode: keyCode & 0x7f, modifiers: UInt32(keyCode >> 8))
        guard let character = text.first, let byte = MacRoman.byte(character) else { return 0 }
        return UInt32(byte)
    }

    private static let keys: [UInt16: (plain: String, shifted: String)] = {
        var keys: [UInt16: (plain: String, shifted: String)] = [:]
        let letters: [(UInt16, Character)] = [
            (0x00, "a"), (0x01, "s"), (0x02, "d"), (0x03, "f"), (0x04, "h"), (0x05, "g"), (0x06, "z"), (0x07, "x"),
            (0x08, "c"), (0x09, "v"), (0x0B, "b"), (0x0C, "q"), (0x0D, "w"), (0x0E, "e"), (0x0F, "r"), (0x10, "y"),
            (0x11, "t"), (0x1F, "o"), (0x20, "u"), (0x22, "i"), (0x23, "p"), (0x25, "l"), (0x26, "j"), (0x28, "k"),
            (0x2D, "n"), (0x2E, "m"),
        ]
        for (code, letter) in letters { keys[code] = (String(letter), String(letter).uppercased()) }
        let others: [(UInt16, String, String)] = [
            (0x12, "1", "!"), (0x13, "2", "@"), (0x14, "3", "#"), (0x15, "4", "$"), (0x16, "6", "^"), (0x17, "5", "%"),
            (0x18, "=", "+"), (0x19, "9", "("), (0x1A, "7", "&"), (0x1B, "-", "_"), (0x1C, "8", "*"), (0x1D, "0", ")"),
            (0x1E, "]", "}"), (0x21, "[", "{"), (0x27, "'", "\""), (0x29, ";", ":"), (0x2A, "\\", "|"), (0x2B, ",", "<"),
            (0x2C, "/", "?"), (0x2F, ".", ">"), (0x32, "`", "~"), (0x0A, "§", "±"), (0x31, " ", " "),
            (0x24, "\r", "\r"), (0x30, "\t", "\t"), (0x33, "\u{08}", "\u{08}"), (0x35, "\u{1B}", "\u{1B}"),
            // The keypad.
            (0x41, ".", "."), (0x43, "*", "*"), (0x45, "+", "+"), (0x4B, "/", "/"), (0x4C, "\u{03}", "\u{03}"),
            (0x4E, "-", "-"), (0x51, "=", "="), (0x52, "0", "0"), (0x53, "1", "1"), (0x54, "2", "2"), (0x55, "3", "3"),
            (0x56, "4", "4"), (0x57, "5", "5"), (0x58, "6", "6"), (0x59, "7", "7"), (0x5B, "8", "8"), (0x5C, "9", "9"),
            (0x47, "\u{1B}", "\u{1B}"),
            // Arrows, home, end, the page keys, forward delete and help, as their char codes.
            (0x7B, "\u{1C}", "\u{1C}"), (0x7C, "\u{1D}", "\u{1D}"), (0x7E, "\u{1E}", "\u{1E}"), (0x7D, "\u{1F}", "\u{1F}"),
            (0x73, "\u{01}", "\u{01}"), (0x77, "\u{04}", "\u{04}"), (0x74, "\u{0B}", "\u{0B}"), (0x79, "\u{0C}", "\u{0C}"),
            (0x75, "\u{7F}", "\u{7F}"), (0x72, "\u{05}", "\u{05}"),
        ]
        for (code, plain, shifted) in others { keys[code] = (plain, shifted) }
        // Function keys type kFunctionKeyCharCode.
        for code: UInt16 in [0x7A, 0x78, 0x63, 0x76, 0x60, 0x61, 0x62, 0x64, 0x65, 0x6D, 0x67, 0x6F, 0x69, 0x6B,
                             0x71, 0x6A, 0x40, 0x4F, 0x50] {
            keys[code] = ("\u{10}", "\u{10}")
        }
        return keys
    }()
}
