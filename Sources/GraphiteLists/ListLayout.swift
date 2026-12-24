// Where a list's cells show: the view is a rectangle cells of one size
// tile, starting from the cell scrolled to its top-left corner. The last
// row and column in view may show in part. Scrolling stops once the last
// full page of rows or columns is in view.

import GraphiteCore

/// A list's view rectangle, cell size and scroll position.
public struct ListLayout: Hashable, Sendable {

    /// The rectangle the cells are drawn in.
    public var view: Rect

    /// Each cell's height (v) and width (h).
    public var cellSize: Point

    /// The cell at the view's top-left corner.
    public var origin: Point

    public init(view: Rect, cellSize: Point, origin: Point) {
        self.view = view
        self.cellSize = cellSize
        self.origin = origin
    }

    /// The cell size a list gets when the program gives none: a line of
    /// text high, and the view's width shared among the columns.
    public static func defaultCellSize(_ size: Point, view: Rect, columns: Int, lineHeight: Int16) -> Point {
        var size = size
        if size.v <= 0 { size.v = lineHeight > 0 ? lineHeight : 16 }
        if size.h <= 0 { size.h = Int16(clamping: Int(view.right - view.left) / max(columns, 1)) }
        if size.h <= 0 { size.h = 1 }
        return size
    }

    private var height: Int { max(Int(cellSize.v), 1) }

    private var width: Int { max(Int(cellSize.h), 1) }

    /// How many rows and columns fit wholly in the view.
    public var fullRows: Int { max(Int(view.bottom - view.top) / height, 0) }

    public var fullColumns: Int { max(Int(view.right - view.left) / width, 0) }

    /// The furthest a table's cells can be scrolled, in rows and columns:
    /// 0 when they all fit.
    public func scrollLimit(_ table: Rect) -> Point {
        Point(v: Int16(max(Int(table.bottom - table.top) - fullRows, 0)),
              h: Int16(max(Int(table.right - table.left) - fullColumns, 0)))
    }

    /// An origin kept to the table's cells, no further than the limit.
    public func clamped(_ origin: Point, in table: Rect) -> Point {
        let limit = scrollLimit(table)
        return Point(v: min(max(origin.v, table.top), table.top + limit.v),
                     h: min(max(origin.h, table.left), table.left + limit.h))
    }

    /// The cells that show, a part of one included.
    public func visible(in table: Rect) -> Rect {
        let rows = (Int(view.bottom - view.top) + height - 1) / height
        let columns = (Int(view.right - view.left) + width - 1) / width
        return Rect(top: origin.v, left: origin.h,
                    bottom: Int16(min(Int(origin.v) + rows, Int(table.bottom))),
                    right: Int16(min(Int(origin.h) + columns, Int(table.right))))
    }

    /// A cell's rectangle, outside the view for a cell scrolled away.
    public func rect(of cell: Point) -> Rect {
        let left = Int(view.left) + Int(cell.h - origin.h) * width
        let top = Int(view.top) + Int(cell.v - origin.v) * height
        return Rect(top: Int16(clamping: top), left: Int16(clamping: left),
                    bottom: Int16(clamping: top + height), right: Int16(clamping: left + width))
    }

    /// The cell a point in the view is over; nil outside the view.
    public func cell(at point: Point) -> Point? {
        guard point.v >= view.top, point.v < view.bottom, point.h >= view.left, point.h < view.right else { return nil }
        return Point(v: origin.v + Int16((Int(point.v) - Int(view.top)) / height),
                     h: origin.h + Int16((Int(point.h) - Int(view.left)) / width))
    }

    /// A point brought inside the view, for following a drag past its edges.
    public func pinned(_ point: Point) -> Point {
        Point(v: min(max(point.v, view.top), max(view.bottom - 1, view.top)),
              h: min(max(point.h, view.left), max(view.right - 1, view.left)))
    }

    /// Which way a drag outside the view scrolls: -1, 0 or 1 rows (v) and
    /// columns (h).
    public func dragScroll(_ point: Point) -> Point {
        Point(v: point.v < view.top ? -1 : point.v >= view.bottom ? 1 : 0,
              h: point.h < view.left ? -1 : point.h >= view.right ? 1 : 0)
    }

    /// Whether a cell shows whole in the view.
    public func showsWhole(_ cell: Point, in table: Rect) -> Bool {
        let shown = visible(in: table), box = rect(of: cell)
        return cell.v >= shown.top && cell.v < shown.bottom && cell.h >= shown.left && cell.h < shown.right
            && box.bottom <= view.bottom && box.right <= view.right
    }
}
