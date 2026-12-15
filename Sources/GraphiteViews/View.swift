// HIView: a view in a tree of them, with its frame in its superview, and what
// the Control Manager keeps for it. The events a change sends are told to the
// view's handler in the order Mac OS X 10.5.8 sends them
// (ReferenceTests/Carbon/HIView-macos-10.5.8-ppc.txt).

import GraphiteCore
import Graphite2D

/// HIViewPartCode.
public struct ViewPart: RawRepresentable, Hashable, Sendable {
    public var rawValue: Int16
    public init(rawValue: Int16) { self.rawValue = rawValue }

    /// kControlEntireControl and kControlNoPart.
    public static var none: ViewPart { ViewPart(rawValue: 0) }
    /// kControlDisabledPart and kControlInactivePart.
    public static var disabled: ViewPart { ViewPart(rawValue: 254) }
    public static var inactive: ViewPart { ViewPart(rawValue: 255) }
    /// kControlStructureMetaPart, the whole view.
    public static var structure: ViewPart { ViewPart(rawValue: -1) }
    /// kControlContentMetaPart.
    public static var content: ViewPart { ViewPart(rawValue: -2) }
    /// kControlOpaqueMetaPart.
    public static var opaque: ViewPart { ViewPart(rawValue: -3) }
    /// kControlClickableMetaPart.
    public static var clickable: ViewPart { ViewPart(rawValue: -4) }
    /// kControlFocusNextPart and kControlFocusPrevPart, which ask a view to
    /// move the focus along within itself.
    public static var next: ViewPart { ViewPart(rawValue: -1) }
    public static var previous: ViewPart { ViewPart(rawValue: -2) }
}

/// HIViewID and ControlID.
public struct ViewID: Hashable, Sendable {
    public var signature: FourCharCode
    public var number: Int32

    public init(signature: FourCharCode, number: Int32) {
        self.signature = signature
        self.number = number
    }
}

/// HIViewFeatures.
public struct ViewFeatures: OptionSet, Hashable, Sendable {
    public var rawValue: UInt32
    public init(rawValue: UInt32) { self.rawValue = rawValue }

    public static var supportsGhosting: ViewFeatures { ViewFeatures(rawValue: 1 << 0) }
    public static var allowsSubviews: ViewFeatures { ViewFeatures(rawValue: 1 << 1) }
    public static var getsFocusOnClick: ViewFeatures { ViewFeatures(rawValue: 1 << 8) }
    public static var supportsLiveFeedback: ViewFeatures { ViewFeatures(rawValue: 1 << 10) }
    public static var supportsRadioBehavior: ViewFeatures { ViewFeatures(rawValue: 1 << 11) }
    public static var autoToggles: ViewFeatures { ViewFeatures(rawValue: 1 << 14) }
    public static var idlesTimer: ViewFeatures { ViewFeatures(rawValue: 1 << 23) }
    public static var invertsUpDownValueMeaning: ViewFeatures { ViewFeatures(rawValue: 1 << 24) }
    public static var isOpaque: ViewFeatures { ViewFeatures(rawValue: 1 << 25) }
    public static var doesNotDraw: ViewFeatures { ViewFeatures(rawValue: 1 << 27) }
    public static var doesNotUseSpecialParts: ViewFeatures { ViewFeatures(rawValue: 1 << 28) }
    public static var ignoresClicks: ViewFeatures { ViewFeatures(rawValue: 1 << 29) }

    /// Every one there is.
    public static var all: ViewFeatures {
        [.supportsGhosting, .allowsSubviews, .getsFocusOnClick, .supportsLiveFeedback, .supportsRadioBehavior, .autoToggles, .idlesTimer,
         .invertsUpDownValueMeaning, .isOpaque, .doesNotDraw, .doesNotUseSpecialParts, .ignoresClicks]
    }
}

/// The options HIViewGetAttributes answers with.
public struct ViewAttributes: OptionSet, Hashable, Sendable {
    public var rawValue: UInt32
    public init(rawValue: UInt32) { self.rawValue = rawValue }

    public static var sendCommandToUserFocus: ViewAttributes { ViewAttributes(rawValue: 1 << 0) }
    public static var isFieldEditor: ViewAttributes { ViewAttributes(rawValue: 1 << 1) }
    /// Mac OS X 10.5.8 takes this one too.
    public static var reserved: ViewAttributes { ViewAttributes(rawValue: 1 << 2) }

