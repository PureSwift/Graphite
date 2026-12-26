import GraphiteCore
import Graphite2D
import GraphiteWindows
import Testing

@Suite struct ContentResizeTests {

    @Test func resizingIsToldOnceTheContentIsNew() throws {
        let manager = WindowManager(quickDraw: QuickDraw(screens: [GraphicsDevice.screen(width: 640, height: 480)]))
        let window = try manager.newWindow(windowClass: .document, attributes: [], bounds: Rect(top: 50, left: 50, bottom: 150, right: 250))
        var sizes: [Point] = []
        window.contentResized = { sizes.append(Point(v: Int16($0.contentBounds.height), h: Int16($0.contentBounds.width))) }
        window.move(h: 80, v: 90)
        #expect(sizes.isEmpty)
        window.size(width: 300, height: 160)
        try window.setBounds(Rect(top: 60, left: 60, bottom: 100, right: 100), region: .content)
        #expect(sizes == [Point(v: 160, h: 300), Point(v: 40, h: 40)])
        window.size(width: 40, height: 40)
        #expect(sizes.count == 2)
    }
}
