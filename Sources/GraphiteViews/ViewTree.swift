// A window's views: the root view the size of its structure, the content view
// in it, which view has the focus, and drawing what has to be.

import GraphiteCore
import Graphite2D

/// The spaces HIPointConvert, HIRectConvert and HISizeConvert go between.
public enum ViewSpace {
    /// kHICoordSpace72DPIGlobal and kHICoordSpaceScreenPixel, which are one at
    /// a scale factor of 1.
    case screen
    /// kHICoordSpaceWindow: from the top left of a window's structure.
    case window(ViewTree)
    /// kHICoordSpaceView.
    case view(View)

    /// Where its origin is on the screen.
    var origin: ViewPoint {
        switch self {
        case .screen: .zero
        case .window(let tree): tree.position
        case .view(let view): ((try? View.offset(from: view, to: nil)) ?? .zero) + (view.tree?.position ?? .zero)
        }
    }

    /// How far to move a point or rectangle of one to have it in another.
    /// Sizes are the same in each.
    public static func offset(from source: ViewSpace, to destination: ViewSpace) -> ViewPoint { source.origin - destination.origin }
}

public final class ViewTree {

    /// HIViewGetRoot.
    public let root: View
    /// kHIViewWindowContentID's; a window without compositing has none.
    public let content: View?

    /// kWindowCompositingAttribute. Without it views are placed in the
    /// window's content, whatever they are in, and draw at once.
    public let isCompositing: Bool
    public var isVisible = false {
        didSet {
            // All of it has to be drawn when it comes back.
            if isVisible, !oldValue { for view in root.descendants { view.setNeedsDisplay(true) } }
        }
    }

    /// Where the window's structure is on the screen, and its content in that.
    public private(set) var position: ViewPoint
    private(set) var contentOrigin: ViewPoint

    private weak var focusedView: View?
    private var focusedPart = ViewPart.none

    /// A window with a structure and content on the screen.
    public init(structure: ViewRect, content rect: ViewRect, isCompositing: Bool = true) {
        self.isCompositing = isCompositing
        position = structure.origin
        contentOrigin = rect.origin - structure.origin
        root = View()
        root.kind = ("appl", "wfrm")
        if isCompositing {
            let content = View(features: [.isOpaque, .allowsSubviews])
            content.kind = ("appl", "cnvw")
            self.content = content
            root.setFrame(ViewRect(origin: .zero, size: structure.size))
            content.setFrame(ViewRect(origin: contentOrigin, size: rect.size))
            root.tree = self
            try? root.addSubview(content)
            content.setVisible(true)
        } else {
            content = nil
            root.tree = self
            root.setFrame(ViewRect(origin: .zero, size: rect.size))
        }
        root.setVisible(true)
    }

    /// The window has moved or has a new size. Views laid out by the content
    /// go along with it.
    public func place(structure: ViewRect, content rect: ViewRect) {
        position = structure.origin
        contentOrigin = rect.origin - structure.origin
        if let content {
            root.setFrame(ViewRect(origin: .zero, size: structure.size))
            content.setFrame(ViewRect(origin: contentOrigin, size: rect.size))
        } else {
            root.setFrame(ViewRect(origin: .zero, size: rect.size))
        }
    }

    // MARK: Drawing

    /// HIViewRender: draws what has to be in the view's window, back to front.
    /// Without compositing it draws the view and all in it.
    public func render(_ view: View) {
        guard view.isVisible, view.isDrawingEnabled else { return }
        guard isCompositing else {
            draw(view, Region(rect: view.frame.area))
            return
        }
        var dirty = Region()
        for each in root.descendants where each.needsDisplay {
            dirty = dirty.union(each.ancestors.reduce(each.invalid) { area, view in
                view.superview.map { view.shifted(area, to: $0) } ?? area
            })
            each.invalid = Region()
        }
        guard !dirty.isEmpty else { return }
        draw(root, dirty)
    }

    /// `area` is in the view's coordinates.
    private func draw(_ view: View, _ area: Region) {
        guard view.isVisible else { return }
        let area = area.intersection(Region(rect: view.bounds.area))
        guard !area.isEmpty else { return }
        if !view.features.contains(.doesNotDraw) { view.handler?.view(view, drawIn: area) }
        for subview in view.subviews.reversed() {
            draw(subview, isCompositing ? subview.inverseShifted(area) : area)
        }
    }

