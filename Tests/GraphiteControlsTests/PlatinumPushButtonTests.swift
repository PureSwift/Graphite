import Testing
import GraphiteCore
import Graphite2D
import GraphiteAppearance
@testable import GraphiteControls

// A push button's Platinum colors: the grey face, the black frame and two
// edges of one that can be pressed, the grey frame of a dimmed one.

@Suite struct PlatinumPushButtonTests {

    private let area = Rect(top: 0, left: 0, bottom: 60, right: 120)
    private let bounds = Rect(top: 10, left: 10, bottom: 30, right: 90)
    private let grey = RGBColor(red: 0xDDDD, green: 0xDDDD, blue: 0xDDDD)

    private func port() -> Port {
        let pixels = PixelBuffer(bounds: area, format: .argb32)
        pixels.fill(area, with: pixels.value(for: grey))
        return Port(pixels: pixels)
    }

    private func color(_ port: Port, _ v: Int16, _ h: Int16) -> RGBColor? {
        port.pixels?.color(at: Point(v: v, h: h))
    }

    @Test func anActiveButtonIsGreyInABlackFrameWithTwoEdges() {
        let drawn = port()
        Control(kind: .button, bounds: bounds).draw(in: drawn)
        let middle = (bounds.top + bounds.bottom) / 2, center = (bounds.left + bounds.right) / 2
        #expect(color(drawn, middle, bounds.left) == .black)
        #expect(color(drawn, middle, bounds.right - 1) == .black)
        #expect(color(drawn, bounds.top, center) == .black)
        #expect(color(drawn, bounds.bottom - 1, center) == .black)
        // Light above and to the left, dark below and to the right, grey between.
        #expect(color(drawn, bounds.top + 1, center) == .white)
        #expect(color(drawn, middle, bounds.left + 1) == .white)
        #expect(color(drawn, bounds.bottom - 2, center) == PlatinumPushButton.shadow)
        #expect(color(drawn, middle, bounds.right - 2) == PlatinumPushButton.shadow)
        #expect(color(drawn, middle, center) == grey)
        #expect(color(drawn, bounds.top + 2, bounds.left + 4) == grey)
        // The corners are cut: two pixels of the first line, one of the second.
        #expect(color(drawn, bounds.top, bounds.left + 1) == grey)
        #expect(color(drawn, bounds.top, bounds.left + 2) == .black)
        #expect(color(drawn, bounds.top + 1, bounds.left) == grey)
        #expect(color(drawn, bounds.top + 1, bounds.left + 1) == .black)
        // Nothing is drawn outside the control.
        #expect(color(drawn, bounds.top - 1, center) == grey && color(drawn, middle, bounds.left - 1) == grey)
        #expect(color(drawn, bounds.bottom, center) == grey && color(drawn, middle, bounds.right) == grey)
    }

    @Test func aDimmedButtonIsGreyInAGreyFrame() {
        let drawn = port()
        let button = Control(kind: .button, bounds: bounds, title: "Graph")
        button.deactivate()
        button.draw(in: drawn)
        let middle = (bounds.top + bounds.bottom) / 2, center = (bounds.left + bounds.right) / 2
        #expect(color(drawn, middle, bounds.left) == PlatinumPushButton.dimmedFrame)
        #expect(color(drawn, bounds.top, center) == PlatinumPushButton.dimmedFrame)
        // No edges: the face reaches the frame.
        #expect(color(drawn, bounds.top + 1, center) == grey)
        #expect(color(drawn, middle, bounds.left + 1) == grey)
        #expect(color(drawn, bounds.bottom - 2, center) == grey)
        // Above the title the face is the window's grey from one side to the other.
        for h in bounds.left + 3 ..< bounds.right - 3 {
            #expect(color(drawn, bounds.top + 1, h) == grey, "\(h)")
            #expect(color(drawn, bounds.top + 2, h) == grey, "\(h)")
        }
        // The title is grey too, and darker than the face.
        var titlePixels = 0
        for v in bounds.top + 3 ..< bounds.bottom - 3 {
            for h in bounds.left + 4 ..< bounds.right - 4 where color(drawn, v, h) != grey { titlePixels += 1 }
        }
        #expect(titlePixels > 0)
    }

    @Test func theFillsAreTheFrameTheFaceAndTheEdges() {
        let region = Region(rect: Rect(top: 0, left: 0, bottom: 10, right: 20))
        let active = PlatinumPushButton(region: region).fills
        #expect(active.map(\.color) == [.black, PlatinumPushButton.face, .white, PlatinumPushButton.shadow])
        // The corners where the edges meet are left to the face.
        #expect(!active[2].region.contains(Point(v: 8, h: 1)) && !active[3].region.contains(Point(v: 8, h: 1)))
        #expect(active[2].region.contains(Point(v: 1, h: 1)) && active[3].region.contains(Point(v: 8, h: 18)))
        let dimmed = PlatinumPushButton(region: region, isActive: false).fills
        #expect(dimmed.map(\.color) == [PlatinumPushButton.dimmedFrame, PlatinumPushButton.face])
        #expect(PlatinumPushButton(region: Region()).fills.isEmpty)
    }
}
