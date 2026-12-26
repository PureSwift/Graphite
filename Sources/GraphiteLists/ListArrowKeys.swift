// The arrow keys in a list: the selection moves one cell, to no further
// than the last, and the list scrolls just enough to show it.

import GraphiteCore

extension ListTable {

    /// Selects the cell next to the selection and no other: next to its
    /// first cell going up or left, and its last going down or right. With
    /// nothing selected, the first cell. The cell selected, or nil in a
    /// list with none.
    @discardableResult
    public mutating func moveSelection(rows: Int16, columns: Int16) -> Point? {
        guard let first = cells.first else { return nil }
        let selected = cells.filter { isSelected($0) }
        var target = first
        if let from = rows < 0 || columns < 0 ? selected.first : selected.last {
            target = Point(v: min(max(from.v &+ rows, bounds.top), bounds.bottom - 1),
                           h: min(max(from.h &+ columns, bounds.left), bounds.right - 1))
        }
        select { $0 == target }
        return target
    }
}

extension ListLayout {

    /// The origin that shows a cell whole, scrolled as little as can be; a
    /// cell larger than the view shows its top and left.
    public func origin(showing cell: Point, in table: Rect) -> Point {
        func along(_ cell: Int16, _ origin: Int16, _ full: Int) -> Int16 {
            if cell < origin { return cell }
            return Int16(clamping: max(Int(origin), Int(cell) - max(full, 1) + 1))
        }
        return clamped(Point(v: along(cell.v, origin.v, fullRows), h: along(cell.h, origin.h, fullColumns)), in: table)
    }
}
