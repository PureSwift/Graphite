// QDRegionToRects: a region broken into rectangles, in the order a caller can
// copy them in without one covering another's source.

import GraphiteCore

/// The sides a region's rectangles are given from: from the bottom up, from
/// the right, or, with neither, from the top and the left.
public struct RegionDirection: OptionSet, Hashable, Sendable {

    public let rawValue: Int32

    public init(rawValue: Int32) { self.rawValue = rawValue }

    public static var fromTop: RegionDirection { RegionDirection(rawValue: 1 << 0) }
    public static var fromBottom: RegionDirection { RegionDirection(rawValue: 1 << 1) }
    public static var fromLeft: RegionDirection { RegionDirection(rawValue: 1 << 2) }
    public static var fromRight: RegionDirection { RegionDirection(rawValue: 1 << 3) }
}

public extension Region {

    /// The region's rectangles, band by band from the side asked for, and
    /// across each band from the other.
    func rectangles(from direction: RegionDirection) -> [Rect] {
        let fromBottom = direction.contains(.fromBottom) && !direction.contains(.fromTop)
        let fromRight = direction.contains(.fromRight) && !direction.contains(.fromLeft)
        return rectangles.sorted { a, b in
            if a.top != b.top { return fromBottom ? a.top > b.top : a.top < b.top }
            return fromRight ? a.left > b.left : a.left < b.left
        }
    }
}