    public static var all: ViewAttributes { [.sendCommandToUserFocus, .isFieldEditor, .reserved] }
}

/// kControlBoundsChangeSizeChanged and kControlBoundsChangePositionChanged.
public struct BoundsChange: OptionSet, Hashable, Sendable {
    public var rawValue: UInt32
    public init(rawValue: UInt32) { self.rawValue = rawValue }

    public static var size: BoundsChange { BoundsChange(rawValue: 1 << 2) }
    public static var position: BoundsChange { BoundsChange(rawValue: 1 << 3) }
}

/// What a view's handler is told after something changed.
public enum ViewChange: Equatable {
    /// kEventControlBoundsChanged.
    case bounds(BoundsChange, from: Rect, to: Rect)
    /// kEventControlOwningWindowChanged.
    case owningWindow(from: ViewTree?, to: ViewTree?)
    /// kEventControlAddedSubControl, and RemovingSubControl, which comes
    /// before the subview goes.
    case addedSubview(View)
    case removingSubview(View)
    /// kEventControlValueFieldChanged: the value, its limits or the view size.
    case value
    /// kEventControlTitleChanged.
    case text
    /// kEventControlHiliteChanged.
    case hilite
    /// kEventControlEnabledStateChanged.
    case enabled
    /// kEventControlActivate and Deactivate.
    case activated
    case deactivated
    /// kEventControlVisibilityChanged.
    case visibility
}

/// A view's class: what it is told, and what only it can answer. Every answer
/// has a default, for a class that doesn't handle the event.
public protocol ViewHandler: AnyObject {

    func view(_ view: View, did change: ViewChange)

    /// kEventControlDraw, with the area to draw in the view's coordinates.
    func view(_ view: View, drawIn area: Region)

    /// kEventControlHitTest: the part at a point of the view's coordinates.
    func view(_ view: View, partAt point: ViewPoint) -> ViewPart

    /// kEventControlGetPartRegion; nil for a part it has no answer for.
    func view(_ view: View, regionOf part: ViewPart) -> Region?

    /// kEventControlSetFocusPart: the part that has the focus now. Nil from a
    /// view that can't have it.
    func view(_ view: View, setFocus part: ViewPart) -> ViewPart?
}

public extension ViewHandler {
    func view(_ view: View, did change: ViewChange) {}
    func view(_ view: View, drawIn area: Region) {}
    func view(_ view: View, partAt point: ViewPoint) -> ViewPart { view.bounds.contains(point) ? ViewPart(rawValue: 1) : .none }
    func view(_ view: View, regionOf part: ViewPart) -> Region? { nil }
    func view(_ view: View, setFocus part: ViewPart) -> ViewPart? { nil }
}

public final class View {

    public weak var handler: (any ViewHandler)?

    public private(set) weak var superview: View?
    /// Front to back: HIViewGetFirstSubview's first.
    public private(set) var subviews: [View] = []
    /// The window it is in.
    public internal(set) weak var tree: ViewTree?

    public private(set) var frame: ViewRect = .zero
    var origin: ViewPoint = .zero

    public var id = ViewID(signature: FourCharCode(rawValue: 0), number: 0)
    /// HIViewGetKind: a program's own views are 'appl' 'base'.
    public var kind = (signature: "appl" as FourCharCode, kind: "base" as FourCharCode)
    public var commandID: UInt32 = 0

    public private(set) var isVisibleItself = false
    public private(set) var isEnabledItself = true
    public private(set) var isActiveItself = true
    private var pressed = ViewPart.none

    public private(set) var features: ViewFeatures
    public private(set) var attributes: ViewAttributes = []

    public private(set) var value: Int32 = 0
    public private(set) var minimum: Int32 = 0
    public private(set) var maximum: Int32 = 0
    public private(set) var viewSize: Int32 = 0
    public private(set) var text = ""

    /// HIViewGetLayoutInfo.
    public private(set) var layout = ViewLayout()
    private var isLayoutSuspended = false
    private var isLayingOut = false

    private var drawingDisabled = 0
    /// What has to be drawn, in its coordinates.
    var invalid = Region()

