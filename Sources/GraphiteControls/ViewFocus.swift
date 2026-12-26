// HIView's way with the focus of a window's controls: through the hierarchy
// of containers and within a part of it, instead of in the order they were
// made. Which control follows which can be set.

import GraphiteCore

// QUIRK: Mac OS X 10.5.8 (PowerPC) moved the focus as this file does, where the
// reference has it go by where views are: containers from back to front, each
// before what is in it whichever way the focus goes. Recorded through the
// public calls (ReferenceTests/Carbon, HIView-macos-10.5.8-ppc.txt); pinned by
// ViewFocusTests.
public extension ControlList {

    /// HIViewSetFocus: the control that had the focus loses it first, and has
    /// it again if the new one can't. No part takes the focus away.
    func setViewFocus(_ control: Control, part: ControlPart) throws(MacError) {
        let old = focus, oldPart = old?.focusedPart ?? .none
        clearFocus()
        guard part != .none else { return }
        if offer(control, part) { return }
        if let old { _ = offer(old, oldPart) }
        throw .couldntSetFocus
    }

    /// HIViewAdvanceFocus: to the next part or control within a control, or
    /// the one before, starting again at the other end unless it isn't to
    /// wrap. The hidden and disabled are left out. With none to have it, none
    /// has. An edit text control reached this way has all its text selected.
    func advanceViewFocus(in top: Control, backwards: Bool = false, wraps: Bool = true) throws(MacError) {
        let part: ControlPart = backwards ? .previousPart : .nextPart
        let start = focus.flatMap { top.contains($0) ? $0 : nil }
        // Another part of the one that has it. Edit text has only one.
        if let start, !start.isEditText, offer(start, part) { return }
        clearFocus()
        if let start, advance(from: start, within: top, backwards, part) { return }
        if start == nil || wraps, enter(top, backwards, part) { return }
        // They were all tried, so this only tells them so again.
        if start == nil, wraps, enter(top, backwards, part) { return }
        throw .couldntSetFocus
    }

    private func offer(_ control: Control, _ part: ControlPart) -> Bool {
        guard control.supportsFocus, controls.contains(where: { $0 === control }) else { return false }
        control.focusedPart = control.requestFocus(part)
        guard control.focusedPart != .none else { return false }
        if part == .nextPart || part == .previousPart { control.selection = 0 ..< control.text.count }
        return true
    }

    /// Whether a control or one in it took the focus.
    private func enter(_ control: Control, _ backwards: Bool, _ part: ControlPart) -> Bool {
        guard control.isVisibleInHierarchy, control.isEnabledInHierarchy else { return false }
        if offer(control, part) { return true }
        guard let first = backwards ? control.subControls.last : control.subControls.first else { return false }
        return enter(from: first, backwards, part)
    }

    /// A control, then the others after it in its container.
    private func enter(from first: Control, _ backwards: Bool, _ part: ControlPart) -> Bool {
        var seen: [Control] = [], next: Control? = first
        while let each = next, !seen.contains(where: { $0 === each }) {
            if enter(each, backwards, part) { return true }
            seen.append(each)
            next = following(each, backwards)
        }
        return false
    }

    /// The one in the same container to have the focus after a control, or
    /// before it.
    private func following(_ control: Control, _ backwards: Bool) -> Control? {
        // The last embedded is the one in front.
        guard let beside = control.superControl?.subControls, let place = beside.firstIndex(where: { $0 === control }) else { return nil }
        if backwards {
            return beside.last { $0.nextFocus === control } ?? (place > 0 ? beside[place - 1] : nil)
        }
        return control.nextFocus ?? (place + 1 < beside.count ? beside[place + 1] : nil)
    }

    private func advance(from start: Control, within top: Control, _ backwards: Bool, _ part: ControlPart) -> Bool {
        // Going forward, what is in the control comes after it.
        if !backwards, let inner = start.subControls.first, enter(from: inner, backwards, part) { return true }
        var each: Control? = start
        while let control = each, control !== top {
            if let after = following(control, backwards), enter(from: after, backwards, part) { return true }
            each = control.superControl
        }
        return false
    }
}

public extension Control {

    /// HIViewSetNextFocus: one in the same container to have the focus after
    /// it, or nil for the one in front. paramErr for any other.
    func setNextFocus(_ control: Control?) throws(MacError) {
        if let control, superControl == nil || control.superControl !== superControl { throw .parameter }
        nextFocus = control
    }

    /// HIViewSetFirstSubViewFocus: paramErr for a control that isn't in it.
    /// Mac OS X 10.5.8 took it and started from the back all the same, so
    /// nothing is kept.
    func setFirstFocus(_ control: Control?) throws(MacError) {
        if let control, control.superControl !== self { throw .parameter }
    }

    /// Whether it and all it is in are enabled.
    internal var isEnabledInHierarchy: Bool { isEnabled && superControl?.isEnabledInHierarchy != false }
}
