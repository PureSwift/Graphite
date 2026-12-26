// How a control's text is drawn: a ControlFontStyleRec's fields, of which
// its flags say which count. One of the theme's fonts, named by a "meta
// font" number or a ThemeFontID, brings its own size and face; without a
// font the text is in the system font. Colors are only static text's.

import GraphiteCore
import Graphite2D
import GraphiteAppearance
import GraphiteText

/// The font, size, face, mode, alignment and colors of a control's text.
public struct ControlFontStyle: Hashable, Sendable {

    /// Which of the fields count: kControlUseFontMask and the others.
    public struct Flags: OptionSet, Hashable, Sendable {
        public var rawValue: UInt16
        public init(rawValue: UInt16) { self.rawValue = rawValue }

        public static let font = Flags(rawValue: 0x0001)
        public static let face = Flags(rawValue: 0x0002)
        public static let size = Flags(rawValue: 0x0004)
        public static let foreColor = Flags(rawValue: 0x0008)
        public static let backColor = Flags(rawValue: 0x0010)
        public static let mode = Flags(rawValue: 0x0020)
        public static let justification = Flags(rawValue: 0x0040)
        /// The font is a ThemeFontID.
        public static let themeFont = Flags(rawValue: 0x0080)
        /// The size is added to the font's.
        public static let addsSize = Flags(rawValue: 0x0100)
        /// A meta font takes the other fields too.
        public static let addsToMetaFont = Flags(rawValue: 0x0200)
    }

    public var flags: Flags
    /// A font family, a meta font (below zero) or a ThemeFontID.
    public var font: Int16
    public var size: Int16
    /// QuickDraw's style bits.
    public var face: UInt8
    public var mode: Int16
    public var justification: Int16
    public var foreColor: RGBColor
    public var backColor: RGBColor

    /// No flags: the system font.
    public init(flags: Flags = [], font: Int16 = 0, size: Int16 = 0, face: UInt8 = 0, mode: Int16 = 0, justification: Int16 = 0,
                foreColor: RGBColor = .black, backColor: RGBColor = .white) {
        self.flags = flags
        self.font = font
        self.size = size
        self.face = face
        self.mode = mode
        self.justification = justification
        self.foreColor = foreColor
        self.backColor = backColor
    }

    /// The size QuickDraw takes a size of 0 to be, which a size is added to.
    private static let defaultSize: Int16 = 12

    /// The theme font the font field names, if it does. Both flags at once
    /// are undefined, though kControlUseAllMask has both; the family wins.
    private var namedFont: ThemeFont? {
        if flags.contains(.font) {
            switch font {
            case -2: return ThemeFont(id: 1)
            case -3: return ThemeFont(id: 2)
            case -4: return ThemeFont(id: 3)
            case -5: return ThemeFont(id: 109)
            default: return nil
            }
        }
        return flags.contains(.themeFont) && font != 0 ? ThemeFont(id: UInt16(bitPattern: font)) : nil
    }

    private var isMetaFont: Bool { flags.contains(.font) ? font < 0 : flags.contains(.themeFont) }

    /// The port's text settings the text is drawn with.
    public var textSettings: TextSettings {
        var settings = TextSettings(font: FontRegistry.systemFont, mode: .srcOr)
        if let named = namedFont {
            settings.size = named.size
            settings.face = named.style
        } else if flags.contains(.font), font >= 0 {
            settings.font = font
        }
        if flags.contains(.mode) { settings.mode = TransferMode(rawValue: mode) }
        guard !isMetaFont || flags.contains(.addsToMetaFont) else { return settings }
        if flags.contains(.face) { settings.face = isMetaFont ? settings.face | face : face }
        if flags.contains(.addsSize) {
            settings.size = max((settings.size == 0 ? Self.defaultSize : settings.size) &+ size, 1)
        } else if flags.contains(.size), size >= 0 {
            settings.size = size
        }
        return settings
    }

    /// The side the text's lines are set against; the left when it isn't
    /// given.
    public var alignment: TextEditAlignment {
        flags.contains(.justification) ? TextEditAlignment(rawValue: justification) ?? .flushDefault : .flushDefault
    }
}
