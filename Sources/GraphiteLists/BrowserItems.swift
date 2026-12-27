// The items of a data browser: numbers a program gives them, in containers
// that are items themselves, some of them open and some selected. What an
// item shows is the program's to say; only its place is kept here.

/// Which clicks select what, as SetDataBrowserSelectionFlags has them.
public struct BrowserSelectionFlags: OptionSet, Hashable, Sendable {

    public var rawValue: UInt32

    public init(rawValue: UInt32) { self.rawValue = rawValue }

    /// Dragging from an item selects those it goes over.
    public static var dragSelects: Self { Self(rawValue: 1 << 0) }
    /// Never more than one item selected.
    public static var onlyOne: Self { Self(rawValue: 1 << 1) }
    /// Shift does what a plain click does.
    public static var resets: Self { Self(rawValue: 1 << 2) }
    public static var commandToggles: Self { Self(rawValue: 1 << 3) }
    /// Items apart from each other can't be selected together.
    public static var noDisjoint: Self { Self(rawValue: 1 << 4) }
    /// A plain click does what a Command one does.
    public static var alwaysExtends: Self { Self(rawValue: 1 << 5) }
    /// The last selected item can't be deselected by the user.
    public static var neverEmpty: Self { Self(rawValue: 1 << 6) }

    /// Those a new browser has.
    public static var initial: Self { [.dragSelects, .commandToggles] }
}

/// A data browser's items.
public final class BrowserItems {

    public typealias ID = UInt

    /// No item; as a container, the one that is shown.
    public static let none: ID = 0

    public enum SelectionChange: UInt32, Sendable { case add, assign, toggle, remove }

    public enum Direction: UInt32, Sendable { case up, down, left, right }

    /// The items a change selected and deselected, in their order.
    public struct Difference: Equatable, Sendable {
        public var selected: [ID] = []
        public var deselected: [ID] = []

        public init(selected: [ID] = [], deselected: [ID] = []) {
            self.selected = selected
            self.deselected = deselected
        }

        public var isEmpty: Bool { selected.isEmpty && deselected.isEmpty }
    }

    /// The container whose items are shown.
    public private(set) var root: ID

    private var contents: [ID: [ID]] = [:]
    private var containers: [ID: ID] = [:]
    private var opened: Set<ID> = []
    private var chosen: Set<ID> = []
    /// Where a selection extended by the user starts.
    private var pivot: ID?
    private var knownRows: [ID]?
    private var knownPlaces: [ID: Int]?

    public init(root: ID = BrowserItems.none) { self.root = root }

    private func forgetRows() {
        knownRows = nil
        knownPlaces = nil
    }

    // MARK: Places

    /// A container's own number: `none` is the one that is shown.
    public func container(_ id: ID) -> ID { id == Self.none ? root : id }

    /// Whether an item is in the browser. The container shown isn't one of
    /// its items.
    public func contains(_ id: ID) -> Bool { containers[id] != nil }

    /// The container an item is in.
    public func parent(of id: ID) -> ID? { containers[id] }

    public func children(of id: ID) -> [ID] { contents[container(id)] ?? [] }

    /// An item's items, and theirs, each before its own.
    public func descendants(of id: ID) -> [ID] {
        var found: [ID] = [], left = Array(children(of: id).reversed())
        while let next = left.popLast() {
            found.append(next)
            if let inner = contents[next] { left.append(contentsOf: inner.reversed()) }
        }
        return found
    }

    /// The items seen, from the top: those of an open container follow it.
    public var rows: [ID] {
        if let knownRows { return knownRows }
        // A closed container has no items.
        let rows = descendants(of: root)
        knownRows = rows
        return rows
    }

    public func row(of id: ID) -> Int? {
        if let knownPlaces { return knownPlaces[id] }
        var places: [ID: Int] = [:]
        for (row, each) in rows.enumerated() { places[each] = row }
        knownPlaces = places
        return places[id]
    }

    /// How many containers an item is in, not counting the one shown.
    public func depth(of id: ID) -> Int {
        var depth = 0, place = id
        while let outer = containers[place], outer != root {
            depth += 1
            place = outer
        }
        return depth
    }

    // MARK: Changes

    /// Puts items last in a container. Those already in the browser, and
    /// `none`, stay out; the ones that went in are answered.
    @discardableResult
    public func add(_ items: [ID], to container: ID) -> [ID] {
        let place = self.container(container)
        var added: [ID] = []
        for item in items where item != Self.none && item != root && containers[item] == nil {
            containers[item] = place
            added.append(item)
        }
        guard !added.isEmpty else { return [] }
        contents[place, default: []].append(contentsOf: added)
        forgetRows()
        return added
    }

    /// Takes items out of a container, and with them whatever they hold.
    /// All that went are answered, an item's items before it.
    @discardableResult
    public func remove(_ items: [ID], from container: ID) -> [ID] {
        let place = self.container(container)
        let gone = Set(items.filter { containers[$0] == place })
        guard !gone.isEmpty else { return [] }
        var removed: [ID] = []
        for item in children(of: place) where gone.contains(item) {
            removed.append(contentsOf: descendants(of: item).reversed())
            removed.append(item)
        }
        contents[place]?.removeAll { gone.contains($0) }
        for item in removed {
            containers[item] = nil
            contents[item] = nil
            opened.remove(item)
            chosen.remove(item)
            if pivot == item { pivot = nil }
        }
        forgetRows()
        return removed
    }

    /// Shows another container, with no items yet. All that went are
    /// answered.
    public func show(_ container: ID) -> [ID] {
        let removed = remove(children(of: root), from: root)
        contents[root] = nil
        opened.remove(root)
        root = container
        forgetRows()
        return removed
    }

