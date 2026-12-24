// A list's table: rows and columns of cells, each holding bytes the
// program gives it and a selected flag. A cell is named by a point whose v
// is its row and h its column, counted from the table's top-left cell,
// which need not be 0,0. Rows can be added before columns exist; cells are
// reachable once there are both.

import GraphiteCore

/// The cells of a list, their bytes and which of them are selected.
public struct ListTable: Hashable, Sendable {

    /// The rows (top to bottom) and columns (left to right) the table has.
    public private(set) var bounds: Rect

    private var data: [[UInt8]]

    private var selection: [Bool]

    /// A table of empty, unselected cells; a bounds whose bottom or right
    /// is before its top or left has no rows or no columns.
    public init(bounds: Rect) {
        var bounds = bounds
        bounds.bottom = max(bounds.bottom, bounds.top)
        bounds.right = max(bounds.right, bounds.left)
        self.bounds = bounds
        let count = Int(bounds.bottom - bounds.top) * Int(bounds.right - bounds.left)
        data = Array(repeating: [], count: count)
        selection = Array(repeating: false, count: count)
    }

    public var rows: Int { Int(bounds.bottom - bounds.top) }

    public var columns: Int { Int(bounds.right - bounds.left) }

    /// Whether the table has a cell there.
    public func contains(_ cell: Point) -> Bool {
        cell.v >= bounds.top && cell.v < bounds.bottom && cell.h >= bounds.left && cell.h < bounds.right
    }

    /// Every cell, a row after another.
    public var cells: [Point] {
        (bounds.top ..< bounds.bottom).flatMap { v in (bounds.left ..< bounds.right).map { h in Point(v: v, h: h) } }
    }

    private func index(_ cell: Point) -> Int? {
        guard contains(cell) else { return nil }
        return Int(cell.v - bounds.top) * columns + Int(cell.h - bounds.left)
    }

    // MARK: Rows and columns

    /// Puts rows in before a row, or after the last for a row past the
    /// end, and answers the first new row. Cells below move down.
    @discardableResult
    public mutating func insertRows(_ count: Int, at row: Int16) -> Int16 {
        let row = min(max(row, bounds.top), bounds.bottom)
        guard count > 0, rows + count <= Int(Int16.max) else { return row }
        reshape(rows: rows + count, columns: columns) { cell in
            cell.v >= row ? Point(v: cell.v + Int16(count), h: cell.h) : cell
        }
        return row
    }

    /// Puts columns in before a column, or after the last, and answers the
    /// first new column.
    @discardableResult
    public mutating func insertColumns(_ count: Int, at column: Int16) -> Int16 {
        let column = min(max(column, bounds.left), bounds.right)
        guard count > 0, columns + count <= Int(Int16.max) else { return column }
        reshape(rows: rows, columns: columns + count) { cell in
            cell.h >= column ? Point(v: cell.v, h: cell.h + Int16(count)) : cell
        }
        return column
    }

    /// Takes rows out from a row on, as many as there are; a count of 0
    /// takes them all.
    public mutating func removeRows(_ count: Int, at row: Int16) {
        var (row, count) = (row, count)
        if count == 0 { (row, count) = (bounds.top, rows) }
        guard count > 0, row >= bounds.top, row < bounds.bottom else { return }
        count = min(count, Int(bounds.bottom - row))
        let end = row + Int16(count)
        reshape(rows: rows - count, columns: columns) { cell in
            cell.v < row ? cell : cell.v < end ? nil : Point(v: cell.v - Int16(count), h: cell.h)
        }
    }

    /// Takes columns out from a column on; a count of 0 takes them all.
    public mutating func removeColumns(_ count: Int, at column: Int16) {
        var (column, count) = (column, count)
        if count == 0 { (column, count) = (bounds.left, columns) }
        guard count > 0, column >= bounds.left, column < bounds.right else { return }
        count = min(count, Int(bounds.right - column))
        let end = column + Int16(count)
        reshape(rows: rows, columns: columns - count) { cell in
            cell.h < column ? cell : cell.h < end ? nil : Point(v: cell.v, h: cell.h - Int16(count))
        }
    }

