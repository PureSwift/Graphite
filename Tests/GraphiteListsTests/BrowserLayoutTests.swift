// Where a data browser's parts are.

import GraphiteCore
import GraphiteLists
import Testing

@Suite struct BrowserLayoutTests {

    private let bounds = Rect(left: 10, top: 20, right: 210, bottom: 120)

    @Test func theBarsAndTheHeaderTakeTheirRoom() {
        let layout = BrowserLayout(bounds: bounds, hasFrame: true, headerHeight: 17, hasVerticalBar: true, hasHorizontalBar: true)
        #expect(layout.header == Rect(left: 11, top: 21, right: 194, bottom: 38))
        #expect(layout.list == Rect(left: 11, top: 38, right: 194, bottom: 104))
        #expect(layout.verticalBar == Rect(left: 194, top: 21, right: 209, bottom: 104))
        #expect(layout.horizontalBar == Rect(left: 11, top: 104, right: 194, bottom: 119))
    }

    @Test func withoutThem() {
        let layout = BrowserLayout(bounds: bounds, hasFrame: false, headerHeight: 0, hasVerticalBar: false, hasHorizontalBar: false)
        #expect(layout.list == bounds)
        #expect(layout.verticalBar == nil)
        #expect(layout.horizontalBar == nil)
    }

    @Test func insetsMoveTheEndsOfTheBars() {
        let layout = BrowserLayout(bounds: bounds, hasFrame: false, headerHeight: 0, hasVerticalBar: true, hasHorizontalBar: true,
                                   inset: Rect(left: 30, top: 5, right: 2, bottom: 6))
        #expect(layout.verticalBar == Rect(left: 195, top: 25, right: 210, bottom: 99))
        #expect(layout.horizontalBar == Rect(left: 40, top: 105, right: 193, bottom: 120))
    }

    @Test func aBrowserTooSmall() {
        let layout = BrowserLayout(bounds: Rect(left: 0, top: 0, right: 8, bottom: 8), hasFrame: true, headerHeight: 17,
                                   hasVerticalBar: true, hasHorizontalBar: true)
        #expect(layout.verticalBar == nil)
        #expect(layout.horizontalBar == nil)
        #expect(layout.list.isEmpty)
    }

    @Test func metrics() {
        var metrics = BrowserMetrics()
        #expect(metrics.isStandard(.depthGap))
        metrics[.depthGap] = 20
        #expect(!metrics.isStandard(.depthGap))
        #expect(metrics[.depthGap] == 20)
        metrics[.depthGap] = nil
        #expect(metrics[.depthGap] == BrowserMetrics.standard(.depthGap))
    }

    @Test func cells() {
        let place = Rect(left: 100, top: 0, right: 200, bottom: 22)
        var metrics = BrowserMetrics()
        metrics[.contentInset] = 5
        let plain = BrowserCell(enclosing: place, metrics: metrics)
        #expect(plain.content == Rect(left: 105, top: 0, right: 195, bottom: 22))
        #expect(plain.text == plain.content)
        #expect(plain.triangle == nil)

        metrics[.iconAndTextGap] = 3
        let icon = BrowserCell(enclosing: place, metrics: metrics, hasIcon: true)
        #expect(icon.icon == Rect(left: 105, top: 3, right: 121, bottom: 19))
        #expect(icon.text == Rect(left: 124, top: 0, right: 195, bottom: 22))

        metrics[.disclosureEdgeInset] = 2
        metrics[.depthGap] = 10
        metrics[.triangleAndContentGap] = 1
        let inner = BrowserCell(enclosing: place, metrics: metrics, depth: 2)
        #expect(inner.triangle == Rect(left: 122, top: 5, right: 134, bottom: 17))
        #expect(inner.content.left == 135)
    }

    @Test func aTallRowKeepsItsTriangleAtTheTop() {
        let place = Rect(left: 0, top: 0, right: 100, bottom: 80)
        #expect(BrowserCell(enclosing: place, metrics: BrowserMetrics(), depth: 0, rowHeight: 22).triangle?.top == 5)
        #expect(BrowserCell(enclosing: place, metrics: BrowserMetrics(), depth: 0).triangle?.top == 34)
    }
}
