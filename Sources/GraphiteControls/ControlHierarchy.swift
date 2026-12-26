// Moving controls about the hierarchy with what is embedded in them, as
// HIView's calls do: out of a window, into another, and in front of or
// behind the others in the same container.

import GraphiteCore

public extension ControlList {

    /// Where a control goes among the others in its container.
    enum Order: UInt32, Hashable, Sendable {
        /// In front, kHIViewZOrderAbove.
        case above = 1
        /// Behind, kHIViewZOrderBelow.
        case below = 2
    }

    /// HIViewRemoveFromSuperview's work: takes a control out of the list
    /// with every control embedded in it, which stay embedded, unlike
    /// `remove`. None of them keeps the focus, and one
    /// that had it is told.
    func withdraw(_ control: Control) throws(MacError) {
        guard control !== root else { throw .cantEmbedRoot }
        var gone = Set<ObjectIdentifier>()
        func leave(_ each: Control) {
            gone.insert(ObjectIdentifier(each))
            each.resignFocus()
            for child in each.subControls { leave(child) }
        }
        leave(control)
        detach(control)
        controls.removeAll { gone.contains(ObjectIdentifier($0)) }
    }

    /// HIViewAddSubview's work for a control in no list: into a container of
    /// this one, in front of the others, with every control embedded in it.
    func insert(_ control: Control, into container: Control) throws(MacError) {
        guard container.supportsEmbedding else { throw .controlIsNotEmbedder }
        guard !control.contains(container) else { throw .cantEmbedIntoSelf }
        func enter(_ each: Control) {
            if !controls.contains(where: { $0 === each }) { controls.insert(each, at: 0) }
            for child in each.subControls { enter(child) }
        }
        enter(control)
        attach(control, to: container)
    }

    /// Puts the root control in another that isn't in the list, as a
    /// compositing window's content view is in the view of its frame.
    /// errNoRootControl without a root.
    func enclose(rootIn frame: Control) throws(MacError) {
        guard let root else { throw .noRootControl }
        attach(root, to: frame)
    }
}

public extension Control {

    /// SetControlBounds: the rectangle as it is given, which needn't have a
    /// size that 16 bits hold. What is embedded in the control stays.
    func place(_ bounds: Rect) { self.bounds = bounds }

    /// HIViewSetZOrder's work: just in front of or behind another control
    /// in the same container, or all of them. paramErr for a control that is
    /// embedded in none, and for another that isn't beside it.
    func order(_ order: ControlList.Order, _ other: Control? = nil) throws(MacError) {
        guard let container = superControl, other !== self else { throw .parameter }
        if let other, other.superControl !== container { throw .parameter }
        container.subControls.removeAll { $0 === self }
        // The last embedded is the one in front.
        let place = other.flatMap { other in container.subControls.firstIndex { $0 === other } }
        switch order {
        case .above: container.subControls.insert(self, at: place.map { $0 + 1 } ?? container.subControls.count)
        case .below: container.subControls.insert(self, at: place ?? 0)
        }
    }
}
