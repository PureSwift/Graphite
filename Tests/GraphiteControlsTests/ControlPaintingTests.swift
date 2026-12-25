import Testing
import GraphiteCore
import Graphite2D
import GraphiteAppearance
@testable import GraphiteControls

// The standard controls drawn in a port: the theme's button and the title,
// the Platinum scroll bar, and nothing for a hidden control.

@Suite struct ControlPaintingTests {

    private let area = Rect(top: 0, left: 0, bottom: 100, right: 200)

    private func port() -> Port {
        let pixels = PixelBuffer(bounds: area, format: .argb32)
        pixels.fill(area, with: pixels.value(for: .white))
        return Port(pixels: pixels)
    }

    private func darkPixels(_ port: Port, in rect: Rect) -> Int {
        var count = 0
        for v in rect.top ..< rect.bottom {
            for h in rect.left ..< rect.right {
                guard let color = port.pixels?.color(at: Point(v: v, h: h)) else { continue }
                if Int(color.red) + Int(color.green) + Int(color.blue) < 3 * 0x4000 { count += 1 }
            }
        }
        return count
    }

    private func changedPixels(_ port: Port, in rect: Rect) -> Int {
        var count = 0
        for v in rect.top ..< rect.bottom {
            for h in rect.left ..< rect.right where port.pixels?.color(at: Point(v: v, h: h)) != .white { count += 1 }
        }
        return count
    }

    @Test func aButtonIsTheThemesButtonWithItsTitle() {
        let drawn = port()
        let button = Control(kind: .button, bounds: Rect(top: 10, left: 10, bottom: 30, right: 90), title: "OK")
        button.draw(in: drawn)
        #expect(changedPixels(drawn, in: Rect(top: 10, left: 10, bottom: 11, right: 90)) > 0)
        #expect(darkPixels(drawn, in: Rect(top: 12, left: 30, bottom: 28, right: 70)) > 0)
        #expect(changedPixels(drawn, in: Rect(top: 40, left: 0, bottom: 100, right: 200)) == 0)
        #expect(drawn.foreColor == .black && drawn.pen.location == .zero)
    }

    @Test func aCheckedBoxDiffersFromAnEmptyOne() {
        let bounds = Rect(top: 10, left: 10, bottom: 28, right: 120)
        let empty = port(), checked = port()
        let box = Control(kind: .checkBox, bounds: bounds, title: "Box")
        box.draw(in: empty)
        box.value = 1
        box.draw(in: checked)
        let mark = Rect(top: 10, left: 10, bottom: 28, right: 30)
        #expect(changedPixels(empty, in: mark) > 0)
        #expect(empty.pixels?.bytes != checked.pixels?.bytes)
    }

    @Test func anInactiveTitleIsGrey() {
        let active = port(), inactive = port()
        let button = Control(kind: .button, bounds: Rect(top: 10, left: 10, bottom: 30, right: 90), title: "OK")
        button.draw(in: active)
        button.deactivate()
        #expect(button.drawState == .inactive)
        button.draw(in: inactive)
        let title = Rect(top: 12, left: 30, bottom: 28, right: 70)
        #expect(darkPixels(active, in: title) > darkPixels(inactive, in: title))
    }

    @Test func statesFollowTheControl() {
        let button = Control(kind: .button, bounds: Rect(top: 0, left: 0, bottom: 20, right: 60))
        #expect(button.drawState == .active)
        button.hilite(.button)
        #expect(button.drawState == .pressed)
        button.hilite(.none)
        button.disable()
        #expect(button.drawState == .unavailable)
        button.deactivate()
        #expect(button.drawState == .unavailableInactive)
    }

    @Test func aScrollBarIsThePlatinumBar() {
        let drawn = port(), expected = port()
        let bounds = Rect(top: 0, left: 184, bottom: 100, right: 200)
        let bar = Control(kind: .scrollBar, bounds: bounds)
        bar.maximum = 10
        bar.value = 5
        bar.draw(in: drawn)
        PlatinumScrollBar(appearance: .active, value: 5, minimum: 0, maximum: 10).draw(bounds: bounds, in: expected)
        #expect(drawn.pixels?.bytes == expected.pixels?.bytes)
    }

    @Test func aHiddenControlIsNotDrawn() {
        let drawn = port()
        let button = Control(kind: .button, bounds: Rect(top: 10, left: 10, bottom: 30, right: 90), title: "OK")
        button.hide()
        button.draw(in: drawn)
        #expect(changedPixels(drawn, in: area) == 0)
    }

    @Test func aGroupBoxIsAFrameWithItsTitle() {
        let drawn = port()
        let group = Control(kind: .groupBox, bounds: Rect(top: 10, left: 10, bottom: 90, right: 190), title: "Group")
        group.draw(in: drawn)
        #expect(group.supportsEmbedding)
        #expect(changedPixels(drawn, in: Rect(top: 85, left: 10, bottom: 90, right: 190)) > 0)
        #expect(darkPixels(drawn, in: Rect(top: 10, left: 18, bottom: 24, right: 60)) > 0)
        #expect(changedPixels(drawn, in: Rect(top: 40, left: 40, bottom: 60, right: 160)) == 0)
    }

    @Test func staticTextIsDrawnInLinesThatFit() {
        let lines = Control.lines(of: Array("one two three".utf8), width: 30) { $0.count * 5 }
        #expect(lines.map { String(decoding: $0, as: UTF8.self) } == ["one", "two", "three"])
        let returns = Control.lines(of: Array("a\rb".utf8), width: 100) { $0.count * 5 }
        #expect(returns.count == 2)

        let drawn = port()
        let label = Control(kind: .staticText, bounds: Rect(top: 10, left: 10, bottom: 50, right: 190))
        label.text = Array("Hello".utf8)
        label.draw(in: drawn)
        #expect(darkPixels(drawn, in: Rect(top: 10, left: 10, bottom: 26, right: 60)) > 0)
        #expect(!label.supportsEmbedding)
    }

    @Test func aUserPaneDrawsNothingOfItsOwn() {
        let drawn = port()
        let pane = Control(kind: .userPane, bounds: Rect(top: 10, left: 10, bottom: 90, right: 190))
        pane.draw(in: drawn)
        #expect(pane.supportsEmbedding)
        #expect(changedPixels(drawn, in: area) == 0)
        #expect(pane.hitTest(Point(v: 20, h: 20)) == .none)
    }

    @Test func theNewKindsReadFromTheirDefinitionIDs() {
        for kind in [ControlKind.userPane, .groupBox, .secondaryGroupBox, .staticText] {
            #expect(kind.definitionID.flatMap { ControlKind(definitionID: $0) } == kind)
        }
    }
}
