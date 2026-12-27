// A data browser's items, columns and rows.

import GraphiteLists
import Testing

@Suite struct BrowserItemsTests {

    /// 1, 2 (with 20, 21), 3.
    private func tree() -> BrowserItems {
        let items = BrowserItems()
        items.add([1, 2, 3], to: 0)
        items.open(2)
        items.add([20, 21], to: 2)
        return items
    }

    @Test func rowsFollowOpenContainers() {
        let items = tree()
        #expect(items.rows == [1, 2, 20, 21, 3])
        #expect(items.row(of: 21) == 3)
        #expect(items.row(of: 9) == nil)
        #expect(items.depth(of: 20) == 1)
        #expect(items.depth(of: 3) == 0)
        #expect(items.parent(of: 20) == 2)
        #expect(items.parent(of: 1) == 0)
    }

    @Test func anItemIsInTheBrowserOnce() {
        let items = tree()
        #expect(items.add([3, 0, 4, 4], to: 2) == [4])
        #expect(items.children(of: 2) == [20, 21, 4])
    }

    @Test func removingTakesWhatIsInside() {
        let items = tree()
        _ = items.select([20, 3], .assign)
        #expect(items.remove([2, 20, 9], from: 0) == [21, 20, 2])
        #expect(items.rows == [1, 3])
        #expect(items.selection == [3])
        #expect(!items.isOpen(2))
        // An item of another container isn't this one's to remove.
        #expect(items.remove([3], from: 1).isEmpty)
    }

    @Test func closingRemovesTheItems() {
        let items = tree()
        #expect(items.close(2) == [20, 21])
        #expect(items.rows == [1, 2, 3])
        #expect(items.open(2))
        #expect(!items.open(2))
    }

    @Test func showingAnotherContainer() {
        let items = tree()
        #expect(items.show(7) == [1, 21, 20, 2, 3])
        #expect(items.rows.isEmpty)
        items.add([1], to: 0)
        #expect(items.children(of: 7) == [1])
        #expect(items.parent(of: 1) == 7)
        #expect(items.depth(of: 1) == 0)
    }

    @Test func sortingKeepsEqualItemsInOrder() {
        let items = BrowserItems()
        items.add([31, 12, 22, 11], to: 0)
        items.sort(0) { $0 % 10 < $1 % 10 }
        #expect(items.rows == [31, 11, 12, 22])
        items.sort(0) { $0 % 10 > $1 % 10 }
        #expect(items.rows == [12, 22, 31, 11])
    }

    @Test func sortingWhileTheItemsChange() {
        let items = BrowserItems()
        items.add([2, 1, 3], to: 0)
        items.sort(0) { one, other in
            _ = items.remove([3], from: 0)
            return one < other
        }
        #expect(items.rows == [2, 1])
    }

    @Test func movingToARow() {
        let items = tree()
        let after = items.move(1, toRow: 3)
        #expect(after)
        #expect(items.rows == [2, 20, 21, 1, 3])
        // Inside the open container there is no place for it.
        let inside = items.move(3, toRow: 2)
        #expect(!inside)
        let inner = items.move(21, toRow: 1)
        #expect(inner)
        #expect(items.rows == [2, 21, 20, 1, 3])
        let beyond = items.move(1, toRow: 5)
        #expect(!beyond)
    }

    @Test func selectingForTheProgram() {
        let items = tree()
        #expect(items.select([3, 1, 9], .assign) == .init(selected: [1, 3]))
        #expect(items.select([1, 20], .toggle) == .init(selected: [20], deselected: [1]))
        #expect(items.select([1], .add) == .init(selected: [1]))
        #expect(items.select([20], .remove) == .init(deselected: [20]))
        #expect(items.ends?.first == 1)
        #expect(items.ends?.last == 3)
        #expect(items.select([1, 3], .assign).isEmpty)
    }

    @Test func clicks() {
        let items = BrowserItems(), flags = BrowserSelectionFlags.initial
        items.add([1, 2, 3, 4, 5], to: 0)
        _ = items.click(2, flags: flags)
        _ = items.click(4, shift: true, flags: flags)
        #expect(items.selection == [2, 3, 4])
        _ = items.click(3, command: true, flags: flags)
        #expect(items.selection == [2, 4])
        _ = items.click(1, shift: true, flags: flags)
        #expect(items.selection == [1, 2])
        _ = items.click(nil, command: true, flags: flags)
        #expect(items.selection == [1, 2])
        _ = items.click(nil, flags: flags)
        #expect(items.selection.isEmpty)
    }

    @Test func flagsNarrowClicks() {
        let items = BrowserItems()
        items.add([1, 2, 3], to: 0)
        let one: BrowserSelectionFlags = [.onlyOne, .commandToggles, .neverEmpty, .dragSelects]
        _ = items.click(1, flags: one)
        _ = items.click(3, shift: true, flags: one)
        #expect(items.selection == [3])
        _ = items.click(3, command: true, flags: one)
        _ = items.click(nil, flags: one)
        #expect(items.selection == [3])
        _ = items.drag(to: 2, flags: one)
        #expect(items.selection == [2])

        _ = items.click(3, command: true, flags: [.commandToggles, .noDisjoint])
        #expect(items.selection == [3])
        _ = items.click(1, shift: true, flags: [.resets])
        #expect(items.selection == [1])
        _ = items.click(3, flags: [.alwaysExtends])
        #expect(items.selection == [1, 3])
        _ = items.click(2, flags: .initial, canSelect: { $0 != 2 })
        #expect(items.selection.isEmpty)
    }

