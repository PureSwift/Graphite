// Which control of a window the keyboard types into, as the Control
// Manager's focus calls set it and move it.

import GraphiteCore

public extension ControlPart {
    /// kControlFocusNextPart: the part after the focused one, or the first.
    static let nextPart = ControlPart(rawValue: -1)
    /// kControlFocusPrevPart: the part before the focused one, or the last.
    static let previousPart = ControlPart(rawValue: -2)
}

public extension Control {
    /// Whether the control can have the keyboard focus: an edit text
    /// control, a clock that can be edited, a list box, or one whose host
    /// says it takes it.
    var supportsFocus: Bool { isEditText || isEditableClock || isListBox || takesFocus }

    /// Whether the control is a list box.
    var isListBox: Bool {
        if case .listBox = kind { return true }
        return false
    }

    /// Asks the control to focus a part. The part it focused, or none.
    func requestFocus(_ part: ControlPart) -> ControlPart {
        // An edit text control has one part to focus, whichever is asked.
        if isEditText { return .editText }
        // So does a list box, which the focus moves on from.
        if isListBox { return focusedPart != .none && (part == .nextPart || part == .previousPart) ? .none : .listBox }
        if isEditableClock { return clockFocus(for: part) }
        if let focusHandler { return focusHandler(part) }
        guard part == .nextPart || part == .previousPart else { return part }
        return focusedPart == .none ? ControlPart(1) : .none
    }

    /// Takes the focus from the control and tells its host.
    func resignFocus() {
        guard focusedPart != .none else { return }
        focusedPart = .none
        if !isEditText { _ = focusHandler?(.none) }
    }
}

public extension ControlList {

    /// GetKeyboardFocus: the control with the focus, nil for none.
    var focus: Control? { controls.first { $0.focusedPart != .none } }

    /// ClearKeyboardFocus: no control has the focus.
    func clearFocus() {
        for control in controls { control.resignFocus() }
    }

    /// SetKeyboardFocus: the part of the control has the focus, taken from
    /// any other control first. The control may be hidden or inactive, so a
    /// dialog's focus can be set before it is shown. Part 0 takes the
    /// focus away, and the next or previous part moves it in the control.
    /// The Control Manager's reference has focus only in a window with a
    /// root control: errNoRootControl without one, errUnknownControl for a
    /// control of another window, errControlDoesntSupportFocus for one that
    /// takes none and errCouldntSetFocus for one that refuses the part,
    /// which leaves nothing focused.
    func setFocus(_ control: Control, part: ControlPart) throws(MacError) {
        guard controls.contains(where: { $0 === control }) else { throw .unknownControl }
        guard part != .none else {
            control.resignFocus()
            return
        }
        guard control.supportsFocus else { throw .controlDoesntSupportFocus }
        guard root != nil else { throw .noRootControl }
        for other in controls where other !== control { other.resignFocus() }
        let answer = control.requestFocus(part)
        control.focusedPart = answer
        guard answer != .none else { throw .couldntSetFocus }
    }

    /// AdvanceKeyboardFocus and ReverseKeyboardFocus: the focus goes to the
    /// next, or the previous, part of the control that has it if there is
    /// one, or else to the next, or previous, control that takes it, in the
    /// order the controls were added, starting again past the end. Hidden,
    /// inactive and disabled controls are passed over. When no other
    /// control takes it, edit text that had the focus keeps it. An edit
    /// text control reached this way has all its text selected.
    func advanceFocus(backwards: Bool = false) throws(MacError) {
        guard root != nil else { throw .noRootControl }
        let direction: ControlPart = backwards ? .previousPart : .nextPart
        // Last added first, so reversed is the order they were added.
        let order = Array(backwards ? controls : controls.reversed())
        let current = focus
        if let current, !current.isEditText {
            current.focusedPart = current.requestFocus(direction)
            if current.focusedPart != .none { return }
        }
        let start = order.firstIndex { $0 === current }.map { $0 + 1 } ?? 0
        for step in 0 ..< order.count {
            let control = order[(start + step) % order.count]
            // A host may have removed a control as it answered.
            guard !(control === current && control.isEditText), control.supportsFocus, control.isVisibleInHierarchy,
                  control.isActiveInHierarchy, control.isEnabled, controls.contains(where: { $0 === control }) else { continue }
            current?.resignFocus()
            control.focusedPart = control.requestFocus(direction)
            guard control.focusedPart != .none else { continue }
            control.selection = 0 ..< control.text.count
            return
        }
        if let current, current.isEditText, controls.contains(where: { $0 === current }) { current.focusedPart = .editText }
    }
}
