import Testing
import GraphiteCore
import GraphiteLists

// A list box's layout and the arrow keys. That a box can size itself to
// whole cells is documented; the frame and how the keys move are ours.

@Suite struct ListBoxTests {

    private let bounds = Rect(top: 10, left: 20, bottom: 112, right: 140)

    @Test func theCellsLeaveRoomForTheFrameAndBars() {
        #expect(ListBoxLayout(bounds: bounds, hasHorizontalBar: false, hasVerticalBar: false).view
            == Rect(top: 11, left: 21, bottom: 111, right: 139))
        #expect(ListBoxLayout(bounds: bounds, hasHorizontalBar: true, hasVerticalBar: true).view
            == Rect(top: 11, left: 21, bottom: 96, right: 124))
        let small = ListBoxLayout(bounds: Rect(top: 0, left: 0, bottom: 5, right: 5), hasHorizontalBar: true, hasVerticalBar: true)
        #expect(small.view.width == 0 && small.view.height == 0)
    }

    @Test func aBoxThatSizesItselfHoldsWholeCells() {
        for horizontal in [false, true] {
            var layout = ListBoxLayout(bounds: bounds, hasHorizontalBar: horizontal, hasVerticalBar: true)
            layout.bounds = layout.fitted(toCellHeight: 16)
            #expect(layout.view.height == (horizontal ? 80 : 96) && layout.bounds.top == 10 && layout.bounds.bottom <= 112)
            #expect(layout.fitted(toCellHeight: 16) == layout.bounds)
        }
        #expect(ListBoxLayout(bounds: bounds, hasHorizontalBar: false, hasVerticalBar: false).fitted(toCellHeight: 200).height == 202)
    }

    @Test func arrowsMoveTheSelection() {
        var table = ListTable(bounds: Rect(top: 0, left: 0, bottom: 5, right: 2))
        #expect(table.moveSelection(rows: 1, columns: 0) == Point(v: 0, h: 0))
        #expect(table.moveSelection(rows: 1, columns: 0) == Point(v: 1, h: 0))
        #expect(table.moveSelection(rows: 0, columns: 1) == Point(v: 1, h: 1))
        table.setSelected(true, Point(v: 3, h: 1))
        var up = table
        #expect(up.moveSelection(rows: -1, columns: 0) == Point(v: 0, h: 1))
        #expect(table.moveSelection(rows: 1, columns: 0) == Point(v: 4, h: 1) && !table.isSelected(Point(v: 1, h: 1)))
        #expect(table.moveSelection(rows: 1, columns: 0) == Point(v: 4, h: 1))
        var empty = ListTable(bounds: Rect(top: 0, left: 0, bottom: 0, right: 1))
        #expect(empty.moveSelection(rows: 1, columns: 0) == nil)
    }

    @Test func scrollingShowsACellWithTheLeastMove() {
        let table = Rect(top: 0, left: 0, bottom: 20, right: 1)
        let layout = ListLayout(view: Rect(top: 0, left: 0, bottom: 40, right: 50), cellSize: Point(v: 10, h: 50), origin: Point(v: 5, h: 0))
        #expect(layout.origin(showing: Point(v: 6, h: 0), in: table).v == 5)
        #expect(layout.origin(showing: Point(v: 9, h: 0), in: table).v == 6)
        #expect(layout.origin(showing: Point(v: 2, h: 0), in: table).v == 2)
        #expect(layout.origin(showing: Point(v: 19, h: 0), in: table).v == 16)
    }
}
