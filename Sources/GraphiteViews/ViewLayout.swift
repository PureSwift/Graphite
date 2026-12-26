// HILayoutInfo: how a view's frame follows its superview's or a sibling's.

/// One side of a view.
public struct SideBinding {

    /// kHILayoutBindNone, Min (left or top) and Max (right or bottom). Others
    /// are accepted, and bind nothing.
    public struct Kind: RawRepresentable, Hashable, Sendable {
        public var rawValue: UInt16
        public init(rawValue: UInt16) { self.rawValue = rawValue }
        public static var none: Kind { Kind(rawValue: 0) }
        public static var min: Kind { Kind(rawValue: 1) }
        public static var max: Kind { Kind(rawValue: 2) }
    }

    /// The superview without one.
    public weak var view: View?
    public var kind: Kind
    /// Kept for the program; Mac OS X 10.5.8 doesn't use it.
    public var offset: Double

    public init(_ kind: Kind = .none, to view: View? = nil, offset: Double = 0) {
        self.view = view
        self.kind = kind
        self.offset = offset
    }
}

/// How much of another view's width or height a view takes.
public struct AxisScale {
    public weak var view: View?
    public var kind: UInt16
    /// None of it, leaving the size alone, at zero.
    public var ratio: Double

    public init(ratio: Double = 0, of view: View? = nil, kind: UInt16 = 0) {
        self.view = view
        self.kind = kind
        self.ratio = ratio
    }
}

/// Where along another view a view goes.
public struct AxisPosition {

    /// kHILayoutPositionNone, Center, Min (left or top) and Max (right or
    /// bottom). Others move the view by the offset from where it is.
    public struct Kind: RawRepresentable, Hashable, Sendable {
        public var rawValue: UInt16
        public init(rawValue: UInt16) { self.rawValue = rawValue }
        public static var none: Kind { Kind(rawValue: 0) }
        public static var center: Kind { Kind(rawValue: 1) }
        public static var min: Kind { Kind(rawValue: 2) }
        public static var max: Kind { Kind(rawValue: 3) }
    }

    public weak var view: View?
    public var kind: Kind
    public var offset: Double

    public init(_ kind: Kind = .none, in view: View? = nil, offset: Double = 0) {
        self.view = view
        self.kind = kind
        self.offset = offset
    }
}

public struct ViewLayout {
    public var top = SideBinding()
    public var left = SideBinding()
    public var bottom = SideBinding()
    public var right = SideBinding()
    public var scaleX = AxisScale()
    public var scaleY = AxisScale()
    public var positionX = AxisPosition()
    public var positionY = AxisPosition()

    public init() {}
}

/// Along one axis, where a view starts and how long it is.
struct Extent: Equatable {
    var start: Double
    var length: Double
    var end: Double { start + length }
}

/// A view another is laid out by, before and after it changed.
public struct LayoutChange {
    public let view: View
    /// Whether it is the superview, whose own place doesn't matter.
    public let isSuperview: Bool
    /// Its frames.
    public let old: ViewRect
    public let new: ViewRect

    public init(view: View, isSuperview: Bool, old: ViewRect, new: ViewRect) {
        self.view = view
        self.isSuperview = isSuperview
        self.old = old
        self.new = new
    }

    func extents(_ axis: KeyPath<AxisPair, Extent>) -> (old: Extent, new: Extent) {
        (AxisPair(old, isSuperview: isSuperview)[keyPath: axis], AxisPair(new, isSuperview: isSuperview)[keyPath: axis])
    }
}

struct AxisPair {
    var x: Extent
    var y: Extent

    init(_ rect: ViewRect, isSuperview: Bool = false) {
        x = Extent(start: isSuperview ? 0 : rect.origin.x, length: rect.size.width)
        y = Extent(start: isSuperview ? 0 : rect.origin.y, length: rect.size.height)
    }

    var rect: ViewRect { ViewRect(x: x.start, y: y.start, width: x.length, height: y.length) }
}

extension ViewLayout {

    private func refers(_ named: View?, to change: LayoutChange) -> Bool {
        named.map { $0 === change.view } ?? change.isSuperview
    }

    /// Whether a change of the view moves one laid out like this.
    public func depends(on change: LayoutChange) -> Bool {
        let sides = [top, left, bottom, right].contains { $0.kind != .none && refers($0.view, to: change) }
        let scales = [scaleX, scaleY].contains { $0.ratio != 0 && refers($0.view, to: change) }
        return sides || scales || [positionX, positionY].contains { $0.kind != .none && refers($0.view, to: change) }
    }

    /// A frame's new one: each bound side moves as far as the side it is
    /// bound to did, then the scale sets the size, then the position the
    /// place.
    public func frame(after change: LayoutChange, from frame: ViewRect) -> ViewRect {
        var pair = AxisPair(frame)
        lay(&pair.x, \.x, left, right, scaleX, positionX, change)
        lay(&pair.y, \.y, top, bottom, scaleY, positionY, change)
        return pair.rect
    }

    private func lay(_ extent: inout Extent, _ axis: KeyPath<AxisPair, Extent>, _ low: SideBinding, _ high: SideBinding,
                     _ scale: AxisScale, _ position: AxisPosition, _ change: LayoutChange) {
        let (old, new) = change.extents(axis)
        func distance(_ side: SideBinding) -> Double? {
            guard refers(side.view, to: change) else { return side.kind == .min || side.kind == .max ? 0 : nil }
            switch side.kind {
            case .min: return new.start - old.start
            case .max: return new.end - old.end
            default: return nil
            }
        }
        // A side that isn't bound goes with the other.
        let before = extent
        switch (distance(low), distance(high)) {
        case (let start?, let end?):
            extent.start = before.start + start
            extent.length = before.end + end - extent.start
        case (let start?, nil): extent.start += start
        case (nil, let end?): extent.start += end
        case (nil, nil): break
        }
        if scale.ratio != 0, refers(scale.view, to: change) { extent.length = new.length * scale.ratio }
        if refers(position.view, to: change) {
            switch position.kind {
            case .none: break
            case .center: extent.start = new.start + (new.length - extent.length) / 2 + position.offset
            case .min: extent.start = new.start + position.offset
            case .max: extent.start = new.end - extent.length + position.offset
            default: extent.start += position.offset
            }
        }
    }
}
