// The list a combo box discloses.

/// An HIComboBox's items, numbered from 0, and its attributes.
public struct ComboBoxList: Sendable {

    public struct Attributes: OptionSet, Sendable {
        public let rawValue: UInt32

        public init(rawValue: UInt32) { self.rawValue = rawValue }

        /// What is typed is finished with an item that starts with it.
        public static var completes: Self { Self(rawValue: 1 << 0) }
        /// The list is shown as the user types.
        public static var discloses: Self { Self(rawValue: 1 << 1) }
        public static var sorts: Self { Self(rawValue: 1 << 2) }
        /// The list is as large as its items need.
        public static var sizesList: Self { Self(rawValue: 1 << 3) }
    }

    public private(set) var items: [String] = []
    public private(set) var attributes: Attributes

    public init(_ items: [String] = [], attributes: Attributes = []) {
        self.attributes = attributes
        self.items = items
        sort()
    }

    private mutating func sort() {
        guard attributes.contains(.sorts) else { return }
        items.sort { Self.folded($0) < Self.folded($1) }
    }

    private static func folded(_ text: String) -> String { text.lowercased() }

    /// Puts an item before the one at an index, or last if there is none
    /// there; in its place if the list sorts itself. Its index.
    @discardableResult
    public mutating func insert(_ item: String, at index: Int) -> Int {
        var place = items.indices.contains(index) ? index : items.count
        if attributes.contains(.sorts) {
            place = items.firstIndex { Self.folded(item) < Self.folded($0) } ?? items.count
        }
        items.insert(item, at: place)
        return place
    }

    @discardableResult
    public mutating func append(_ item: String) -> Int { insert(item, at: items.count) }

    /// False if there is no item at the index.
    @discardableResult
    public mutating func remove(at index: Int) -> Bool {
        guard items.indices.contains(index) else { return false }
        items.remove(at: index)
        return true
    }

    public mutating func change(set: Attributes, clear: Attributes) {
        attributes = attributes.union(set).subtracting(clear)
        sort()
    }

    /// The item that finishes what has been typed, if it is to be finished.
    public func completion(of typed: String) -> String? {
        guard attributes.contains(.completes), !typed.isEmpty else { return nil }
        let start = Self.folded(typed)
        return items.first { Self.folded($0).hasPrefix(start) }
    }
}