    /// HIViewSetNextFocus and HIViewSetFirstSubViewFocus.
    weak var nextFocus: View?
    public private(set) weak var firstFocus: View?

    /// It starts hidden, at (0, 0) with no size, in no window.
    public init(features: ViewFeatures = .allowsSubviews, handler: (any ViewHandler)? = nil) {
        self.features = features
        self.handler = handler
    }

    private func tell(_ change: ViewChange) { handler?.view(self, did: change) }

    /// Itself, then everything in it.
    public var descendants: [View] { [self] + subviews.flatMap(\.descendants) }

    /// Itself, then its superview and those over it.
    public var ancestors: some Sequence<View> { sequence(first: self) { $0.superview } }

    // MARK: The tree

    /// HIViewAddSubview: in front of the others. The superview takes over the
    /// program's reference. One it already has stays where it is.
    ///
    /// A view is refused in its own subviews, where Mac OS X never returns.
    public func addSubview(_ view: View) throws(ViewError) {
        guard !ancestors.contains(where: { $0 === view }) else { throw .cantEmbedIntoSelf }
        guard view.superview !== self else { return }
        let old = view.tree
        view.trackingVisibility {
            if let from = view.superview {
                from.tell(.removingSubview(view))
                view.leave(from)
            }
            subviews.insert(view, at: 0)
            view.superview = self
            for each in view.descendants { each.tree = tree }
        }
        tell(.addedSubview(view))
        view.windowChanged(from: old)
        view.invalidate()
    }

    /// HIViewRemoveFromSuperview; nothing for one that has none. The program
    /// has the reference again.
    public func removeFromSuperview() {
        guard let from = superview else { return }
        let old = tree
        trackingVisibility {
            from.tell(.removingSubview(self))
            old?.willRemove(self)
            invalidateBehind()
            leave(from)
            for each in descendants { each.tree = nil }
        }
        windowChanged(from: old)
    }

    private func leave(_ from: View) {
        for each in from.subviews {
            if each.nextFocus === self { each.nextFocus = nil }
        }
        if from.firstFocus === self { from.firstFocus = nil }
        nextFocus = nil
        from.subviews.removeAll { $0 === self }
        superview = nil
    }

    private func windowChanged(from old: ViewTree?) {
        guard old !== tree else { return }
        for each in descendants { each.tell(.owningWindow(from: old, to: tree)) }
    }

    /// HIViewGetIndexedSubview: 1 is the one at the back.
    public func subview(at index: Int) throws(ViewError) -> View {
        guard index >= 1, index <= subviews.count else { throw .parameter }
        return subviews[subviews.count - index]
    }

    /// HIViewGetNextView, the one behind it, and HIViewGetPreviousView.
    public var next: View? { sibling(1) }
    public var previous: View? { sibling(-1) }

    private func sibling(_ step: Int) -> View? {
        guard let superview, let index = superview.subviews.firstIndex(where: { $0 === self }),
              superview.subviews.indices.contains(index + step) else { return nil }
        return superview.subviews[index + step]
    }

    /// kHIViewZOrderAbove and kHIViewZOrderBelow.
    public enum Order: UInt32, Hashable, Sendable {
        case above = 1
        case below = 2
    }

    /// HIViewSetZOrder: just above or below a sibling, or all of them.
    public func setOrder(_ order: Order, _ other: View? = nil) throws(ViewError) {
        guard let superview, other !== self else { throw .parameter }
        if let other, other.superview !== superview { throw .parameter }
        superview.subviews.removeAll { $0 === self }
        let index = other.flatMap { other in superview.subviews.firstIndex { $0 === other } }
        switch order {
        case .above: superview.subviews.insert(self, at: index ?? 0)
        case .below: superview.subviews.insert(self, at: index.map { $0 + 1 } ?? superview.subviews.count)
        }
        invalidate()
    }

    /// HIViewFindByID, in it and its subviews.
    public func find(_ id: ViewID) throws(ViewError) -> View {
        guard let found = descendants.first(where: { $0.id == id }) else { throw .notFound }
        return found
    }

    // MARK: Place

    private var isCompositing: Bool { tree?.isCompositing ?? true }

