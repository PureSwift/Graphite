import Testing
import GraphiteCore
import Graphite2D
import GraphiteWindows

/// GrowWindow's sizes, from Inside Macintosh's description of its sizeRect:
/// the smallest width and height at its left and top, the largest at its
/// right and bottom.
@Suite struct WindowGrowTests {

    private func window() throws -> Window {
        let manager = WindowManager(quickDraw: QuickDraw(screens: []))
        return try manager.newWindow(attributes: .standardDocument, bounds: Rect(top: 50, left: 50, bottom: 150, right: 250))
    }

    @Test func theSizeFollowsThePointer() throws {
        let grow = WindowGrow(window: try window(), start: Point(v: 150, h: 250),
                              limits: Rect(top: 20, left: 30, bottom: 400, right: 500))
        #expect(grow.startSize == Point(v: 100, h: 200))
        #expect(grow.size(at: Point(v: 170, h: 280)) == Point(v: 120, h: 230))
        #expect(grow.result(at: Point(v: 170, h: 280)) == 120 << 16 | 230)
    }

    @Test func theLimitsHoldTheSize() throws {
        let grow = WindowGrow(window: try window(), start: Point(v: 150, h: 250),
                              limits: Rect(top: 20, left: 30, bottom: 400, right: 500))
        #expect(grow.size(at: Point(v: 0, h: 0)) == Point(v: 20, h: 30))
        #expect(grow.size(at: Point(v: 1000, h: 1000)) == Point(v: 400, h: 500))
        // Limits under 1 leave the size at least 1.
        let tiny = WindowGrow(window: try window(), start: Point(v: 150, h: 250), limits: .zero)
        #expect(tiny.size(at: Point(v: -500, h: -500)) == Point(v: 1, h: 1))
    }

    @Test func noChangeAnswersZero() throws {
        let grow = WindowGrow(window: try window(), start: Point(v: 150, h: 250),
                              limits: Rect(top: 20, left: 30, bottom: 400, right: 500))
        #expect(grow.result(at: Point(v: 150, h: 250)) == 0)
        #expect(!grow.end(at: Point(v: 150, h: 250)))
    }

    @Test func resizingKeepsTheTopLeft() throws {
        let window = try window()
        let grow = WindowGrow(window: window, start: Point(v: 150, h: 250),
                              limits: Rect(top: 20, left: 30, bottom: 400, right: 500))
        #expect(grow.end(at: Point(v: 160, h: 230)))
        #expect(window.contentBounds == Rect(top: 50, left: 50, bottom: 160, right: 230))
    }
}
