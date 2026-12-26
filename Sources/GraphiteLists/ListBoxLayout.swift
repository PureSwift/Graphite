// How a list fills a list box control: a frame a pixel wide around its
// cells and scroll bars. A box that sizes itself is as high as whole cells.

import GraphiteCore

/// Where a list's cells and scroll bars go in a list box.
public struct ListBoxLayout: Hashable, Sendable {

    /// How wide a list's scroll bar is beside its cells.
    public static let scrollBarWidth: Int16 = 15

    static let frame: Int16 = 1

    /// The control's rectangle.
    public var bounds: Rect

    public var hasHorizontalBar: Bool

    public var hasVerticalBar: Bool

    public init(bounds: Rect, hasHorizontalBar: Bool, hasVerticalBar: Bool) {
        self.bounds = bounds
        self.hasHorizontalBar = hasHorizontalBar
        self.hasVerticalBar = hasVerticalBar
    }

    private var width: Int16 { Self.frame * 2 + (hasVerticalBar ? Self.scrollBarWidth : 0) }

    private var height: Int16 { Self.frame * 2 + (hasHorizontalBar ? Self.scrollBarWidth : 0) }

    /// The rectangle the cells show in, empty in a box with no room.
    public var view: Rect {
        let top = bounds.top &+ Self.frame, left = bounds.left &+ Self.frame
        return Rect(top: top, left: left, bottom: max(top, bounds.bottom &- (height - Self.frame)),
                    right: max(left, bounds.right &- (width - Self.frame)))
    }

    /// The box made only as high as the whole cells it has room for, and
    /// one at least.
    public func fitted(toCellHeight cell: Int16) -> Rect {
        guard cell > 0 else { return bounds }
        let rows = max(Int(view.height) / Int(cell), 1)
        var fitted = bounds
        fitted.bottom = Int16(clamping: Int(bounds.top) + Int(height) + rows * Int(cell))
        return fitted
    }
}
