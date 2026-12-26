// The edit text control: a rectangle of text the user types into, over
// GraphiteText's TextEditBuffer and TextEditLayout. The control keeps its
// text and selection; the host sends it keys and clicks and draws it in
// its window's port, whose fonts lay the text out.

import GraphiteCore
import Graphite2D
import GraphiteAppearance
import GraphiteText

public extension ControlPart {
    /// kControlEditTextPart: the text of an edit text control.
    static let editText = ControlPart(rawValue: 5)
}

public extension Control {

    /// The bullet a password field shows for each character, in MacRoman.
    static let passwordBullet: UInt8 = 0xA5

    /// Whether the control's text can be edited, as a combo box's and a search
    /// field's can too.
    var isEditText: Bool {
        if case .editText = kind { return true }
        return kind == .comboBox || kind == .searchField
    }

    /// Whether the control is a password field.
    var isPassword: Bool { kind == .editText(isPassword: true) }

    /// The characters an edit text control shows: its text, or a bullet
    /// for each character of a password.
    var shownText: [UInt8] {
        isPassword ? [UInt8](repeating: Self.passwordBullet, count: text.count) : text
    }

    /// The selection of an edit text control, as offsets into its text; an
    /// empty one is the insertion point.
    var selection: Range<Int> {
        get { editing.selection }
        set { if isEditText { editing.select(newValue.lowerBound, newValue.upperBound) } }
    }

    /// Replaces the selection with characters, the insertion point after
    /// them. False, changing nothing, for a control that isn't edit text
    /// and for text past TextEdit's limit.
    @discardableResult
    func replaceSelection(with bytes: [UInt8]) -> Bool {
        guard isEditText else { return false }
        return editing.replaceSelection(with: bytes)
    }

    /// A key typed into an edit text control: Backspace and the arrows
    /// edit and move as TextEdit's do, and printable characters and
    /// Return replace the selection. False for a key the control has no
    /// use for: Tab, Escape, Enter and the other control characters.
    @discardableResult
    func type(_ character: UInt8, in port: Port, fonts: FontRegistry = Control.titleFonts) -> Bool {
        guard isEditText else { return false }
        // A combo box and a search field have one line.
        if kind == .comboBox || kind == .searchField, character == 0x0D { return false }
        switch character {
        case 0x08, 0x0D, 0x1C ... 0x1F, 0x20 ... 0x7E, 0x80 ... 0xFF: break
        default: return false
        }
        let (layout, lineHeight, _) = editLayout(in: port, fonts: fonts)
        editing.key(character, layout: layout, destination: editBox, lineHeight: lineHeight, alignment: fontStyle.alignment)
        // Only what is typed is finished, not what is deleted or moved past.
        if character >= 0x20 { completeText() }
        return true
    }

    /// The offset into an edit text control's text nearest a point of its
    /// owner, where a click puts the insertion point.
    func textOffset(at point: Point, in port: Port, fonts: FontRegistry = Control.titleFonts) -> Int {
        let (layout, lineHeight, _) = editLayout(in: port, fonts: fonts)
        return layout.offset(at: point, in: editBox, lineHeight: lineHeight, alignment: fontStyle.alignment)
    }

    /// The word around an offset, which a double click selects; all of a
    /// password, whose words are not to be shown.
    func word(around offset: Int) -> Range<Int> {
        isPassword ? 0 ..< text.count : editing.word(around: offset)
    }

    /// A text's lines, the shown text's unless one is given, in the
    /// control's font, wrapped to the control's
    /// width, with the height of a line and its ascent.
    private func editLayout(of other: [UInt8]? = nil, in port: Port, fonts: FontRegistry) -> (TextEditLayout, lineHeight: Int, ascent: Int) {
        let saved = port.text
        defer { port.text = saved }
        port.text = textSettings(in: port)
        let metrics = port.fontInfo(fonts: fonts)
        let height = max(Int(metrics.ascent) + Int(metrics.descent) + Int(metrics.leading), 1)
        let layout = TextEditLayout(text: other ?? shownText, width: Int(editBox.width)) { port.textWidth(macRoman: [$0], fonts: fonts) }
        return (layout, height, Int(metrics.ascent))
    }

    /// Draws an edit text control: its frame, its text on white and, with
    /// the keyboard focus, its selection inverted or its insertion point.
    /// Lines that would pass the bottom are left out.
    internal func drawEditText(in port: Port, fonts: FontRegistry, frame: [ThemeFill], textColor: RGBColor) {
        let savedText = port.text, savedPen = port.pen, savedColor = port.foreColor, savedBack = port.backColor
        defer {
            port.text = savedText
            port.pen = savedPen
            port.foreColor = savedColor
            port.backColor = savedBack
        }
        port.backColor = .white
        port.perform(.erase, rect: editBox)
        for fill in frame {
            port.foreColor = fill.color
            port.draw(fill.region, pattern: .black, mode: .patCopy)
        }
        let shown = showsDescriptiveText ? Self.macRoman(searchField.descriptiveText ?? "") : shownText
        let (layout, lineHeight, ascent) = editLayout(of: shown, in: port, fonts: fonts)
        port.text = textSettings(in: port)
        port.foreColor = textColor
        for line in 0 ..< layout.lineCount {
            let top = Int(bounds.top) + layout.top(ofLine: line, lineHeight: lineHeight)
            guard top + lineHeight <= Int(bounds.bottom) || line == 0 else { break }
            port.move(to: Point(v: Int16(clamping: top + ascent),
                                h: Int16(clamping: layout.left(ofLine: line, in: editBox, alignment: fontStyle.alignment))))
            port.drawText(macRoman: Array(shown[layout.start(ofLine: line) ..< layout.end(ofLine: line, trimming: true)]), fonts: fonts)
        }
        guard focusedPart != .none, isActiveInHierarchy else { return }
        port.foreColor = .black
        if selection.isEmpty {
            let place = layout.place(of: selection.lowerBound, in: editBox, lineHeight: lineHeight, alignment: fontStyle.alignment).point
            invert(Rect(top: place.v, left: place.h, bottom: place.v &+ Int16(clamping: lineHeight), right: place.h &+ 1), in: port)
        } else {
            for piece in layout.highlight(from: selection.lowerBound, to: selection.upperBound, in: editBox,
                                          lineHeight: lineHeight, alignment: fontStyle.alignment) {
                invert(piece, in: port)
            }
        }
    }

    private func invert(_ rect: Rect, in port: Port) {
        let shown = Rect(top: max(rect.top, editBox.top), left: max(rect.left, editBox.left),
                         bottom: min(rect.bottom, editBox.bottom), right: min(rect.right, editBox.right))
        if !shown.isEmpty { port.perform(.invert, rect: shown) }
    }
}
