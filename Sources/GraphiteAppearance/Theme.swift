// The Appearance Manager's theme: its metrics, colors, fonts and menu
// spacing, as Mac OS X 10.5.8 answered for Aqua
// (ReferenceTests/Carbon/Appearance-macos-10.5.8-ppc.txt).

import GraphiteCore
import Graphite2D

public enum Theme {

    /// CopyThemeIdentifier: the blue Aqua appearance.
    public static let identifier = "com.apple.theme.appearance.aqua.blue"

    // MARK: Metrics

    /// GetThemeMetric: a size by its kThemeMetric constant, 0 to 141.
    public static func metric(_ metric: Int) throws(MacError) -> Int32 {
        guard metrics.indices.contains(metric) else { throw .parameter }
        return metrics[metric]
    }

    private static let metrics: [Int32] = [
        15, 11, 18, 18, 2, 1, 1, 4, 3, 0, 23, 12, 3, -1, 1, 19, 10, 20, 20, 20,
        17, 16, 21, 18, 19, 13, 13, 21, 13, 9, 20, 17, 16, 20, 17, 17, 15, 10, 15, 11,
        25, 22, 5, 15, 4, 22, 5, 15, 4, 13, 18, 14, 18, 14, 13, 14, 6, 6, 12, 4,
        2, 1, 1, 21, 5, 5, 0, 19, 12, 4, 2, 2, 1, 2, 17, 14, 13, 13, 2, 3,
        17, 0, 15, 0, 15, 11, 18, 12, 11, 10, 15, 19, 12, 11, 4, 5, 15, 15, 16, 11,
        10, 8, 2, 15, 0, 11, 5, 4, 12, 25, 23, 10, 2, 11, 11, 3, 21, 16, 14, 2,
        12, 12, 3, 24, 20, 2, 0, 7, 9, 9, 19, 20, 26, 26, 20, 20, 18, 17, 1, 21,
        18, 0,
    ]

    // MARK: Brushes

    /// A brush's color for a CGColor: components from 0 to 1.
    public struct Color: Hashable, Sendable {
        public var red: Double
        public var green: Double
        public var blue: Double
        public var alpha: Double

        public init(red: Double, green: Double, blue: Double, alpha: Double = 1) {
            self.red = red
            self.green = green
            self.blue = blue
            self.alpha = alpha
        }

        init(gray: Double, alpha: Double = 1) {
            self.init(red: gray, green: gray, blue: gray, alpha: alpha)
        }

        /// QuickDraw's components over 65536, its greatest being 1.
        public init(_ color: RGBColor) {
            func component(_ value: UInt16) -> Double { value == 0xFFFF ? 1 : Double(value) / 65536 }
            self.init(red: component(color.red), green: component(color.green), blue: component(color.blue))
        }
    }

    /// GetThemeBrushAsColor: the same at every depth. The window and dialog
    /// backgrounds are patterns whose color is white.
    public static func brushColor(_ brush: Int) throws(MacError) -> RGBColor {
        switch brush {
        case -5: return RGBColor(red: 0x3838, green: 0x7575, blue: 0xD7D7)
        case -4: return RGBColor(red: 0xD0D0, green: 0xD0D0, blue: 0xD0D0)
        case -3: return RGBColor(red: 0xB5B4, green: 0xD5D5, blue: 0xFFFF)
        case -2: return .white
        case -1: return .black
        case 1 ... 59: return rgb(brushes[brush - 1])
        default: throw .themeInvalidBrush
        }
    }

    /// HIThemeBrushCreateCGColor. Brushes -7 and 59 are patterns on the
    /// Mac; here they are the plain colors beneath them.
    public static func brushCGColor(_ brush: Int) throws(MacError) -> Color {
        let window = 232.0 / 255
        switch brush {
        case -7: return Color(gray: window)
        case -6, 1 ... 8, 48 ... 52: return Color(gray: window)
        case 53: return Color(gray: window, alpha: 0.95)
        case 54, 55: return Color(gray: 1, alpha: 0.95)
        case 58: return Color(gray: 0, alpha: 77.0 / 255)
        case 59: return Color(gray: 0)
        case 0: throw .parameter
        case -5 ... 57: return Color(try brushColor(brush))
        default: throw .resourceNotFound
        }
    }

