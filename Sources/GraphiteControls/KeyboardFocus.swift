// Which control of a window the keyboard types into, as the Control
// Manager's focus calls set it and move it.

import GraphiteCore

public extension Control {
    /// Whether the control can have the keyboard focus: an edit text
    /// control, or one whose host says it takes it.
    var supportsFocus: Bool { isEditText || takesFocus }
}

public extension ControlList {

    /// GetKeyboardFocus: the control with the focus, nil for none.
    var focus: Control? { controls.first { $0.focusedPart != .none } }

    /// ClearKeyboardFocus: no control has the focus.
    func clearFocus() {
        for control in controls { control.focusedPart = .none }
    }

    /// SetKeyboardFocus: the part of the control has the focus, and no
    /// other control does. The control may be hidden or inactive, so a
    /// dialog's focus can be set before it is shown. Part 0 takes the
    /// focus away. The Control Manager's reference has focus only in a
    /// window with a root control: errNoRootControl without one,
    /// errUnknownControl for a control of another window and
    /// errControlDoesntSupportFocus for one that takes none.
    func setFocus(_ control: Control, part: ControlPart) throws(MacError) {
        guard controls.contains(where: { $0 === control }) else { throw .unknownControl }
        guard part != .none else {
            control.focusedPart = .none
            return
        }
        guard control.supportsFocus else { throw .controlDoesntSupportFocus }
        guard root != nil else { throw .noRootControl }
        clearFocus()
        // An edit text control has one part to focus, whichever is asked.
        control.focusedPart = control.isEditText ? .editText : part
    }

    /// AdvanceKeyboardFocus and ReverseKeyboardFocus: the focus goes to the
    /// next, or the previous, control that takes it, in the order the
    /// controls were added, starting again past the end. Hidden, inactive
    /// and disabled controls are passed over. With no other control to
    /// go to, nothing changes. An edit text control reached this way has
    /// all its text selected.
    func advanceFocus(backwards: Bool = false) throws(MacError) {
        guard root != nil else { throw .noRootControl }
        // Last added first, so reversed is the order they were added.
        let order = Array(backwards ? controls : controls.reversed())
        let start = order.firstIndex { $0.focusedPart != .none }.map { $0 + 1 } ?? 0
        for step in 0 ..< order.count {
            let control = order[(start + step) % order.count]
            guard control.focusedPart == .none, control.supportsFocus, control.isVisibleInHierarchy,
                  control.isActiveInHierarchy, control.isEnabled else { continue }
            clearFocus()
            control.focusedPart = control.isEditText ? .editText : ControlPart(1)
            control.selection = 0 ..< control.text.count
            return
        }
    }
}