    // MARK: Focus

    /// HIViewGetFocus and GetKeyboardFocus.
    public var focus: (view: View, part: ViewPart)? { focusedView.map { ($0, focusedPart) } }

    /// HIViewGetFocusPart.
    public func focusPart(of view: View) -> ViewPart { view === focusedView ? focusedPart : .none }

    /// HIViewSubtreeContainsFocus.
    public func containsFocus(_ view: View) -> Bool { focusedView?.ancestors.contains { $0 === view } == true }

    /// HIViewShowsFocus.
    public func showsFocus(_ view: View, part: ViewPart) -> Bool { view === focusedView && focusedPart == part }

    /// HIViewSetFocus: the view that had it loses it first, and has it again
    /// if the new one can't.
    public func setFocus(_ view: View, part: ViewPart) throws(ViewError) {
        let old = focus
        clearFocus()
        guard part != .none else { return }
        if offer(view, part) { return }
        if let old { _ = offer(old.view, old.part) }
        throw .couldntSetFocus
    }

    /// ClearKeyboardFocus.
    public func clearFocus() {
        guard let view = focusedView else { return }
        focusedView = nil
        focusedPart = .none
        _ = view.handler?.view(view, setFocus: .none)
    }

    private func offer(_ view: View, _ part: ViewPart) -> Bool {
        guard let new = view.handler?.view(view, setFocus: part), new != .none else { return false }
        focusedView = view
        focusedPart = new
        return true
    }

    func willRemove(_ view: View) {
        guard containsFocus(view) else { return }
        clearFocus()
    }

    /// HIViewAdvanceFocus: to the next part or view within a view, or the one
    /// before, starting again at the other end unless it isn't to wrap. Views
    /// go back to front, each before those in it whichever way it goes; the
    /// hidden and disabled are left out. With none to have it, none has.
    public func advanceFocus(in view: View, backward: Bool = false, wraps: Bool = true) throws(ViewError) {
        let part: ViewPart = backward ? .previous : .next
        let start = containsFocus(view) ? focusedView : nil
        if let start {
            // Another part of the one that has it.
            if offer(start, part) { return }
        }
        focusedView = nil
        focusedPart = .none
        if let start, advance(from: start, within: view, backward, part) { return }
        if start == nil || wraps, enter(view, backward, part) { return }
        // The views were all tried, so this only tells them so again.
        if start == nil, wraps, enter(view, backward, part) { return }
        throw .couldntSetFocus
    }

    /// Whether a view or one in it took the focus.
    private func enter(_ view: View, _ backward: Bool, _ part: ViewPart) -> Bool {
        guard view.isVisible, view.isEnabled else { return false }
        if offer(view, part) { return true }
        guard let first = backward ? view.subviews.first : view.subviews.last else { return false }
        return enterFrom(first, backward, part)
    }

    /// A view, then its siblings after it.
    private func enterFrom(_ first: View, _ backward: Bool, _ part: ViewPart) -> Bool {
        var seen: [View] = []
        var view: View? = first
        while let each = view, !seen.contains(each) {
            if enter(each, backward, part) { return true }
            seen.append(each)
            view = following(each, backward)
        }
        return false
    }

    /// The sibling to have the focus after a view, or before it.
    private func following(_ view: View, _ backward: Bool) -> View? {
        if backward {
            return view.superview?.subviews.first { $0.nextFocus === view } ?? view.next
        }
        return view.nextFocus ?? view.previous
    }

    private func advance(from start: View, within top: View, _ backward: Bool, _ part: ViewPart) -> Bool {
        // Going forward, what is in the view comes after it.
        if !backward, let inner = start.subviews.last, enterFrom(inner, backward, part) { return true }
        for view in start.ancestors {
            if view === top { return false }
            if let after = following(view, backward), enterFrom(after, backward, part) { return true }
        }
        return false
    }
}

extension View {
    /// A region of its superview's coordinates in its own.
    func inverseShifted(_ area: Region) -> Region {
        let delta = origin - frame.origin
        return area.offsetBy(dh: Int16(clamping: Int(delta.x.rounded(.up))), dv: Int16(clamping: Int(delta.y.rounded(.up))))
    }
}

extension ViewTree: Equatable {
    public static func == (a: ViewTree, b: ViewTree) -> Bool { a === b }
}
