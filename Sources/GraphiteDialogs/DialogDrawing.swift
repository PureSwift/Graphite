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

    /// Draws every shown item in a port of the dialog's window.
    func draw(in port: Port, fonts: FontRegistry = Control.titleFonts) {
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
        if !isEnabled { label.disable() }
        label.draw(in: port, fonts: fonts)
    }
}
