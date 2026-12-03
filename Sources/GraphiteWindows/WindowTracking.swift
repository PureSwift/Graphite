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
        window.moveStructure(h: structure.left &+ offset.h, v: structure.top &+ offset.v)
    }
}