    /// HIViewGetBounds: from (0, 0) unless its origin was set. Without
    /// compositing it is the frame, as both are in the window's content.
    public var bounds: ViewRect { isCompositing ? ViewRect(origin: origin, size: frame.size) : frame }

    /// HIViewSetBoundsOrigin, which moves what is in the view.
    public func setBoundsOrigin(_ new: ViewPoint) {
        guard isCompositing, new != origin else { return }
        origin = new
        invalidate()
    }

    /// HIViewSetFrame: views laid out by it are told of their new bounds
    /// before it is.
    public func setFrame(_ new: ViewRect) {
        let old = frame
        guard new != old else { return }
        invalidateBehind()
        frame = new
        invalidate()
        var change: BoundsChange = []
        if new.size != old.size { change.insert(.size) }
        if new.origin != old.origin { change.insert(.position) }
        if isCompositing { layOutDependents(from: old, to: new) }
        tell(.bounds(change, from: old.truncated, to: new.truncated))
        if !isCompositing, change.contains(.position) {
            let delta = new.origin - old.origin
            for view in subviews { view.setFrame(view.frame.offsetBy(delta)) }
        }
    }

    /// HIViewMoveBy.
    public func move(by delta: ViewPoint) { setFrame(frame.offsetBy(delta)) }

    /// HIViewPlaceInSuperviewAt.
    public func place(at point: ViewPoint) { setFrame(ViewRect(origin: point, size: frame.size)) }

    /// HIViewGetOptimalBounds from a view that doesn't say: where it is,
    /// without a size.
    public var defaultOptimalBounds: ViewRect { ViewRect(origin: frame.origin, size: .zero) }

    // MARK: Layout

    /// HIViewSetLayoutInfo. It moves nothing until what it names does.
    public func setLayout(_ new: ViewLayout) { layout = new }

    /// HIViewSuspendLayout and HIViewResumeLayout, for it and those in it.
    /// What moved meanwhile isn't made up for.
    public func suspendLayout() { isLayoutSuspended = true }
    public func resumeLayout() { isLayoutSuspended = false }

    /// HIViewIsLayoutActive, and whether it would be but for its superview.
    public var isLayoutActive: Bool { !ancestors.contains { $0.isLayoutSuspended } }
    public var isLayoutLatentlyActive: Bool { !isLayoutActive && !isLayoutSuspended }

    private func layOutDependents(from old: ViewRect, to new: ViewRect) {
        guard !isLayingOut else { return }
        isLayingOut = true
        defer { isLayingOut = false }
        if old.size != new.size {
            let change = LayoutChange(view: self, isSuperview: true, old: old, new: new)
            for view in subviews { view.layOut(after: change) }
        }
        let change = LayoutChange(view: self, isSuperview: false, old: old, new: new)
        for view in superview?.subviews ?? [] where view !== self { view.layOut(after: change) }
    }

    private func layOut(after change: LayoutChange) {
        guard !isLayingOut, isLayoutActive, layout.depends(on: change) else { return }
        setFrame(layout.frame(after: change, from: frame))
    }

    // MARK: Visible, enabled and active

    /// HIViewIsVisible: it, all it is in and, with compositing, its window.
    public var isVisible: Bool {
        guard let tree, !tree.isCompositing || tree.isVisible else { return false }
        return !ancestors.contains { !$0.isVisibleItself }
    }

    /// HIViewSetVisible.
    public func setVisible(_ visible: Bool) {
        guard visible != isVisibleItself else { return }
        if !visible { invalidateBehind() }
        trackingVisibility { isVisibleItself = visible }
        if visible { invalidate() }
    }

    /// Tells those whose visibility a change alters: shown ones from the
    /// outside in, and hidden ones from the inside out.
    private func trackingVisibility(_ change: () -> Void) {
        let views = descendants, before = views.map(\.isVisible)
        change()
        let changed = zip(views, before).filter { $0.isVisible != $1 }.map(\.0)
        for view in isVisible ? changed : changed.reversed() { view.tell(.visibility) }
    }

    /// HIViewIsEnabled, and whether it would be but for its superview.
    public var isEnabled: Bool { !ancestors.contains { !$0.isEnabledItself } }
    public var isLatentlyEnabled: Bool { !isEnabled && isEnabledItself }