    /// Brushes 1 to 59, red, green and blue.
    private static let brushes: [UInt64] = [
        0xFFFFFFFFFFFF, 0xFFFFFFFFFFFF, 0xFFFFFFFFFFFF, 0xFFFFFFFFFFFF,
        0xFFFFFFFFFFFF, 0xFFFFFFFFFFFF, 0xFFFFFFFFFFFF, 0xFFFFFFFFFFFF,
        0xFFFFFFFFFFFF, 0xFFFFFFFFFFFF, 0xFAE1FD70FD70, 0xFFFFFFFFFFFF,
        0x000000000000, 0xB5B4D5D5FFFF, 0xFFFFFFFFFFFF, 0xFFFFFFFFFFFF,
        0xFFFFFFFFFFFF, 0xFFFFFFFFFFFF, 0x7E00AD00D900, 0x000000000000,
        0x000000000000, 0x800080008000, 0xFFFFFFFFFFFF, 0x999999999999,
        0xFFFFFFFFFFFF, 0xFFFFFFFFFFFF, 0x828F828F828F, 0xC28FC28FC28F,
        0xF0A3F0A3F0A3, 0xFAE1FAE1FAE1, 0xAB85AB85AB85, 0xDC29DC29DC29,
        0xE147E147E147, 0xE147E147E147, 0xFD70FD70FD70, 0xE666E666E666,
        0xEE14EE14EE14, 0xEE14EE14EE14, 0xFD70FD70FD70, 0x8A3D8A3D8A3D,
        0x970A970A970A, 0x970A970A970A, 0xBAE1BAE1BAE1, 0xA3D7A3D7A3D7,
        0xA3D7A3D7A3D7, 0xD1EBD1EBD1EB, 0xD1EBD1EBD1EB, 0xFFFFFFFFFFFF,
        0xFFFFFFFFFFFF, 0xFFFFFFFFFFFF, 0xFFFFFFFFFFFF, 0xFFFFFFFFFFFF,
        0xFFFFFFFFFFFF, 0xFFFFFFFFFFFF, 0xFFFFFFFFFFFF, 0xFFFFFFFFFFFF,
        0xECECF3F0FEFF, 0xB2AFB2AFB2AF, 0x000000000000,
    ]

    private static func rgb(_ value: UInt64) -> RGBColor {
        RGBColor(red: UInt16(truncatingIfNeeded: value >> 32), green: UInt16(truncatingIfNeeded: value >> 16), blue: UInt16(truncatingIfNeeded: value))
    }

    // MARK: Text colors

    /// GetThemeTextColor: the same at every depth.
    public static func textColor(_ color: Int) throws(MacError) -> RGBColor {
        func gray(_ value: UInt16) -> RGBColor { RGBColor(red: value, green: value, blue: value) }
        switch color {
        case -2, 32, 33, 35: return .white
        case 2, 4, 6, 8, 10, 24, 26, 28, 30: return gray(0x45DF)
        case 13, 16, 19, 38, 42, 43, 46: return gray(0x7FFF)
        case 36: return gray(0x9998)
        case 48: return RGBColor(red: 0x4200, green: 0x7C00, blue: 0xCD00)
        case -1, 1 ... 47: return .black
        default: throw .themeBadTextColor
        }
    }

    /// HIThemeGetTextColorForThemeBrush: the text color that goes with a
    /// dialog's, an alert's or a modeless dialog's background, or a
    /// notification window's. A real brush with no text color of its own
    /// gives zero in `color`, which the call stores as it fails.
    public static func textColor(forBrush brush: Int, isActive: Bool) -> (color: Int?, error: MacError?) {
        switch brush {
        case 1 ... 6:
            let active = (brush - 1) / 2 * 2 + 1
            return (isActive ? active : active + 1, nil)
        case 48: return (47, nil)
        case -5 ... -1, 7 ... 59: return (0, .themeNoAppropriateBrush)
        default: return (nil, .themeNoAppropriateBrush)
        }
    }

    // MARK: Cursors

    /// SetThemeCursor's cursors.
    public static func hasCursor(_ cursor: Int) -> Bool { (0 ... 22).contains(cursor) }

    /// Whether SetAnimatedThemeCursor takes a cursor: the watch, the
    /// counting hands and the spinning ball.
    public static func isAnimatedCursor(_ cursor: Int) -> Bool { cursor == 7 || (11 ... 14).contains(cursor) }

    // MARK: Menus

    /// GetThemeMenuBarHeight.
    public static let menuBarHeight: Int16 = 22
    /// GetThemeMenuSeparatorHeight.
    public static let menuSeparatorHeight: Int16 = 12

    /// GetThemeMenuItemExtra: what an item adds to its text's height and
    /// width.
    public static func menuItemExtra(_ type: UInt16) throws(MacError) -> (height: Int16, width: Int16) {
        // The item's kind (1 has a submenu), then flags: 0x8000 for an icon.
        guard type & 0xFF <= 3, type & 0x2000 == 0 else { throw .parameter }
        return (type & 0x8000 != 0 ? 4 : 2, type & 0xFF == 1 ? 39 : 0)
    }

    /// GetThemeMenuTitleExtra.
    public static func menuTitleExtra(isSquished: Bool) -> Int16 { isSquished ? 10 : 18 }

    // MARK: Settings

    /// GetThemeScrollBarThumbStyle: proportional.
    public static let scrollBarThumbStyle: UInt16 = 1
    /// GetThemeScrollBarArrowStyle: both arrows at the lower right.
    public static let scrollBarArrowStyle: UInt16 = 1
    /// GetThemeCheckBoxStyle: a check mark.
    public static let checkBoxStyle: UInt16 = 1
}

public extension MacError {
    /// themeInvalidBrushErr.
    static var themeInvalidBrush: MacError { MacError(-30560) }
    /// themeBadTextColorErr.
    static var themeBadTextColor: MacError { MacError(-30563) }
    /// themeHasNoAccentsErr.
    static var themeHasNoAccents: MacError { MacError(-30564) }
    /// themeBadCursorIndexErr.
    static var themeBadCursorIndex: MacError { MacError(-30565) }
    /// themeNoAppropriateBrushErr: a brush no text color goes with.
    static var themeNoAppropriateBrush: MacError { MacError(-30568) }
    /// What GetThemeButtonRegion answers for a button with no shape.
    static var themeNoShape: MacError { MacError(-18057) }
}
