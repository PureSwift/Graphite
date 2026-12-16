// How far a scroll view's contents go, and where in them it is.

/// What a scrollable view answers of itself (kEventScrollableGetInfo).
public struct ScrollExtent: Hashable, Sendable {

    /// A way to go, as HIScrollViewNavigate has them.
    public struct Action: OptionSet, Sendable {
        public let rawValue: UInt32

        public init(rawValue: UInt32) { self.rawValue = rawValue }

        public static var top: Self { Self(rawValue: 1 << 0) }
        public static var bottom: Self { Self(rawValue: 1 << 1) }
        public static var left: Self { Self(rawValue: 1 << 2) }
        public static var right: Self { Self(rawValue: 1 << 3) }
        public static var pageUp: Self { Self(rawValue: 1 << 4) }
        public static var pageDown: Self { Self(rawValue: 1 << 5) }
        public static var pageLeft: Self { Self(rawValue: 1 << 6) }
        public static var pageRight: Self { Self(rawValue: 1 << 7) }
    }

    /// All there is, and what is seen of it at once.
    public var image: ViewSize
    public var view: ViewSize
    public var line: ViewSize
    public var origin: ViewPoint

    public init(image: ViewSize, view: ViewSize, line: ViewSize, origin: ViewPoint) {
        self.image = image
        self.view = view
        self.line = line
        self.origin = origin
    }

    /// The farthest there is to go.
    public var limit: ViewPoint { ViewPoint(x: max(0, image.width - view.width), y: max(0, image.height - view.height)) }

    /// Whether all of it is seen.
    public var fits: Bool { limit == .zero }

    /// Where an action goes. A page leaves a line of what was seen.
    public func origin(after action: Action) -> ViewPoint {
        let across = max(1, view.width - line.width), down = max(1, view.height - line.height), limit = limit
        var place = origin
        if action.contains(.pageUp) { place.y -= down }
        if action.contains(.pageDown) { place.y += down }
        if action.contains(.pageLeft) { place.x -= across }
        if action.contains(.pageRight) { place.x += across }
        if action.contains(.top) { place.y = 0 }
        if action.contains(.bottom) { place.y = limit.y }
        if action.contains(.left) { place.x = 0 }
        if action.contains(.right) { place.x = limit.x }
        return ViewPoint(x: min(max(0, place.x), limit.x), y: min(max(0, place.y), limit.y))
    }

    /// Whether an action goes anywhere.
    public func canNavigate(_ action: Action) -> Bool { origin(after: action) != origin }
}
