// Where a scroll view's contents and its scroll bars go.

/// The places in a scroll view, in its own coordinates: a scroll bar along
/// the right and one along the bottom, and what scrolls in the rest.
public struct ScrollLayout: Hashable, Sendable {

    /// kHIScrollViewOptions…: the bars a scroll view has.
    public struct Options: OptionSet, Hashable, Sendable {
        public let rawValue: UInt32
        public init(rawValue: UInt32) { self.rawValue = rawValue }
        public static var vertical: Self { Self(rawValue: 1 << 0) }
        public static var horizontal: Self { Self(rawValue: 1 << 1) }
        /// The corner is left for a window's grow box, whichever bars show.
        public static var allowsGrow: Self { Self(rawValue: 1 << 2) }
        public static var fillsGrowArea: Self { Self(rawValue: 1 << 3) }
        public static var disablesSmoothScrolling: Self { Self(rawValue: 1 << 4) }
        /// Every option there is.
        public static var all: Self { Self(rawValue: 31) }
    }

    public var content: ViewRect
    /// Each bar's place; nil for one that isn't shown.
    public var verticalBar: ViewRect?
    public var horizontalBar: ViewRect?

    /// Lays out a scroll view of a size. With `image`, the size of all there
    /// is to scroll, a bar is hidden when nothing is out of sight its way;
    /// one bar can take the room that makes the other needed. Without it,
    /// every bar asked for shows.
    public init(size: ViewSize, options: Options, hidingFor image: ViewSize? = nil, barWidth: Double = 15) {
        var isTall = options.contains(.vertical), isWide = options.contains(.horizontal)
        if let image {
            let hasVertical = isTall, hasHorizontal = isWide
            isTall = hasVertical && image.height > size.height
            isWide = hasHorizontal && image.width > size.width - (isTall ? barWidth : 0)
            if isWide, !isTall { isTall = hasVertical && image.height > size.height - barWidth }
        }
        // A bar in a view smaller than it is takes all there is.
        let right = isTall ? min(barWidth, max(0, size.width)) : 0, bottom = isWide ? min(barWidth, max(0, size.height)) : 0
        let width = max(0, size.width - right), height = max(0, size.height - bottom)
        content = ViewRect(x: 0, y: 0, width: width, height: height)
        let grow = options.contains(.allowsGrow) ? barWidth : 0
        if isTall { verticalBar = ViewRect(x: width, y: 0, width: right, height: max(0, size.height - max(bottom, grow))) }
        if isWide { horizontalBar = ViewRect(x: 0, y: height, width: max(0, size.width - max(right, grow)), height: bottom) }
    }
}

public extension ScrollExtent {

    /// Where some lines across and down go, back for negative ones.
    func origin(afterLinesAcross across: Double, down: Double) -> ViewPoint {
        ViewPoint(x: min(max(0, origin.x + across * line.width), limit.x), y: min(max(0, origin.y + down * line.height), limit.y))
    }
}
