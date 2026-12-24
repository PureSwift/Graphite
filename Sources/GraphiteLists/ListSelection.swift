// How a click selects cells. A plain click selects one cell and no other;
// Shift selects every cell in the rectangle between the anchor (the last
// plainly clicked cell) and this one; Command adds the cell, or takes it
// away if it was selected. Dragging carries on in the same way, cell by
// cell. A list's selection flags narrow this: only one cell, no Shift
// rectangle, no Command, or a plain drag that selects a rectangle too.

import GraphiteCore

/// The selFlags bits that change how clicks select.
public struct ListSelectionFlags: OptionSet, Hashable, Sendable {

    public var rawValue: UInt8

    public init(rawValue: UInt8) { self.rawValue = rawValue }

    /// lOnlyOne: never more than one cell selected.
    public static let onlyOne = ListSelectionFlags(rawValue: 0x80)

    /// lExtendDrag: a plain drag selects the rectangle it covers.
    public static let extendDrag = ListSelectionFlags(rawValue: 0x40)

    /// lNoDisjoint: Command does what a plain click does.
    public static let noDisjoint = ListSelectionFlags(rawValue: 0x20)

    /// lNoExtend: Shift does what a plain click does.
    public static let noExtend = ListSelectionFlags(rawValue: 0x10)

    /// lNoRect: a drag selects only the cell it is over.
    public static let noRect = ListSelectionFlags(rawValue: 0x08)

    /// lNoNilHilite: empty cells are never shown selected.
    public static let noNilHilite = ListSelectionFlags(rawValue: 0x02)
}

/// One click in a list's cells, from the button going down to it coming up.
public struct ListClick: Hashable, Sendable {

    enum Mode: Hashable, Sendable { case single, rectangle, toggle(selecting: Bool) }

    /// The cell the click started in.
    public let start: Point

    /// The cell the mouse is over now.
    public private(set) var current: Point

    /// The cell a Shift rectangle starts from.
    public private(set) var anchor: Point

    let mode: Mode

    let flags: ListSelectionFlags

    /// Starts a click in a cell, selecting as its modifiers say; `anchor`
    /// is the cell the last plain click was in, if any.
    public init(at cell: Point, shift: Bool, command: Bool, flags: ListSelectionFlags, anchor: Point?,
                table: inout ListTable) {
        let one = flags.contains(.onlyOne)
        let anchor = anchor.flatMap { table.contains($0) ? $0 : nil }
        if command && !one && !flags.contains(.noDisjoint) {
            mode = .toggle(selecting: !table.isSelected(cell))
        } else if shift && !one && !flags.contains(.noExtend) && anchor != nil {
            mode = .rectangle
        } else {
            mode = .single
        }
        self.start = cell
        self.current = cell
        self.anchor = mode == .single ? cell : anchor ?? cell
        self.flags = flags
        apply(to: &table)
    }

    /// The mouse moved over another cell.
    public mutating func move(to cell: Point, table: inout ListTable) {
        guard cell != current, table.contains(cell) else { return }
        current = cell
        if case .single = mode, !flags.contains(.extendDrag) || flags.contains(.onlyOne) || flags.contains(.noRect) {
            anchor = cell
        } else if case .rectangle = mode, flags.contains(.noRect) {
            anchor = cell
        }
        apply(to: &table)
    }

    private func apply(to table: inout ListTable) {
        switch mode {
        case .toggle(let selecting):
            table.setSelected(selecting, current)
        case .single, .rectangle:
            let area = Rect(enclosing: anchor, current)
            table.select { $0.v >= area.top && $0.v <= area.bottom && $0.h >= area.left && $0.h <= area.right }
        }
    }
}

extension ListClick {

    /// Whether a click makes a double click with the last: the same cell,
    /// within the interval, in ticks.
    public static func isDoubleClick(_ cell: Point, at time: UInt32, last: Point?, lastTime: UInt32,
                                     interval: UInt32) -> Bool {
        cell == last && time &- lastTime <= interval
    }
}
