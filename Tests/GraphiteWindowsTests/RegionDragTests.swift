import Testing
import GraphiteCore
import GraphiteWindows

/// DragGrayRgn's outline, from the Window Manager Reference's account of
/// the limit and slop rectangles and the axis.
@Suite struct RegionDragTests {

    private let limit = Rect(top: 20, left: 20, bottom: 200, right: 300)
    private let slop = Rect(top: 0, left: 0, bottom: 240, right: 340)

    @Test func insideTheLimitTheOutlineFollows() {
        let drag = RegionDrag(start: Point(v: 50, h: 50), limit: limit, slop: slop)
        #expect(drag.offset(at: Point(v: 70, h: 90)) == Point(v: 20, h: 40))
        #expect(drag.result(at: Point(v: 70, h: 90)) == (20 << 16 | 40))
        #expect(drag.result(at: Point(v: 50, h: 50)) == 0)
    }

    @Test func pastTheLimitThePointStopsAtItsEdge() {
        let drag = RegionDrag(start: Point(v: 50, h: 50), limit: limit, slop: slop)
        #expect(drag.offset(at: Point(v: 230, h: 330)) == Point(v: 149, h: 249))
        #expect(drag.offset(at: Point(v: 5, h: 5)) == Point(v: -30, h: -30))
        #expect(drag.result(at: Point(v: 5, h: 5)) == Int32(bitPattern: 0xFFE2_FFE2))
    }

    @Test func outsideTheSlopNothingMoves() {
        let drag = RegionDrag(start: Point(v: 50, h: 50), limit: limit, slop: slop)
        #expect(drag.offset(at: Point(v: 300, h: 100)) == nil)
        #expect(drag.result(at: Point(v: 300, h: 100)) == Int32(bitPattern: 0x8000_8000))
    }

    @Test func anAxisKeepsOneDirection() {
        let across = RegionDrag(start: Point(v: 50, h: 50), axis: .horizontal)
        #expect(across.offset(at: Point(v: 90, h: 80)) == Point(v: 0, h: 30))
        let down = RegionDrag(start: Point(v: 50, h: 50), axis: .vertical)
        #expect(down.offset(at: Point(v: 90, h: 80)) == Point(v: 40, h: 0))
        #expect(RegionDrag(start: Point(v: 0, h: 0)).offset(at: Point(v: -5, h: 7)) == Point(v: -5, h: 7))
    }
}
