// Mouse tracking in a window's frame: TrackGoAway, TrackBox and DragWindow.
// The classic calls looped while the button was down; here the host has the
// loop. It gives the tracker each mouse position, and the one the button was
// released at, in global coordinates. Compared with Mac OS 9.2.2 in
// ReferenceTests/Retro68 (TrackingCapture.c).

import GraphiteCore

extension Window {

    /// TrackGoAway and TrackBox: whether the pointer is on a box of the
    /// frame, so that the box draws pressed, and, where the button is
    /// released, whether that chooses it.
    public func isTracking(_ box: WindowRegion, at point: Point) -> Bool {
        region(box).contains(point)
    }
}

/// DragWindow: a window following the pointer from where its title bar was
/// pressed, within a limit.
public struct WindowDrag {

    public let window: Window

    /// Where the button was pressed.
    public let start: Point

    /// DragWindow's boundsRect: where the pointer has to be released for the
    /// window to move.
    public let limit: Rect

    public init(window: Window, start: Point, limit: Rect) {
        self.window = window
        self.start = start
        self.limit = limit
    }

    /// How far the outline is from the window with the pointer at a point;
    /// nil outside the limit, where there is no outline.
    public func offset(at point: Point) -> Point? {
        limit.contains(point) ? point - start : nil
    }

    /// The button's release: inside the limit the window moves as far as the
    /// pointer did, outside it stays. With `select`, which DragWindow does
    /// without the Command key, the window is selected too.
    public func end(at point: Point, select: Bool = true) {
        if select { window.select() }
        guard let offset = offset(at: point), offset != .zero else { return }
        let structure = window.structureBounds
        window.changingBounds(for: .drag) {
            window.moveStructure(h: structure.left &+ offset.h, v: structure.top &+ offset.v)
        }
    }
}

/// DragGrayRgn's constraint on which way an outline may move.
public enum DragAxis: Int16, Sendable {
    /// Both ways.
    case none = 0
    /// Only across.
    case horizontal = 1
    /// Only up and down.
    case vertical = 2
}

/// DragGrayRgn and DragTheRgn: an outline that follows the mouse from a
/// start. The point that follows the mouse stops at the edges of the
/// limit; outside the slop the outline is gone, and letting go there
/// moves nothing.
public struct RegionDrag: Sendable {

    public let start: Point
    /// Where the following point may go; nil for anywhere.
    public let limit: Rect?
    /// Where the mouse may be for the drag to count; nil for anywhere.
    public let slop: Rect?
    public let axis: DragAxis

    public init(start: Point, limit: Rect? = nil, slop: Rect? = nil, axis: DragAxis = .none) {
        self.start = start
        self.limit = limit
        self.slop = slop
        self.axis = axis
    }

    /// How far the outline has moved with the mouse at a point, or nil
    /// when the mouse is outside the slop and the outline isn't shown.
    public func offset(at point: Point) -> Point? {
        if let slop, !slop.contains(point) { return nil }
        var followed = point
        if let limit, !limit.isEmpty {
            followed.h = min(max(followed.h, limit.left), limit.right - 1)
            followed.v = min(max(followed.v, limit.top), limit.bottom - 1)
        }
        var moved = followed - start
        switch axis {
        case .none: break
        case .horizontal: moved.v = 0
        case .vertical: moved.h = 0
        }
        return moved
    }

    /// What DragGrayRgn answers for a release at a point: the vertical
    /// distance in the high word and the horizontal in the low, or
    /// 0x8000 in both when the release was outside the slop.
    public func result(at point: Point) -> Int32 {
        guard let moved = offset(at: point) else { return Int32(bitPattern: 0x8000_8000) }
        return Int32(bitPattern: UInt32(UInt16(bitPattern: moved.v)) << 16 | UInt32(UInt16(bitPattern: moved.h)))
    }
}

/// GrowWindow and ResizeWindow: a window's content sized by the pointer
/// dragging its grow box from where it was pressed, within limits.
public struct WindowGrow {

    public let window: Window

    /// Where the button was pressed.
    public let start: Point

    /// GrowWindow's sizeRect: its left and top are the smallest width and
    /// height, its right and bottom the largest.
    public let limits: Rect

    /// The content's size when the button was pressed.
    public let startSize: Point

    public init(window: Window, start: Point, limits: Rect) {
        self.window = window
        self.start = start
        self.limits = limits
        let content = window.uncollapsedContentBounds
        startSize = Point(v: Int16(content.height), h: Int16(content.width))
    }

    /// The content's size, height in v and width in h, with the pointer at
    /// a point: the size it was pressed at grown by as far as the pointer
    /// moved, held within the limits and never under 1.
    public func size(at point: Point) -> Point {
        let offset = point - start
        func limited(_ value: Int, _ smallest: Int16, _ largest: Int16) -> Int16 {
            let upper = max(Int(largest), 1)
            return Int16(min(max(value, Int(smallest), 1), upper))
        }
        return Point(v: limited(Int(startSize.v) + Int(offset.v), limits.top, limits.bottom),
                     h: limited(Int(startSize.h) + Int(offset.h), limits.left, limits.right))
    }

    /// GrowWindow's result for a release at a point: the new height in the
    /// high word and width in the low, or 0 when the size is what it was.
    public func result(at point: Point) -> Int32 {
        let size = size(at: point)
        guard size != startSize else { return 0 }
        return Int32(bitPattern: UInt32(UInt16(bitPattern: size.v)) << 16 | UInt32(UInt16(bitPattern: size.h)))
    }

    /// ResizeWindow: the window takes the size, its top left staying put.
    /// Whether the size changed.
    @discardableResult
    public func end(at point: Point) -> Bool {
        let size = size(at: point)
        guard size != startSize else { return false }
        window.changingBounds(for: .resize) { window.size(width: size.h, height: size.v) }
        let content = window.uncollapsedContentBounds
        return content.height != Int(startSize.v) || content.width != Int(startSize.h)
    }
}
