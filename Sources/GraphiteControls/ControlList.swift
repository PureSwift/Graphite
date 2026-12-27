// A window's controls, as the Control Manager kept them: the list
// GetNewControl added to, DrawControls drew and UpdateControls drew again
// where the window needed it, FindControl searched from the last added
// back, and DisposeControl took one from. Carbon's embedding is here too:
// a root control that holds the rest, as CreateRootControl made it — the
// plain list, without the hierarchy, is the classic's own.

import GraphiteCore

public final class ControlList {

    /// The controls, last added first, as the classic's list held them;
    /// the root control is not among them.
    public internal(set) var controls: [Control] = []

    /// The window's root control (CreateRootControl), which holds the rest
    /// as its embedded children; nil where the classic's plain list is
    /// used. A window can't have two: errRootAlreadyExists.
    public private(set) var root: Control?

    public init() {}

    /// How many controls the list holds.
    public var count: Int { controls.count }

    // MARK: Adding and removing

    /// NewControl and GetNewControl's work: a control at the front of the
    /// list, the first FindControl finds.
    /// In a window with a root control, the new control is embedded in the
    /// root, as Carbon embeds every control made there.
    public func add(_ control: Control) {
        controls.insert(control, at: 0)
        if let root, control !== root, control.superControl == nil { attach(control, to: root) }
    }

    /// DisposeControl: the control goes, and every control embedded in it
    /// with it.
    public func remove(_ control: Control) {
        for child in control.subControls { remove(child) }
        detach(control)
        control.focusedPart = .none
        controls.removeAll { $0 === control }
        if control === root { root = nil }
    }

    /// CreateRootControl: a root control that holds the rest as its
    /// embedded children. errRootAlreadyExists where there is one, and
    /// errControlsAlreadyExist where the window has controls already, as
    /// the Control Manager's reference describes.
    @discardableResult
    public func createRoot() throws(MacError) -> Control {
        guard root == nil else { throw .rootAlreadyExists }
        guard controls.isEmpty else { throw .controlsAlreadyExist }
        let root = Control(bounds: .zero, definition: StandardControlDefinition())
        root.supportsEmbedding = true
        self.root = root
        return root
    }

    // MARK: Embedding

    func attach(_ control: Control, to container: Control) {
        detach(control)
        let chosen = container.chosenButton()
        container.subControls.append(control)
        control.superControl = container
        container.buttonsChanged(chosen: chosen)
        container.tell(.added(control))
    }

    func detach(_ control: Control) {
        control.superControl?.tell(.removing(control))
        let container = control.superControl, chosen = container?.chosenButton()
        container?.subControls.removeAll { $0 === control }
        control.superControl = nil
        // The focus follows no control out of its container.
        control.nextFocus = nil
        for other in container?.subControls ?? [] where other.nextFocus === control { other.nextFocus = nil }
        container?.buttonsChanged(chosen: chosen)
    }

    /// EmbedControl: the control into a container, out of the one it was
    /// in, in front of the container's others. errCantEmbedRoot for the
    /// root, errControlIsNotEmbedder for a container that doesn't take
    /// controls, errCantEmbedIntoSelf for the control or one in it.
    public func embed(_ control: Control, in container: Control) throws(MacError) {
        guard control !== root else { throw .cantEmbedRoot }
        guard container.supportsEmbedding else { throw .controlIsNotEmbedder }
        guard !control.contains(container) else { throw .cantEmbedIntoSelf }
        attach(control, to: container)
    }

    /// AutoEmbedControl: into the smallest container whose bounds hold the
    /// control's, or the root; errNoRootControl when the window has none.
    public func autoEmbed(_ control: Control) throws(MacError) {
        guard control !== root else { throw .cantEmbedRoot }
        guard let root else { throw .noRootControl }
        var best = root
        var area = Int.max
        for each in controls where each !== root && each !== control && each.supportsEmbedding && !control.contains(each) {
            let inner = control.bounds, outer = each.bounds
            guard inner.left >= outer.left, inner.top >= outer.top,
                  inner.right <= outer.right, inner.bottom <= outer.bottom else { continue }
            let size = Int(outer.width) * Int(outer.height)
            if size < area { best = each; area = size }
        }
        try embed(control, in: best)
    }

    // MARK: Finding

    /// FindControl: the frontmost control the point is on, and its part.
    /// A control that is hidden, disabled or of the host's own definition
    /// is passed over, as the classic passed a hidden one; the root
    /// control is never found.
    ///
    /// With a root control, the hierarchy is searched: a container's
    /// embedded controls before it, the front one first, so the control
    /// found is the deepest the point is on. Controls not embedded in the
    /// root are then searched as the plain list.
    public func findControl(at point: Point) -> (control: Control, part: ControlPart)? {
        if let root, let found = find(point, in: root) { return found }
        for control in controls where control !== root && (root.map { !$0.contains(control) } ?? true) {
            guard control.isVisibleInHierarchy else { continue }
            let part = control.hitTest(point)
            guard part != .none else { continue }
            return (control, part)
        }
        return nil
    }

    private func find(_ point: Point, in container: Control) -> (control: Control, part: ControlPart)? {
        for child in container.subControls.reversed() where child.isVisible {
            if let found = find(point, in: child) { return found }
            let part = child.hitTest(point)
            if part != .none { return (child, part) }
        }
        return nil
    }

    /// GetControlByID: the control of the signature and ID.
    public func control(signature: FourCharCode, id: Int32) -> Control? {
        controls.first { $0.identifier?.signature == signature && $0.identifier?.id == id }
    }

    /// GetControlCommandID's find: the control of the command ID.
    public func control(commandID: FourCharCode) -> Control? {
        controls.first { $0.commandID == commandID && commandID.rawValue != 0 }
    }

    // MARK: Drawing

    /// DrawControls and UpdateControls' work, for the host that draws the
    /// controls: the visible ones the rectangle touches, last added first.
    /// A nil rectangle is every visible control, as DrawControls drew.
    public func visibleControls(in rect: Rect? = nil) -> [Control] {
        controls.filter { control in
            control !== root && control.isVisibleInHierarchy && (rect == nil || control.bounds.intersects(rect!))
        }
    }
}
