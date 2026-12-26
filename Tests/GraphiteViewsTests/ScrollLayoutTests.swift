import GraphiteViews
import Testing

// HIScrollView.h: which scroll bars show, and what is left for the contents.

@Suite struct ScrollLayoutTests {

    private let size = ViewSize(width: 200, height: 100)
    private let both: ScrollLayout.Options = [.vertical, .horizontal]

    @Test func barsGoAlongTheEdges() {
        let layout = ScrollLayout(size: size, options: both)
        #expect(layout.content == ViewRect(x: 0, y: 0, width: 185, height: 85))
        #expect(layout.verticalBar == ViewRect(x: 185, y: 0, width: 15, height: 85))
        #expect(layout.horizontalBar == ViewRect(x: 0, y: 85, width: 185, height: 15))
    }

    @Test func oneBarTakesTheWholeEdge() {
        let layout = ScrollLayout(size: size, options: .vertical)
        #expect(layout.content.size == ViewSize(width: 185, height: 100) && layout.horizontalBar == nil)
        #expect(layout.verticalBar == ViewRect(x: 185, y: 0, width: 15, height: 100))
    }

    @Test func theGrowBoxKeepsItsCorner() {
        #expect(ScrollLayout(size: size, options: [.vertical, .allowsGrow]).verticalBar?.size.height == 85)
        #expect(ScrollLayout(size: size, options: [.horizontal, .allowsGrow]).horizontalBar?.size.width == 185)
        #expect(ScrollLayout(size: size, options: both.union(.allowsGrow)) == ScrollLayout(size: size, options: both))
    }

    @Test func barsHideWhenAllIsSeen() {
        func layout(_ width: Double, _ height: Double) -> ScrollLayout {
            ScrollLayout(size: size, options: both, hidingFor: ViewSize(width: width, height: height))
        }
        #expect(layout(200, 100).content.size == size && layout(200, 100).verticalBar == nil && layout(200, 100).horizontalBar == nil)
        #expect(layout(180, 101).horizontalBar == nil && layout(180, 101).verticalBar?.size.height == 100)
        // One bar's room makes the other needed.
        #expect(layout(190, 101).horizontalBar != nil && layout(190, 101).verticalBar != nil)
        #expect(layout(201, 90).horizontalBar != nil && layout(201, 90).verticalBar != nil)
        // A bar that wasn't asked for never shows.
        #expect(ScrollLayout(size: size, options: .vertical, hidingFor: ViewSize(width: 900, height: 900)).horizontalBar == nil)
    }

    @Test func aTinyViewHasNoNegativeSizes() {
        let layout = ScrollLayout(size: ViewSize(width: 10, height: 5), options: both.union(.allowsGrow))
        #expect(layout.content.size == .zero && layout.verticalBar == ViewRect(x: 0, y: 0, width: 10, height: 0))
        #expect(layout.horizontalBar == ViewRect(x: 0, y: 0, width: 0, height: 5))
    }

    @Test func lines() {
        let extent = ScrollExtent(image: ViewSize(width: 300, height: 1000), view: ViewSize(width: 100, height: 200),
                                  line: ViewSize(width: 10, height: 20), origin: ViewPoint(x: 5, y: 790))
        #expect(extent.origin(afterLinesAcross: -1, down: 1) == ViewPoint(x: 0, y: 800))
        #expect(extent.origin(afterLinesAcross: 2, down: -1) == ViewPoint(x: 25, y: 770))
    }
}