    private mutating func reshape(rows: Int, columns: Int, moving: (Point) -> Point?) {
        let old = self
        bounds.bottom = bounds.top + Int16(rows)
        bounds.right = bounds.left + Int16(columns)
        data = Array(repeating: [], count: rows * columns)
        selection = Array(repeating: false, count: rows * columns)
        for cell in old.cells {
            guard let to = moving(cell), let index = index(to), let from = old.index(cell) else { continue }
            data[index] = old.data[from]
            selection[index] = old.selection[from]
        }
    }

    // MARK: Data

    /// A cell's bytes; nil for a cell the table doesn't have.
    public func bytes(at cell: Point) -> [UInt8]? {
        index(cell).map { data[$0] }
    }

    /// Gives a cell new bytes; false for a cell the table doesn't have.
    @discardableResult
    public mutating func setBytes(_ bytes: [UInt8], at cell: Point) -> Bool {
        guard let index = index(cell), bytes.count <= Int(Int16.max) else { return false }
        data[index] = bytes
        return true
    }

    /// Adds bytes after a cell's; false if there is no such cell or it would
    /// hold more than 32,767.
    @discardableResult
    public mutating func appendBytes(_ bytes: [UInt8], to cell: Point) -> Bool {
        guard let index = index(cell), data[index].count + bytes.count <= Int(Int16.max) else { return false }
        data[index] += bytes
        return true
    }

    /// Every cell's bytes, one cell's after another's, a row after another.
    public var allBytes: [UInt8] { data.flatMap { $0 } }

    /// Where a cell's bytes start in `allBytes`.
    public func offset(of cell: Point) -> Int? {
        guard let index = index(cell) else { return nil }
        return data[..<index].reduce(0) { $0 + $1.count }
    }

    // MARK: Walking and searching

    /// The cell after one: along its row (`horizontally`), down its column
    /// (`vertically`), or along and then on to the next row's first cell
    /// (both). Nil past the last, or with neither.
    public func cell(after cell: Point, horizontally: Bool, vertically: Bool) -> Point? {
        var next = cell
        if horizontally {
            next.h += 1
            if next.h >= bounds.right {
                guard vertically else { return nil }
                next = Point(v: next.v + 1, h: bounds.left)
            }
        } else if vertically {
            next.v += 1
        } else {
            return nil
        }
        return contains(next) ? next : nil
    }

    /// The cells from one on, a row after another; from the first cell for
    /// one above or left of the table.
    public func cells(from start: Point) -> [Point] {
        var start = start
        if start.v < bounds.top { start = Point(v: bounds.top, h: bounds.left) }
        if start.h < bounds.left { start.h = bounds.left }
        return cells.filter { $0.v > start.v || ($0.v == start.v && $0.h >= start.h) }
    }

    /// The first cell from one on whose bytes match.
    public func search(from start: Point, where matches: ([UInt8]) -> Bool) -> Point? {
        cells(from: start).first { matches(bytes(at: $0) ?? []) }
    }

    /// The standard comparison: the same bytes, letters a to z matching
    /// their capitals.
    public static func standardMatch(_ cell: [UInt8], _ wanted: [UInt8]) -> Bool {
        func folded(_ byte: UInt8) -> UInt8 { (0x61 ... 0x7A).contains(byte) ? byte - 0x20 : byte }
        return cell.count == wanted.count && zip(cell, wanted).allSatisfy { folded($0) == folded($1) }
    }

    // MARK: Selection

    public func isSelected(_ cell: Point) -> Bool {
        index(cell).map { selection[$0] } ?? false
    }

    /// Selects a cell or not; true when that changed it.
    @discardableResult
    public mutating func setSelected(_ selected: Bool, _ cell: Point) -> Bool {
        guard let index = index(cell), selection[index] != selected else { return false }
        selection[index] = selected
        return true
    }

    /// The first selected cell from one on.
    public func firstSelected(from start: Point) -> Point? {
        cells(from: start).first { isSelected($0) }
    }

    /// Selects exactly the cells a test picks, and answers those changed.
    @discardableResult
    public mutating func select(where picked: (Point) -> Bool) -> [Point] {
        cells.filter { setSelected(picked($0), $0) }
    }
}
