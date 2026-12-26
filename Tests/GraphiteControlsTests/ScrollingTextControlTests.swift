import Testing
import GraphiteCore
import Graphite2D
@testable import GraphiteControls

// The scrolling text box. When one that scrolls itself starts, steps and
// starts again is documented; the size of a page and the layout are ours.

@Suite struct ScrollingTextControlTests {

    private let area = Rect(top: 0, left: 0, bottom: 80, right: 160)

    private func port() -> Port {
        let pixels = PixelBuffer(bounds: area, format: .argb32)
        pixels.fill(area, with: pixels.value(for: .white))
        return Port(pixels: pixels)
    }

    private func box(autoScrolls: Bool = false, lines: Int = 12) -> Control {
        let control = Control(kind: .scrollingText(autoScrolls: autoScrolls), bounds: Rect(top: 8, left: 8, bottom: 68, right: 148))
        control.text = Array((0 ..< lines).map { "Line \($0)" }.joined(separator: "\r").utf8)
        control.measureScrollingText(in: port())
        return control
    }

    private func pixels(_ control: Control) -> (all: [RGBColor?], outside: Int) {
        let port = port()
        control.draw(in: port)
        var all: [RGBColor?] = [], outside = 0
        for v in area.top ..< area.bottom {
            for h in area.left ..< area.right {
                let color = port.pixels?.color(at: Point(v: v, h: h))
                all.append(color)
                if color != .white, !control.bounds.contains(Point(v: v, h: h)) { outside += 1 }
            }
        }
        return (all, outside)
    }

    @Test func definitionIDsNameTheKinds() {
        #expect(ControlKind(definitionID: 432) == .scrollingText(autoScrolls: false))
        #expect(ControlKind(definitionID: 433) == .scrollingText(autoScrolls: true))
        #expect(ControlKind.scrollingText(autoScrolls: true).definitionID == 433)
    }

    @Test func theScrollBarMovesTheText() throws {
        let control = box(), bar = try #require(control.textScrollBar)
        #expect(bar.maximum > 0 && bar.value == 0)
        #expect(control.hitTest(Point(v: 12, h: 140)) == .upButton && control.hitTest(Point(v: 64, h: 140)) == .downButton)
        #expect(control.hitTest(Point(v: 30, h: 40)) == .none)
        #expect(!control.scrollText(part: .upButton) && control.scrollText(part: .downButton))
        let line = control.textScrollOffset
        #expect(line > 0 && control.scrollText(part: .pageDown) && control.textScrollOffset > 2 * line)
        control.textScrollOffset = 99999
        #expect(control.textScrollOffset == Int(bar.maximum) && !control.scrollText(part: .downButton))
        control.rewindText()
        #expect(control.textScrollOffset == 0)
    }

    @Test func aBoxThatScrollsItselfKeepsItsDelays() {
        let control = box(autoScrolls: true)
        #expect(control.textScrollBar == nil && !control.scrollText(part: .downButton))
        control.delayBeforeScrolling = 60
        control.delayBetweenScrolls = 5
        // The tick count is about to wrap.
        let start = UInt32.max - 30
        #expect(!control.scrollText(now: start) && !control.scrollText(now: start &+ 59))
        #expect(control.scrollText(now: start &+ 60) && control.textScrollOffset == 1)
        #expect(!control.scrollText(now: start &+ 64) && control.scrollText(now: start &+ 65))
        control.scrollAmount = 10000
        #expect(control.scrollText(now: start &+ 70))
        // At the end it waits as at first, then begins again.
        #expect(!control.scrollText(now: start &+ 129))
        #expect(control.scrollText(now: start &+ 130) && control.textScrollOffset == 0)
        control.isScrollAnimating = false
        #expect(!control.scrollText(now: start &+ 1000))
    }

    @Test func aTextThatFitsStays() {
        let control = box(autoScrolls: true, lines: 1)
        #expect(!control.scrollText(now: 1) && !control.scrollText(now: 100))
        #expect(box(lines: 1).textScrollBar?.maximum == 0)
    }

    @Test func itDrawsWhatShowsInItsRectangle() {
        for control in [box(), box(autoScrolls: true)] {
            let first = pixels(control)
            #expect(first.outside == 0 && first.all.contains { $0 != .white })
            control.textScrollOffset = 9
            let second = pixels(control)
            #expect(second.outside == 0 && second.all != first.all)
        }
    }
}
