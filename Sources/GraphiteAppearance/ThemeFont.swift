// The theme's fonts, and the sizes of text in them.

import GraphiteCore

/// One of the theme's fonts, by its ThemeFontID, as GetThemeFont gives it.
public struct ThemeFont: Hashable, Sendable {

    public let id: UInt16
    public let size: Int16
    /// QuickDraw's style: 0 plain, 1 bold.
    public let style: UInt8
    /// Its CTFontUIFontType, for HIThemeGetUIFontType.
    public let uiFontType: UInt32
    /// The height of a line, and how far down it the baseline is.
    public let lineHeight: Int
    public let ascent: Int

    /// Every one of the theme's fonts is in this family.
    public static let family = "Lucida Grande"

    /// What HIThemeGetUIFontType answers for anything else.
    public static let noUIFontType: UInt32 = 0xFFFF_FFFF

    /// nil if it isn't one of the theme's: GetThemeFont answers paramErr.
    public init?(id: UInt16) {
        let size: Int16, style: UInt8, type: UInt32
        switch id {
        case 0: (size, style, type) = (13, 0, 2)      // system
        case 1: (size, style, type) = (11, 0, 4)      // small system
        case 2: (size, style, type) = (11, 1, 5)      // small emphasized system
        case 3: (size, style, type) = (12, 0, 8)      // application (views)
        case 4: (size, style, type) = (13, 1, 3)      // emphasized system
        case 5: (size, style, type) = (13, 0, 9)      // application
        case 6: (size, style, type) = (10, 0, 10)     // label
        case 7: (size, style, type) = (9, 0, 19)      // menu bar extras' titles
        case 8: (size, style, type) = (9, 1, 20)
        case 100: (size, style, type) = (14, 0, 11)   // menu title
        case 101: (size, style, type) = (14, 0, 12)   // menu item
        case 102: (size, style, type) = (14, 0, 13)   // menu item mark
        case 103: (size, style, type) = (14, 0, 14)   // menu item command key
        case 104: (size, style, type) = (13, 0, 15)   // window title
        case 105: (size, style, type) = (13, 0, 16)   // push button
        case 106: (size, style, type) = (11, 0, 17)   // utility window title
        case 107: (size, style, type) = (13, 1, 18)   // alert header
        case 108: (size, style, type) = (11, 0, 21)   // toolbar
        case 109: (size, style, type) = (9, 0, 6)     // mini system
        default: return nil
        }
        self.id = id
        self.size = size
        self.style = style
        uiFontType = type
        (lineHeight, ascent) = switch size {
        case 9: (11, 9)
        case 10: (12, 10)
        case 11: (13, 11)
        case 12: (15, 12)
        case 13: (16, 13)
        default: (17, 14)
        }
    }
}

/// GetThemeTextDimensions and TruncateThemeText, over whatever measures the
/// text.
public enum ThemeText {

    /// Text's lines: broken at returns and line feeds and, with a width, at
    /// spaces. Empty text has none.
    public static func lines(_ text: String, width: Double? = nil, measure: (String) -> Double) -> [String] {
        guard !text.isEmpty else { return [] }
        var lines: [String] = []
        for paragraph in text.split(omittingEmptySubsequences: false, whereSeparator: \.isNewline) {
            guard let width else { lines.append(String(paragraph)); continue }
            var line = ""
            for word in paragraph.split(separator: " ", omittingEmptySubsequences: false) {
                let longer = line.isEmpty ? String(word) : line + " " + word
                if !line.isEmpty, measure(longer) > width {
                    lines.append(line)
                    line = String(word)
                } else {
                    line = longer
                }
            }
            lines.append(line)
        }
        return lines
    }

    /// How far GetThemeTextDimensions puts the baseline from the bottom of
    /// so many lines: the first line's, below zero.
    public static func baseline(lineCount: Int, font: ThemeFont) -> Int {
        lineCount == 0 ? 0 : font.ascent - lineCount * font.lineHeight
    }

    public enum TruncationPosition: Hashable, Sendable {
        case end, middle
    }

    /// Text cut to a width with an ellipsis, which is left even where it
    /// doesn't fit; nil if the text fits whole. In the middle, each side
    /// keeps as much of the width as the other.
    public static func truncate(_ text: String, width: Double, at position: TruncationPosition, measure: (String) -> Double) -> String? {
        guard measure(text) > width else { return nil }
        let characters = Array(text)
        var start = 0, end = characters.count
        func cut(_ start: Int, _ end: Int) -> String {
            String(characters[..<start]) + "…" + String(characters[end...])
        }
        switch position {
        case .end:
            end = characters.count
            var best = 0
            for count in 1 ..< max(characters.count, 1) where measure(String(characters[..<count]) + "…") <= width { best = count }
            return String(characters[..<best]) + "…"
        case .middle:
            while start < end {
                let front = measure(String(characters[...start]))
                let back = measure(String(characters[(end - 1)...]))
                let next = front <= back ? (start + 1, end) : (start, end - 1)
                guard measure(cut(next.0, next.1)) <= width else { break }
                (start, end) = next
            }
            return cut(start, end)
        }
    }
}
