// A combo box as a control: a line of text the user types into, as in an edit
// text control, with a button at its right that shows a list to choose the
// text from. The list is GraphiteViews' ComboBoxList; its host shows it.

import GraphiteCore
import Graphite2D
import GraphiteAppearance
import GraphiteText
import GraphiteViews

public extension ControlPart {
    /// kHIComboBoxDisclosurePart: the button that shows a combo box's list.
    static let comboBoxDisclosure = ControlPart(rawValue: 28)
}

public extension Control {

    /// The width of the button that shows the list. Our choice.
    private static let disclosureWidth = 18

    /// Where a combo box's button is, empty for another control.
    var comboBoxButton: Rect {
        guard kind == .comboBox else { return .zero }
        let left = max(Int(bounds.left), Int(bounds.right) - Self.disclosureWidth)
        return Rect(top: bounds.top, left: Int16(clamping: left), bottom: bounds.bottom, right: bounds.right)
    }

    /// Where an edit text control's text is: all of it but a combo box's
    /// button or a search field's icons.
    var editBox: Rect {
        if kind == .searchField { return searchTextBox }
        guard kind == .comboBox else { return bounds }
        return Rect(top: bounds.top, left: bounds.left, bottom: bounds.bottom, right: comboBoxButton.left)
    }

    /// The part of a combo box at a point.
    internal func comboBoxPart(at point: Point) -> ControlPart {
        guard bounds.contains(point) else { return .none }
        guard isEnabled else { return .disabled }
        return comboBoxButton.contains(point) ? .comboBoxDisclosure : .editText
    }

    /// Makes an item of the list, numbered from 0, the text, and selects it
    /// all. False for one there isn't.
    @discardableResult
    func chooseComboBoxItem(_ index: Int) -> Bool {
        guard kind == .comboBox, comboBoxList.items.indices.contains(index) else { return false }
        text = Self.macRoman(comboBoxList.items[index])
        selection = 0 ..< text.count
        return true
    }

    /// Finishes what was just typed at the end of the text with an item that
    /// starts with it: the rest of the item is added, selected, so typing on
    /// replaces it.
    internal func completeText() {
        guard kind == .comboBox, selection.isEmpty, selection.lowerBound == text.count,
              let item = comboBoxList.completion(of: MacRoman.decode(text)) else { return }
        let typed = text.count, whole = Self.macRoman(item)
        guard whole.count > typed else { return }
        guard editing.replaceSelection(with: Array(whole[typed...])) else { return }
        selection = typed ..< text.count
    }

    /// Text as MacRoman; a character it hasn't is a question mark.
    internal static func macRoman(_ text: String) -> [UInt8] {
        text.flatMap { MacRoman.encode(String($0)) ?? [63] }
    }

    internal func drawComboBox(in port: Port, fonts: FontRegistry) {
        let state = drawState
        let isPressed = state == .pressed && hilitedPart == .comboBoxDisclosure
        let textState: ThemeDrawState = state == .pressed ? .active : state
        drawEditText(in: port, fonts: fonts, frame: ThemeDrawing.piece(.editTextFrame, in: bounds, state: textState),
                     textColor: textState == .active ? .black : RGBColor(red: 0x7777, green: 0x7777, blue: 0x7777))
        let button = comboBoxButton
        guard !button.isEmpty else { return }
        paint(ThemeDrawing.piece(.placard, in: button, state: isPressed ? .pressed : textState), in: port)
        // An arrow that points down, each row two pixels narrower.
        let savedColor = port.foreColor
        defer { port.foreColor = savedColor }
        port.foreColor = textState == .active ? .black : RGBColor(red: 0x7777, green: 0x7777, blue: 0x7777)
        let middle = (Int(button.left) + Int(button.right)) / 2, top = (Int(button.top) + Int(button.bottom)) / 2 - 2
        for row in 0 ..< 4 {
            let line = Rect(top: Int16(clamping: top + row), left: Int16(clamping: middle - 4 + row),
                            bottom: Int16(clamping: top + row + 1), right: Int16(clamping: middle + 4 - row))
            if line.top >= button.top, line.bottom <= button.bottom, line.left >= button.left, line.right <= button.right {
                port.draw(Region(rect: line), pattern: .black, mode: .patCopy)
            }
        }
    }
}
