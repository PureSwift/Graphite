// How tall the rows of a data browser are, and where that puts them.

public struct BrowserRows: Sendable {

    public typealias ID = BrowserItems.ID

    /// How tall a row with no height of its own is.
    public var commonHeight = 22

    /// Whether rows can have heights of their own.
    public var variesHeights = false

    /// Whether a container opens by growing taller instead of showing rows:
    /// then its own height counts only while it is open.
    public var expandsRows = false

    private var heights: [ID: Int] = [:]

    public init() {}

    public mutating func setHeight(_ height: Int, of id: ID) { heights[id] = height }

    /// The items are gone, and their heights with them.
    public mutating func forget(_ items: [ID]) {
        guard !heights.isEmpty else { return }
        for item in items { heights[item] = nil }
    }

    public func height(of id: ID, isOpen: Bool) -> Int {
        guard variesHeights, let own = heights[id], isOpen || !expandsRows else { return commonHeight }
        return own
    }

    private var isUniform: Bool { !variesHeights || heights.isEmpty }

    /// Where a row starts, from the top of the first; after the last, where
    /// they end.
    public func top(ofRow row: Int, in items: BrowserItems) -> Int {
        if isUniform { return row * commonHeight }
        return items.rows.prefix(row).reduce(0) { $0 + height(of: $1, isOpen: items.isOpen($1)) }
    }

    public func totalHeight(of items: BrowserItems) -> Int { top(ofRow: items.rows.count, in: items) }

    /// The row a distance from the top is in.
    public func row(at y: Int, in items: BrowserItems) -> Int? {
        guard y >= 0 else { return nil }
        let rows = items.rows
        if isUniform {
            guard commonHeight > 0, y / commonHeight < rows.count else { return nil }
            return y / commonHeight
        }
        var bottom = 0
        return rows.firstIndex { bottom += height(of: $0, isOpen: items.isOpen($0)); return y < bottom }
    }

    /// Where to scroll to, along one axis, for something to be seen: as
    /// little as will do, or with it in the middle. Its start is seen if all
    /// of it can't be.
    public static func origin(showing start: Int, length: Int, from origin: Int, seen: Int, all: Int, centered: Bool) -> Int {
        var place = origin
        if centered {
            place = start - (seen - length) / 2
        } else {
            if start + length > place + seen { place = start + length - seen }
            if start < place || length > seen { place = start }
        }
        return min(max(0, place), max(0, all - seen))
    }
}
