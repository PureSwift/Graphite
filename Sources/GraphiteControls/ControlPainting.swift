// Drawing the standard controls in a port, as the Control Manager draws
// them over the Appearance Manager: a button, checkbox, radio button or
// pop-up menu is the theme's button of its kind with its title in the
// system font; a scroll bar is the Platinum bar. A control of the host's
// own definition draws itself, and is left alone here.

import GraphiteCore
import Graphite2D
import GraphiteAppearance
import GraphiteText

public extension Control {

    /// The fonts the controls' titles are drawn in, the system font's.
    static let titleFonts = FontRegistry()

    /// The theme's state the control is drawn in: inactive while it or
    /// its container is, unavailable while disabled, pressed while a part
    /// is highlighted.
    var drawState: ThemeDrawState {
        if !isActiveInHierarchy { return isEnabled ? .inactive : .unavailableInactive }
        if !isEnabled { return .unavailable }
        return hilitedPart == .none ? .active : .pressed
    }

    /// The theme's button a control of a standard kind but the scroll bar
    /// is drawn as.
    var themeButton: ThemeButton? {
        switch kind {
        case .button: return ThemeButton(kind: .push, bounds: bounds)
        case .checkBox: return ThemeButton(kind: .checkBox, bounds: bounds)
        case .radioButton: return ThemeButton(kind: .radio, bounds: bounds)
        case .popUpMenu: return ThemeButton(kind: .popup, bounds: bounds)
        case .scrollBar, nil: return nil
        }
    }

    /// Draws the control, if it is shown, in a port whose local
    /// coordinates are its owner's. The port's pen, text settings and
    /// colors are left as they were.
    func draw(in port: Port, fonts: FontRegistry = Control.titleFonts) {
        guard isVisibleInHierarchy, let kind else { return }
        if kind == .scrollBar {
            let appearance: PlatinumScrollBar.Appearance =
                !isActiveInHierarchy ? .inactive : (isEnabled ? .active : .disabled)
            PlatinumScrollBar(appearance: appearance, value: value, minimum: minimum, maximum: maximum)
                .draw(bounds: bounds, in: port)
            return
        }
        guard let button = themeButton else { return }
        let state = drawState
        for fill in ThemeDrawing.button(button, state: state, isOn: isOn) {
            let saved = port.foreColor
            port.foreColor = fill.color
            port.draw(fill.region, pattern: .black, mode: .patCopy)
            port.foreColor = saved
        }
        drawTitle(in: port, area: button.contentBounds, centered: kind == .button, state: state, fonts: fonts)
    }

    /// The title, in the system font, centered in a button or after a
    /// mark, its baseline centered on the area's height; grey when the
    /// control can't be worked.
    private func drawTitle(in port: Port, area: Rect, centered: Bool, state: ThemeDrawState, fonts: FontRegistry) {
        let bytes = title.bytes
        guard !bytes.isEmpty, !area.isEmpty else { return }
        let savedText = port.text, savedPen = port.pen, savedColor = port.foreColor
        defer {
            port.text = savedText
            port.pen = savedPen
            port.foreColor = savedColor
        }
        port.text = TextSettings(font: FontRegistry.systemFont, mode: .srcOr)
        port.foreColor = state == .active || state == .pressed
            ? .black : RGBColor(red: 0x7777, green: 0x7777, blue: 0x7777)
        let metrics = port.fontInfo(fonts: fonts)
        let width = port.textWidth(macRoman: bytes, fonts: fonts)
        let left = centered ? Int(area.left) + max(0, (Int(area.width) - width) / 2) : Int(area.left)
        let baseline = Int(area.top) + (Int(area.height) + Int(metrics.ascent) - Int(metrics.descent)) / 2
        port.move(to: Point(v: Int16(clamping: baseline), h: Int16(clamping: left)))
        port.drawText(macRoman: bytes, fonts: fonts)
    }
}