    /// HIViewSetEnabled.
    public func setEnabled(_ enabled: Bool) {
        let views = descendants, before = views.map(\.isEnabled)
        isEnabledItself = enabled
        for (view, was) in zip(views, before) where view.isEnabled != was {
            view.invalidate()
            view.tell(.enabled)
        }
    }

    /// HIViewIsActive, and whether it would be but for its superview.
    public var isActive: Bool { !ancestors.contains { !$0.isActiveItself } }
    public var isLatentlyActive: Bool { !isActive && isActiveItself }

    /// HIViewSetActivated.
    public func setActivated(_ active: Bool) {
        let views = descendants, before = views.map(\.isActive)
        isActiveItself = active
        for (view, was) in zip(views, before) where view.isActive != was {
            view.invalidate()
            view.tell(active ? .activated : .deactivated)
        }
    }

    /// GetControlHilite: the pressed part of a view that can have one. One
    /// that is both disabled and inactive says it is inactive.
    public var hilite: ViewPart { !isActive ? .inactive : !isEnabled ? .disabled : pressed }

    /// HIViewSetHilite. Parts 254 and 255 disable and deactivate it, and any
    /// other only undoes that, leaving the part it had pressed.
    public func setHilite(_ part: ViewPart) {
        switch part {
        case .disabled: setEnabled(false)
        case .inactive: setActivated(false)
        case _ where !isEnabledItself: setEnabled(true)
        case _ where !isActiveItself: setActivated(true)
        case pressed: break
        default:
            pressed = part
            invalidate()
            tell(.hilite)
        }
    }

    // MARK: What it keeps

    /// HIViewChangeFeatures.
    public func changeFeatures(set: ViewFeatures, clear: ViewFeatures) throws(ViewError) {
        guard set.union(clear).isSubset(of: .all) else { throw .parameter }
        features = features.union(set).subtracting(clear)
    }

    /// HIViewChangeAttributes.
    public func changeAttributes(set: ViewAttributes, clear: ViewAttributes) throws(ViewError) {
        guard set.union(clear).isSubset(of: .all), set.isDisjoint(with: clear) else { throw .parameter }
        attributes = attributes.union(set).subtracting(clear)
    }

    /// HIViewSetValue. The limits aren't kept in order, and the value is under
    /// the minimum before it is over the maximum.
    public func setValue(_ new: Int32) { changeValues(new != value) { value = pinned(new) } }

    public func setMinimum(_ new: Int32) {
        changeValues(new != minimum) {
            minimum = new
            value = pinned(value)
        }
    }

    public func setMaximum(_ new: Int32) {
        changeValues(new != maximum) {
            maximum = new
            value = pinned(value)
        }
    }

    public func setViewSize(_ new: Int32) { changeValues(new != viewSize) { viewSize = new } }

    private func pinned(_ value: Int32) -> Int32 { value < minimum ? minimum : value > maximum ? maximum : value }

    private func changeValues(_ differs: Bool, _ change: () -> Void) {
        guard differs else { return }
        change()
        invalidate()
        tell(.value)
    }

    /// HIViewSetText, which says so even of the same text.
    public func setText(_ new: String) {
        text = new
        invalidate()
        tell(.text)
    }

    // MARK: Drawing

    /// HIViewIsDrawingEnabled, for it and all it is in.
    public var isDrawingEnabled: Bool { !ancestors.contains { $0.drawingDisabled > 0 } }

    /// HIViewSetDrawingEnabled: turned on as many times as it was off.
    public func setDrawingEnabled(_ enabled: Bool) {
        if enabled {
            guard drawingDisabled > 0 else { return }
            drawingDisabled -= 1
            if drawingDisabled == 0 { invalidate() }
        } else {
            drawingDisabled += 1
        }
    }

    /// HIViewGetNeedsDisplay.
    public var needsDisplay: Bool { !invalid.isEmpty }

    /// HIViewSetNeedsDisplay.
    public func setNeedsDisplay(_ needs: Bool) {
        if needs { invalidate() } else { invalid = Region() }
    }

    /// HIViewSetNeedsDisplayInRegion and InShape, in its coordinates.
    public func setNeedsDisplay(_ needs: Bool, in area: Region) {
        guard needs else {
            invalid = invalid.subtracting(area)
            return
        }
        guard isCompositing, isVisible, isDrawingEnabled else { return }
        let area = area.intersection(Region(rect: bounds.area))
        guard !area.isEmpty else { return }
        invalid = invalid.union(area)
        // What shows through it is drawn again too.
        if !features.contains(.isOpaque), let superview { superview.setNeedsDisplay(true, in: shifted(area, to: superview)) }
    }

