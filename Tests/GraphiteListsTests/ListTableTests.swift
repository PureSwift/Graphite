import Testing
import GraphiteCore
import GraphiteLists

@Suite struct ListTableTests {

    private func cell(_ v: Int16, _ h: Int16) -> Point { Point(v: v, h: h) }

    @Test func emptyCells() {
        let table = ListTable(bounds: Rect(top: 0, left: 0, bottom: 3, right: 2))
        #expect(table.rows == 3 && table.columns == 2)
        #expect(table.bytes(at: cell(2, 1)) == [])
        #expect(table.bytes(at: cell(3, 0)) == nil)
        #expect(!table.isSelected(cell(0, 0)))
        // A bounds turned inside out has no rows.
        #expect(ListTable(bounds: Rect(top: 4, left: 0, bottom: 1, right: 1)).rows == 0)
    }

    @Test func rowsBeforeColumns() {
        var table = ListTable(bounds: .zero)
        let changed1 = table.insertRows(3, at: 0)
        #expect(changed1 == 0)
        #expect(table.rows == 3 && table.columns == 0)
        let changed2 = table.setBytes([1], at: cell(0, 0))
        #expect(!changed2)
        table.insertColumns(1, at: 0)
        let changed3 = table.setBytes([1], at: cell(0, 0))
        #expect(changed3)
    }

    @Test func insertingMovesCellsDown() {
        var table = ListTable(bounds: Rect(top: 0, left: 0, bottom: 2, right: 1))
        table.setBytes(Array("a".utf8), at: cell(0, 0))
        table.setBytes(Array("b".utf8), at: cell(1, 0))
        table.setSelected(true, cell(1, 0))
        let changed4 = table.insertRows(2, at: 1)
        #expect(changed4 == 1)
        #expect(table.bytes(at: cell(3, 0)) == Array("b".utf8))
        #expect(table.isSelected(cell(3, 0)) && !table.isSelected(cell(1, 0)))
        // A row past the end adds after the last.
        let changed5 = table.insertRows(1, at: 99)
        #expect(changed5 == 4)
        #expect(table.rows == 5)
    }

    @Test func removingRowsAndColumns() {
        var table = ListTable(bounds: Rect(top: 0, left: 0, bottom: 4, right: 3))
        for each in table.cells { table.setBytes([UInt8(each.v * 3 + each.h)], at: each) }
        table.removeRows(2, at: 1)
        #expect(table.rows == 2)
        #expect(table.bytes(at: cell(1, 0)) == [9])
        table.removeColumns(5, at: 1)
        #expect(table.columns == 1)
        #expect(table.bytes(at: cell(1, 0)) == [9])
        table.removeRows(1, at: 7)
        #expect(table.rows == 2)
        table.removeRows(0, at: 0)
        #expect(table.rows == 0)
    }

    @Test func bytesAndOffsets() {
        var table = ListTable(bounds: Rect(top: 0, left: 0, bottom: 2, right: 2))
        table.setBytes([1, 2], at: cell(0, 0))
        table.setBytes([3], at: cell(1, 0))
        let changed6 = table.appendBytes([4], to: cell(1, 0))
        #expect(changed6)
        #expect(table.allBytes == [1, 2, 3, 4])
        #expect(table.offset(of: cell(1, 0)) == 2)
        #expect(table.offset(of: cell(1, 1)) == 4)
        #expect(table.offset(of: cell(2, 0)) == nil)
        let changed7 = table.appendBytes(Array(repeating: 0, count: 32_766), to: cell(0, 0))
        #expect(!changed7)
    }

    @Test func walking() {
        let table = ListTable(bounds: Rect(top: 0, left: 0, bottom: 2, right: 2))
        #expect(table.cell(after: cell(0, 1), horizontally: true, vertically: true) == cell(1, 0))
        #expect(table.cell(after: cell(0, 1), horizontally: true, vertically: false) == nil)
        #expect(table.cell(after: cell(0, 1), horizontally: false, vertically: true) == cell(1, 1))
        #expect(table.cell(after: cell(1, 1), horizontally: true, vertically: true) == nil)
        #expect(table.cell(after: cell(0, 0), horizontally: false, vertically: false) == nil)
    }

    @Test func searching() {
        var table = ListTable(bounds: Rect(top: 0, left: 0, bottom: 3, right: 1))
        table.setBytes(Array("Rose".utf8), at: cell(1, 0))
        table.setBytes(Array("rose".utf8), at: cell(2, 0))
        let wanted = Array("ROSE".utf8)
        #expect(table.search(from: cell(0, 0)) { ListTable.standardMatch($0, wanted) } == cell(1, 0))
        #expect(table.search(from: cell(2, 0)) { ListTable.standardMatch($0, wanted) } == cell(2, 0))
        #expect(!ListTable.standardMatch(Array("Ros".utf8), wanted))
        #expect(table.firstSelected(from: cell(-1, -1)) == nil)
    }
}

@Suite struct ListLayoutTests {

    private let layout = ListLayout(view: Rect(top: 10, left: 20, bottom: 50, right: 120),
                                    cellSize: Point(v: 16, h: 100), origin: Point(v: 0, h: 0))