    public func isOpen(_ id: ID) -> Bool { opened.contains(container(id)) }

    /// False if it was open already.
    @discardableResult
    public func open(_ id: ID) -> Bool { opened.insert(container(id)).inserted }

    /// Closes a container, whose items go; they are answered.
    @discardableResult
    public func close(_ id: ID) -> [ID] {
        let place = container(id)
        opened.remove(place)
        return remove(children(of: place), from: place)
    }

    /// Puts a container's items in order, leaving equal ones as they were.
    /// Whoever compares them may change the browser; what it changed isn't
    /// sorted.
    public func sort(_ id: ID, by isBefore: (ID, ID) -> Bool) {
        let place = container(id), old = children(of: place)
        guard old.count > 1 else { return }
        let sorted = old.enumerated().sorted { one, other in
            if isBefore(one.element, other.element) { return true }
            if isBefore(other.element, one.element) { return false }
            return one.offset < other.offset
        }
        guard contents[place] == old else { return }
        contents[place] = sorted.map(\.element)
        forgetRows()
    }

    /// Moves an item among those of its container, so that it is seen in a
    /// row. False if none of them could be there.
    public func move(_ id: ID, toRow row: Int) -> Bool {
        guard let place = containers[id], let now = self.row(of: id), rows.indices.contains(row) else { return false }
        guard now != row else { return true }
        let siblings = children(of: place)
        var order = siblings.filter { $0 != id }
        let old = siblings.firstIndex(of: id) ?? 0
        // The rows a sibling takes, with all it holds.
        func height(_ item: ID) -> Int { 1 + descendants(of: item).count }
        var top = self.row(of: siblings[0]) ?? 0
        for index in 0 ... order.count {
            if top == row {
                order.insert(id, at: index)
                contents[place] = order
                forgetRows()
                return index != old || now == row
            }
            if index < order.count { top += height(order[index]) }
        }
        return false
    }

    // MARK: The selection

    public func isSelected(_ id: ID) -> Bool { chosen.contains(id) }

    /// The selected items, in their order.
    public var selection: [ID] { chosen.isEmpty ? [] : rows.filter(chosen.contains) }

    /// The first and the last selected items.
    public var ends: (first: ID, last: ID)? {
        guard let first = selection.first, let last = selection.last else { return nil }
        return (first, last)
    }

    private func choose(_ new: Set<ID>) -> Difference {
        let old = chosen
        guard new != old else { return Difference() }
        chosen = new
        return Difference(selected: rows.filter { new.contains($0) && !old.contains($0) },
                          deselected: rows.filter { old.contains($0) && !new.contains($0) })
    }

    /// Changes the selection for the program. Numbers that are no items
    /// count for nothing.
    public func select(_ items: [ID], _ change: SelectionChange) -> Difference {
        let named = Set(items.filter(contains))
        if let last = items.last(where: named.contains), change != .remove { pivot = last }
        switch change {
        case .add: return choose(chosen.union(named))
        case .assign: return choose(named)
        case .toggle: return choose(chosen.symmetricDifference(named))
        case .remove: return choose(chosen.subtracting(named))
        }
    }

    /// The items from where the selection starts to another, both with it.
    private func span(to id: ID) -> Set<ID> {
        guard let end = row(of: id) else { return [] }
        let start = pivot.flatMap(row(of:)) ?? end
        return Set(rows[min(start, end) ... max(start, end)])
    }

    /// A click on an item, or on none. `canSelect` says which items may be
    /// selected.
    public func click(_ id: ID?, shift: Bool = false, command: Bool = false, flags: BrowserSelectionFlags,
                      canSelect: (ID) -> Bool = { _ in true }) -> Difference {
        guard let id, contains(id), canSelect(id) else {
            let keeps = shift || command || flags.contains(.neverEmpty) || flags.contains(.alwaysExtends)
            return keeps ? Difference() : choose([])
        }
        let one = flags.contains(.onlyOne)
        let toggles = (command && flags.contains(.commandToggles)) || (!shift && flags.contains(.alwaysExtends))
        if toggles, one || !flags.contains(.noDisjoint) {
            if chosen.contains(id) {
                guard chosen.count > 1 || !flags.contains(.neverEmpty) else { return Difference() }
                return choose(chosen.subtracting([id]))
            }
            pivot = id
            return choose(one ? [id] : chosen.union([id]))
        }
        if shift, !one, !flags.contains(.resets) {
            if pivot == nil { pivot = ends?.first ?? id }
            return choose(span(to: id).filter(canSelect))
        }
        pivot = id
        return choose([id])
    }

    /// The mouse went over an item after a click that selected.
    public func drag(to id: ID, flags: BrowserSelectionFlags, canSelect: (ID) -> Bool = { _ in true }) -> Difference {
        guard flags.contains(.dragSelects), contains(id), canSelect(id) else { return Difference() }
        if flags.contains(.onlyOne) {
            pivot = id
            return choose([id])
        }
        return choose(span(to: id).filter(canSelect))
    }

    /// Moves the selection to the item above or below it, or adds that one
    /// to it. With nothing selected, the first or the last item is.
    public func moveSelection(_ direction: Direction, extending: Bool, canSelect: (ID) -> Bool = { _ in true }) -> Difference {
        let rows = rows
        let found: ID?
        switch direction {
        case .up:
            let above = ends.flatMap { row(of: $0.first) } ?? rows.count
            found = rows[..<above].last(where: canSelect)
        case .down:
            let below = ends.flatMap { row(of: $0.last) } ?? -1
            found = rows[(below + 1)...].first(where: canSelect)
        case .left, .right:
            return Difference()
        }
        guard let found else { return Difference() }
        if extending { return choose(chosen.union([found])) }
        pivot = found
        return choose([found])
    }
}
