// A window moving or taking another size, for a host that lets the program
// have its say before and tells it after.

import GraphiteCore

/// A change of a window's content bounds, in global coordinates.
public struct WindowBoundsChange: Hashable, Sendable {

    /// What the window moves or is sized for.
    public enum Reason: Hashable, Sendable {
        /// A call gives it other bounds.
        case call
        /// The user drags it.
        case drag
        /// The user drags its grow box.
        case resize
        /// It zooms.
        case zoom
    }

    public var reason: Reason

    /// The bounds before the drag, resize or zoom this is a part of began.
    public var original: Rect

    /// The bounds until this change.
    public var previous: Rect

    /// The bounds it has after.
    public var current: Rect

    public init(reason: Reason = .call, original: Rect, previous: Rect, current: Rect) {
        self.reason = reason
        self.original = original
        self.previous = previous
        self.current = current
    }

    /// Whether the top left corner is elsewhere.
    public var isMoved: Bool { previous.topLeft != current.topLeft }

    /// Whether the width or the height is another.
    public var isSized: Bool { previous.width != current.width || previous.height != current.height }
}

extension Window {

    /// Does something to the window's bounds on behalf of a drag, a resize or
    /// a zoom: the changes it makes are reported as parts of it.
    public func changingBounds<Result>(for reason: WindowBoundsChange.Reason, _ body: () -> Result) -> Result {
        let outer = boundsReason
        boundsReason = outer ?? (reason, uncollapsedContentBounds)
        defer { boundsReason = outer }
        return body()
    }
}
