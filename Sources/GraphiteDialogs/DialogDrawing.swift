// Drawing a dialog's items, as DrawDialog and UpdateDialog draw them: each
// shown item in its order, its controls in their own look, static text
// with the ParamText strings in it, and editable text inside a frame
// 3 pixels out from its rectangle. Icons, pictures and user items are the
// host's to draw.

import GraphiteCore
import Graphite2D
import GraphiteText
import GraphiteControls

public extension Dialog {

    /// Draws an alert's icon and every shown item in a port of the dialog's window.
    func draw(in port: Port, fonts: FontRegistry = Control.titleFonts) {
        alertKind.drawIcon(in: port)
        for index in 0..<count { drawItem(index + 1, in: port, fonts: fonts) }
    }

    /// Draws one item; a hidden item, or a number no item has, draws
    /// nothing.
    func drawItem(_ number: Int, in port: Port, fonts: FontRegistry = Control.titleFonts) {
        guard let item = item(number), !hiddenItems.contains(number) else { return }
        switch item.kind {
        case .button, .checkBox, .radioButton, .control:
            control(of: number)?.draw(in: port, fonts: fonts)
        case .staticText:
            drawText(drawnText(of: number) ?? "", in: item.bounds, isEnabled: true, port: port, fonts: fonts)
        case .editText:
            port.perform(.erase, rect: item.bounds)
            drawText(item.text, in: item.bounds, isEnabled: item.isEnabled, port: port, fonts: fonts)
            let saved = port.pen
            port.perform(.frame, rect: Self.editTextFrame(of: item.bounds))
            port.pen = saved
        case .userItem, .helpItem, .icon, .picture:
            break
        }
    }

    /// The frame drawn around an editable text item: 3 pixels outside its
    /// rectangle.
    static func editTextFrame(of bounds: Rect) -> Rect {
        bounds.insetBy(dh: -3, dv: -3)
    }

    private func drawText(_ text: PascalString, in bounds: Rect, isEnabled: Bool, port: Port, fonts: FontRegistry) {
        guard !text.bytes.isEmpty else { return }
        let label = Control(kind: .staticText, bounds: bounds)
        label.text = text.bytes
        label.fontStyle = textStyle
        if !isEnabled { label.disable() }
        label.draw(in: port, fonts: fonts)
    }

    private var textStyle: ControlFontStyle {
        textFont.map { ControlFontStyle(flags: .font, font: $0) } ?? ControlFontStyle()
    }

    /// How tall static text of a width is, its lines broken as they are
    /// drawn, with the ParamText strings in it.
    private func textHeight(of number: Int, width: Int, in port: Port, fonts: FontRegistry) -> Int {
        guard let text = drawnText(of: number), !text.bytes.isEmpty else { return 0 }
        let saved = port.text
        defer { port.text = saved }
        port.text = textStyle.textSettings
        let metrics = port.fontInfo(fonts: fonts)
        let lines = Control.lines(of: text.bytes, width: width) { port.textWidth(macRoman: $0, fonts: fonts) }
        let lineHeight = max(Int(metrics.ascent) + Int(metrics.descent) + Int(metrics.leading), 1)
        // The last line needs no leading under it.
        return lines.count * lineHeight - Int(metrics.leading)
    }

    /// AutoSizeDialog: each static text item too short for its text is made
    /// tall enough, the items below it go down by as much, and so does the
    /// dialog's bottom. Nothing gets shorter. False if all the text fitted.
    @discardableResult
    func sizeToText(in port: Port, fonts: FontRegistry = Control.titleFonts) throws(MacError) -> Bool {
        var items = itemList.items
        var grown = 0
        for index in items.indices where items[index].kind == .staticText {
            let old = items[index].bounds
            let missing = textHeight(of: index + 1, width: Int(old.width), in: port, fonts: fonts) - Int(old.height)
            guard missing > 0 else { continue }
            guard let bottom = Int16(exactly: Int(old.bottom) + missing) else { throw .parameter }
            items[index].bounds.bottom = bottom
            for other in items.indices where other != index && items[other].bounds.top >= old.bottom {
                let bounds = items[other].bounds
                guard let top = Int16(exactly: Int(bounds.top) + missing), let bottom = Int16(exactly: Int(bounds.bottom) + missing)
                else { throw .parameter }
                items[other].bounds.top = top
                items[other].bounds.bottom = bottom
            }
            grown += missing
        }
        guard grown > 0 else { return false }
        // The window may have been moved since the dialog was made.
        var newBounds = window?.contentBounds ?? bounds
        guard let bottom = Int16(exactly: Int(newBounds.bottom) + grown) else { throw .parameter }
        newBounds.bottom = bottom
        try window?.setBounds(newBounds, region: .content)
        bounds = newBounds
        itemList.items = items
        return true
    }
}
