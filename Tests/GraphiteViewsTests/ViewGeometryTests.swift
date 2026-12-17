import Testing
import GraphiteCore
import Graphite2D
@testable import GraphiteViews

// Rectangles no window has, which programs' own numbers can still make. They
// are past a 32-bit Int, some past any.

@Suite struct ViewGeometryTests {

    @Test func theAreaStopsAtQuickDrawsCoordinates() {
        let whole = Rect(top: -32768, left: -32768, bottom: 32767, right: 32767)
        #expect(ViewRect(x: -1e10, y: -1e10, width: 2e10, height: 2e10).area == whole)
        #expect(ViewRect(x: -1e300, y: -1e300, width: 2e300, height: 2e300).area == whole)
        #expect(ViewRect(x: 0, y: 0, width: .infinity, height: .infinity).area == Rect(top: 0, left: 0, bottom: 32767, right: 32767))
        #expect(ViewRect(x: 1.5, y: -1.5, width: 2, height: 2).area == Rect(top: -2, left: 1, bottom: 1, right: 4))
    }

    @Test func whatIsNoNumberHasNoArea() {
        #expect(ViewRect(x: 0, y: 0, width: .nan, height: 10).area == .zero)
        #expect(ViewRect(x: .nan, y: .nan, width: 10, height: 10).area == .zero)
        #expect(ViewRect(x: -.infinity, y: 0, width: .infinity, height: 10).area.isEmpty)
    }

    @Test func thePixelsWrapAround() {
        // 2^32 + 5 and 2^32 + 15.
        let far = ViewRect(x: 4_294_967_301, y: 4_294_967_301, width: 10, height: 10)
        #expect(far.pixels == Rect(top: 5, left: 5, bottom: 15, right: 15))
        #expect(far.truncated == Rect(top: 5, left: 5, bottom: 15, right: 15))
        #expect(ViewRect(x: .nan, y: .infinity, width: 1, height: 1).pixels == .zero)
        #expect(ViewRect(x: 32768, y: 0, width: 1, height: 1).pixels == Rect(top: 0, left: -32768, bottom: 1, right: -32767))
    }

    @Test func aViewFarAwayIsShiftedAsFarAsItGoes() {
        let superview = View(), view = View()
        let area = Region(rect: Rect(top: 0, left: 0, bottom: 10, right: 10))
        view.setFrame(ViewRect(x: 1e10, y: -1e10, width: 10, height: 10))
        #expect(view.shifted(area, to: superview) == area.offsetBy(dh: 32767, dv: -32768))
        #expect(view.inverseShifted(area) == area.offsetBy(dh: -32768, dv: 32767))
    }
}
