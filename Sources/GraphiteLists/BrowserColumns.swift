// The columns of a data browser's list: how wide each is, and which one the
// items are in order of.

/// Which way a column's items are in order, as DataBrowserSortOrder.
public enum BrowserSortOrder: UInt16, Sendable { case undefined, increasing, decreasing }

/// One property of the items, shown in a column.
public struct BrowserColumn: Hashable, Sendable {

    public typealias ID = UInt

    public let id: ID
    /// What it shows: text, icons and so on.
    public var type: UInt32
    public var flags: UInt32
    public var title: String
    /// How far right of its place the title is.
    public var titleOffset: Int
    public var minimumWidth: Int
    public var maximumWidth: Int
    public var order: BrowserSortOrder
    /// Its own width; nil if it has the width all columns do.
    public fileprivate(set) var ownWidth: Int?

    public init(id: ID, type: UInt32, flags: UInt32 = 0, title: String = "", titleOffset: Int = 0,
                minimumWidth: Int = 0, maximumWidth: Int = Int(UInt16.max), order: BrowserSortOrder = .increasing) {
        self.id = id
        self.type = type
        self.flags = flags
        self.title = title
        self.titleOffset = titleOffset
        self.minimumWidth = minimumWidth
        self.maximumWidth = max(minimumWidth, maximumWidth)
        self.order = order
    }

    func limited(_ width: Int) -> Int { min(max(minimumWidth, width), max(minimumWidth, maximumWidth)) }
}

/// A list's columns, from the left.
public struct BrowserColumns: Sendable {

    public private(set) var all: [BrowserColumn] = []

    /// How wide a column with no width of its own is, within its limits.
    public var commonWidth = 100

    /// Whether columns can have widths of their own.
    public var variesWidths = true

    public init() {}

    public subscript(_ id: BrowserColumn.ID) -> BrowserColumn? {
        get { all.first { $0.id == id } }
        set {
            guard let place = position(of: id), let newValue, newValue.id == id else { return }
            all[place] = newValue
        }
    }

    public func position(of id: BrowserColumn.ID) -> Int? { all.firstIndex { $0.id == id } }

    /// Puts a column in a place, or last if there is none such. False if
    /// there is a column of that property already.
    @discardableResult
    public mutating func insert(_ column: BrowserColumn, at position: Int) -> Bool {
        guard self.position(of: column.id) == nil else { return false }
        all.insert(column, at: all.indices.contains(position) ? position : all.count)
        return true
    }

    @discardableResult
    public mutating func remove(_ id: BrowserColumn.ID) -> Bool {
        guard let place = position(of: id) else { return false }
        all.remove(at: place)
        return true
    }

    /// Moves a column to a place, or last if there is none such.
    @discardableResult
    public mutating func move(_ id: BrowserColumn.ID, to position: Int) -> Bool {
        guard let place = self.position(of: id) else { return false }
        let column = all.remove(at: place)
        all.insert(column, at: all.indices.contains(position) ? position : all.count)
        return true
    }

    // MARK: Widths

    public func width(of column: BrowserColumn) -> Int {
        variesWidths ? column.limited(column.ownWidth ?? commonWidth) : commonWidth
    }

    public func width(of id: BrowserColumn.ID) -> Int? { self[id].map(width(of:)) }

    /// Gives a column a width of its own, within its limits.
    @discardableResult
    public mutating func setWidth(_ width: Int, of id: BrowserColumn.ID) -> Bool {
        guard let place = position(of: id) else { return false }
        all[place].ownWidth = all[place].limited(width)
        return true
    }

    public var totalWidth: Int { all.reduce(0) { $0 + width(of: $1) } }

    /// Where a column starts, from the left of the first.
    public func left(of id: BrowserColumn.ID) -> Int? {
        position(of: id).map { all[..<$0].reduce(0) { $0 + width(of: $1) } }
    }

    /// The column a distance from the left is in.
    public func column(at x: Int) -> BrowserColumn? {
        guard x >= 0 else { return nil }
        var right = 0
        return all.first { right += width(of: $0); return x < right }
    }

    /// Fits the columns in a width. Room left over goes to the first, up to
    /// its limit, then to the next; what is missing is taken from the last,
    /// down to its limit, then from the one before.
    public mutating func fit(in width: Int) {
        var left = width - totalWidth
        for place in left > 0 ? Array(all.indices) : all.indices.reversed() where left != 0 {
            let now = self.width(of: all[place]), new = all[place].limited(now + left)
            all[place].ownWidth = new
            left -= new - now
        }
    }
}
