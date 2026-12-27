// What a control's host is told after the control changed, for a layer that
// sends events about it, as the Control Manager does.

/// A change of a control.
public enum ControlChange {
    /// The value, or an end of its range, was set to something else. Told once
    /// for each setting, also when the range kept the value where it was.
    case value
    /// The title was set, also to the one it had.
    case title
    /// Another part is drawn pressed.
    case hilite(from: ControlPart)
    /// The control can be worked, or can't any more: it or one it is in was
    /// enabled or disabled.
    case enabled
    /// The same for being active.
    case activity
    /// The same for being shown.
    case visibility
    /// A control was embedded in this one.
    case added(Control)
    /// An embedded control is about to leave.
    case removing(Control)
}

extension Control {

    /// The control and all embedded in it, each before what is in it.
    var hierarchy: [Control] { [self] + subControls.flatMap(\.hierarchy) }

    /// Tells the control's host of a change.
    func tell(_ change: ControlChange) { changeHandler?(self, change) }

    /// Makes a change that others in the control follow, then tells those it
    /// made a difference to, from the outside in or the other way.
    func tracking(_ state: KeyPath<Control, Bool>, _ change: ControlChange, inwards: Bool = true, _ body: () -> Void) {
        let all = hierarchy, before = all.map { $0[keyPath: state] }
        body()
        let changed = zip(all, before).filter { $0[keyPath: state] != $1 }.map(\.0)
        for each in inwards ? changed : changed.reversed() { each.tell(change) }
    }
}