    @Test func draggingSelectsASpan() {
        let items = BrowserItems()
        items.add([1, 2, 3, 4], to: 0)
        _ = items.click(3, flags: .initial)
        _ = items.drag(to: 1, flags: .initial)
        #expect(items.selection == [1, 2, 3])
        _ = items.drag(to: 4, flags: .initial, canSelect: { $0 != 4 })
        #expect(items.selection == [1, 2, 3])
        #expect(items.drag(to: 4, flags: []).isEmpty)
    }

    @Test func movingTheSelection() {
        let items = tree()
        _ = items.moveSelection(.down, extending: false)
        #expect(items.selection == [1])
        _ = items.moveSelection(.down, extending: true)
        #expect(items.selection == [1, 2])
        _ = items.moveSelection(.down, extending: false)
        #expect(items.selection == [20])
        #expect(items.moveSelection(.left, extending: false).isEmpty)
        _ = items.select([1], .assign)
        #expect(items.moveSelection(.up, extending: false).isEmpty)
        _ = items.select([], .assign)
        _ = items.moveSelection(.up, extending: false)
        #expect(items.selection == [3])
    }
}

@Suite struct BrowserColumnsTests {

    private func columns() -> BrowserColumns {
        var columns = BrowserColumns()
        for (id, limits) in [(1, (50, 150)), (2, (40, 120)), (3, (60, 60))] {
            columns.insert(BrowserColumn(id: UInt(id), type: 0, minimumWidth: limits.0, maximumWidth: limits.1), at: -1)
        }
        return columns
    }

    @Test func places() {
        var columns = columns()
        let again = columns.insert(BrowserColumn(id: 2, type: 0), at: 0)
        #expect(!again)
        columns.insert(BrowserColumn(id: 4, type: 0), at: 1)
        #expect(columns.all.map(\.id) == [1, 4, 2, 3])
        columns.move(1, to: 2)
        #expect(columns.all.map(\.id) == [4, 2, 1, 3])
        columns.move(4, to: -1)
        #expect(columns.all.map(\.id) == [2, 1, 3, 4])
        let removed = columns.remove(9)
        #expect(!removed)
    }

    @Test func widths() {
        var columns = columns()
        #expect(columns.all.map(columns.width(of:)) == [100, 100, 60])
        columns.setWidth(10, of: 1)
        #expect(columns.width(of: 1) == 50)
        #expect(columns.left(of: 3) == 150)
        #expect(columns.column(at: 49)?.id == 1)
        #expect(columns.column(at: 50)?.id == 2)
        #expect(columns.column(at: 210) == nil)
        columns.variesWidths = false
        #expect(columns.totalWidth == 300)
    }

    @Test func fitting() {
        var columns = columns()
        columns.fit(in: 320)
        #expect(columns.all.map(columns.width(of:)) == [150, 110, 60])
        columns.fit(in: 200)
        #expect(columns.all.map(columns.width(of:)) == [100, 40, 60])
        columns.fit(in: 10)
        #expect(columns.totalWidth == 150)
        columns.fit(in: 1000)
        #expect(columns.totalWidth == 330)
    }
}

@Suite struct BrowserRowsTests {

    @Test func heights() {
        let items = BrowserItems()
        items.add([1, 2, 3], to: 0)
        var rows = BrowserRows()
        rows.setHeight(50, of: 2)
        #expect(rows.totalHeight(of: items) == 66)
        rows.variesHeights = true
        #expect(rows.totalHeight(of: items) == 94)
        #expect(rows.top(ofRow: 2, in: items) == 72)
        #expect(rows.row(at: 71, in: items) == 1)
        #expect(rows.row(at: 72, in: items) == 2)
        #expect(rows.row(at: 94, in: items) == nil)
        #expect(rows.row(at: -1, in: items) == nil)
        rows.expandsRows = true
        #expect(rows.totalHeight(of: items) == 66)
        items.open(2)
        #expect(rows.totalHeight(of: items) == 94)
        rows.forget([2])
        #expect(rows.totalHeight(of: items) == 66)
    }

    @Test func revealing() {
        func origin(_ start: Int, from: Int, centered: Bool = false, length: Int = 20) -> Int {
            BrowserRows.origin(showing: start, length: length, from: from, seen: 100, all: 500, centered: centered)
        }
        #expect(origin(40, from: 0) == 0)
        #expect(origin(120, from: 0) == 40)
        #expect(origin(20, from: 50) == 20)
        #expect(origin(200, from: 0, centered: true) == 160)
        #expect(origin(0, from: 50, centered: true) == 0)
        #expect(origin(480, from: 0, centered: true) == 400)
        #expect(origin(200, from: 0, length: 150) == 200)
    }
}