    private func invalidate() { setNeedsDisplay(true, in: Region(rect: bounds.area)) }

    /// Where the view is has to be drawn without it.
    private func invalidateBehind() {
        guard let superview, isVisible else { return }
        superview.setNeedsDisplay(true, in: Region(rect: frame.area))
    }

    /// A region in its coordinates in its superview's.
    func shifted(_ area: Region, to superview: View) -> Region {
        let delta = frame.origin - origin
        return area.offsetBy(dh: Int16(clamping: Int(delta.x.rounded(.down))), dv: Int16(clamping: Int(delta.y.rounded(.down))))
    }

    // MARK: Parts

    /// HIViewCopyShape and HIViewGetPartRegion. A view whose class doesn't
    /// say is a rectangle that covers nothing for sure.
    public func shape(of part: ViewPart) throws(ViewError) -> Region {
        if part != .none, let region = handler?.view(self, regionOf: part) { return region }
        switch part {
        case .structure, .clickable: return Region(rect: bounds.area)
        case .opaque: return features.contains(.isOpaque) ? Region(rect: bounds.area) : Region()
        default: throw .invalidPart
        }
    }

    /// HIViewGetPartHit: no part of a view that can't be seen.
    public func part(at point: ViewPoint) -> ViewPart {
        guard isVisible else { return .none }
        return handler?.view(self, partAt: point) ?? (bounds.contains(point) ? ViewPart(rawValue: 1) : .none)
    }

    /// HIViewGetSubviewHit: the frontmost subview at a point of its
    /// coordinates, or the innermost view there. Nothing sticks out of a view.
    public func subview(at point: ViewPoint, deep: Bool, clickable: Bool = false) -> View? {
        guard bounds.contains(point) || superview == nil else { return nil }
        for view in subviews {
            let inside = isCompositing ? point - view.frame.origin + view.origin : point
            guard view.isVisible, view.part(at: inside) != .none else { continue }
            let inner = deep ? view.subview(at: inside, deep: true, clickable: clickable) : nil
            if let inner { return inner }
            // Mouse events go on to what is behind one that ignores them.
            if !clickable || !view.features.contains(.ignoresClicks) { return view }
        }
        return nil
    }

    /// HIViewGetViewForMouseEvent: the innermost view at the point, or it.
    public func viewForMouse(at point: ViewPoint) -> View { subview(at: point, deep: true, clickable: true) ?? self }

    // MARK: Focus

    /// HIViewSetNextFocus: a sibling to have the focus after it.
    public func setNextFocus(_ view: View?) throws(ViewError) {
        if let view, view.superview !== superview || superview == nil { throw .parameter }
        nextFocus = view
    }

    /// HIViewSetFirstSubViewFocus. It is kept, but Mac OS X 10.5.8 started
    /// with the view at the back all the same.
    public func setFirstFocus(_ view: View?) throws(ViewError) {
        if let view, view.superview !== self { throw .parameter }
        firstFocus = view
    }
}

public extension View {

    // MARK: Conversions

    /// A point of its coordinates in those of the window's structure, or of
    /// the outermost view it is in.
    private func outward(_ point: ViewPoint) -> ViewPoint {
        guard isCompositing else { return point + (tree?.contentOrigin ?? .zero) }
        return ancestors.reduce(point) { $0 - $1.origin + $1.frame.origin }
    }

    private func inward(_ point: ViewPoint) -> ViewPoint { point - outward(.zero) }

    /// How far HIViewConvertPoint, ConvertRect and ConvertRegion move what is
    /// in one view's coordinates to have it in another's. No view is the
    /// window's structure; it can't be both.
    static func offset(from source: View?, to destination: View?) throws(ViewError) -> ViewPoint {
        guard source != nil || destination != nil else { throw .parameter }
        let point = source?.outward(.zero) ?? .zero
        return destination?.inward(point) ?? point
    }
}

extension View: Equatable {
    public static func == (a: View, b: View) -> Bool { a === b }
}