    @Test func defaultCellSize() {
        let size = ListLayout.defaultCellSize(Point(v: 0, h: 0), view: layout.view, columns: 2, lineHeight: 12)
        #expect(size == Point(v: 12, h: 50))
        #expect(ListLayout.defaultCellSize(Point(v: 20, h: 30), view: layout.view, columns: 2, lineHeight: 12)
            == Point(v: 20, h: 30))
    }

    @Test func visibleAndRects() {
        let table = Rect(top: 0, left: 0, bottom: 10, right: 1)
        // 40 points of 16-point rows: two whole and part of a third.
        #expect(layout.fullRows == 2)
        #expect(layout.visible(in: table) == Rect(top: 0, left: 0, bottom: 3, right: 1))
        #expect(layout.rect(of: Point(v: 1, h: 0)) == Rect(top: 26, left: 20, bottom: 42, right: 120))
        #expect(layout.cell(at: Point(v: 27, h: 21)) == Point(v: 1, h: 0))
        #expect(layout.cell(at: Point(v: 50, h: 21)) == nil)
        #expect(layout.showsWhole(Point(v: 1, h: 0), in: table))
        #expect(!layout.showsWhole(Point(v: 2, h: 0), in: table))
    }

    @Test func scrollingStopsAtTheLastPage() {
        let table = Rect(top: 0, left: 0, bottom: 10, right: 1)
        #expect(layout.scrollLimit(table) == Point(v: 8, h: 0))
        #expect(layout.clamped(Point(v: 20, h: 3), in: table) == Point(v: 8, h: 0))
        #expect(layout.clamped(Point(v: -2, h: 0), in: table) == Point(v: 0, h: 0))
        #expect(layout.dragScroll(Point(v: 5, h: 200)) == Point(v: -1, h: 1))
        #expect(layout.pinned(Point(v: 5, h: 200)) == Point(v: 10, h: 119))
    }
}

@Suite struct ListClickTests {

    private func cell(_ v: Int16) -> Point { Point(v: v, h: 0) }

    private func selected(_ table: ListTable) -> [Int16] { table.cells.filter { table.isSelected($0) }.map(\.v) }

    @Test func plainClickSelectsOne() {
        var table = ListTable(bounds: Rect(top: 0, left: 0, bottom: 5, right: 1))
        table.setSelected(true, cell(4))
        var click = ListClick(at: cell(1), shift: false, command: false, flags: [], anchor: nil, table: &table)
        #expect(selected(table) == [1])
        click.move(to: cell(3), table: &table)
        #expect(selected(table) == [3])
        #expect(click.anchor == cell(3))
    }

    @Test func shiftSelectsFromTheAnchor() {
        var table = ListTable(bounds: Rect(top: 0, left: 0, bottom: 5, right: 1))
        _ = ListClick(at: cell(1), shift: false, command: false, flags: [], anchor: nil, table: &table)
        var click = ListClick(at: cell(3), shift: true, command: false, flags: [], anchor: cell(1), table: &table)
        #expect(selected(table) == [1, 2, 3])
        click.move(to: cell(0), table: &table)
        #expect(selected(table) == [0, 1])
        // lNoExtend makes Shift a plain click.
        _ = ListClick(at: cell(4), shift: true, command: false, flags: .noExtend, anchor: cell(1), table: &table)
        #expect(selected(table) == [4])
    }

    @Test func commandToggles() {
        var table = ListTable(bounds: Rect(top: 0, left: 0, bottom: 5, right: 1))
        table.setSelected(true, cell(0))
        var click = ListClick(at: cell(2), shift: false, command: true, flags: [], anchor: nil, table: &table)
        click.move(to: cell(3), table: &table)
        #expect(selected(table) == [0, 2, 3])
        _ = ListClick(at: cell(2), shift: false, command: true, flags: [], anchor: nil, table: &table)
        #expect(selected(table) == [0, 3])
        _ = ListClick(at: cell(1), shift: false, command: true, flags: .noDisjoint, anchor: nil, table: &table)
        #expect(selected(table) == [1])
    }

    @Test func onlyOneAndExtendDrag() {
        var table = ListTable(bounds: Rect(top: 0, left: 0, bottom: 5, right: 1))
        _ = ListClick(at: cell(0), shift: false, command: true, flags: .onlyOne, anchor: nil, table: &table)
        _ = ListClick(at: cell(2), shift: true, command: false, flags: .onlyOne, anchor: cell(0), table: &table)
        #expect(selected(table) == [2])
        var drag = ListClick(at: cell(1), shift: false, command: false, flags: .extendDrag, anchor: nil, table: &table)
        drag.move(to: cell(3), table: &table)
        #expect(selected(table) == [1, 2, 3])
    }

    @Test func doubleClicks() {
        #expect(ListClick.isDoubleClick(cell(1), at: 110, last: cell(1), lastTime: 100, interval: 30))
        #expect(!ListClick.isDoubleClick(cell(1), at: 140, last: cell(1), lastTime: 100, interval: 30))
        #expect(!ListClick.isDoubleClick(cell(2), at: 110, last: cell(1), lastTime: 100, interval: 30))
    }
}
