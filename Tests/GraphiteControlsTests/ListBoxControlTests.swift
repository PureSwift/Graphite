import Testing
import GraphiteCore
import Graphite2D
@testable import GraphiteControls

// The list box's frame, its part and its focus. The part code is
// documented; the cells are its host's.

@Suite struct ListBoxControlTests {

    @Test func theWholeBoxIsOnePart() {
        #expect(ControlKind(definitionID: 352) == .listBox(sizesItself: false))
        #expect(ControlKind(definitionID: 353) == .listBox(sizesItself: true))
        #expect(ControlKind.listBox(sizesItself: true).definitionID == 353)
        let box = Control(kind: .listBox(sizesItself: false), bounds: Rect(top: 5, left: 5, bottom: 45, right: 65))
        #expect(box.hitTest(Point(v: 6, h: 6)) == .listBox && box.hitTest(Point(v: 4, h: 6)) == .none)
        #expect(ControlPart.listBox.rawValue == 24 && ControlPart.listBoxDoubleClick.rawValue == 25)
        box.disable()
        #expect(box.hitTest(Point(v: 6, h: 6)) == .disabled)
    }

    @Test func itTakesTheFocus() throws {
        let list = ControlList(), box = Control(kind: .listBox(sizesItself: false), bounds: Rect(top: 5, left: 5, bottom: 45, right: 65))
        _ = try list.createRoot()
        list.add(box)
        try list.advanceFocus()
        #expect(box.focusedPart == .listBox)
    }

    @Test func itDrawsAFrameAroundWhite() {
        let area = Rect(top: 0, left: 0, bottom: 50, right: 70), pixels = PixelBuffer(bounds: area, format: .argb32)
        pixels.fill(area, with: pixels.value(for: .black))
        let box = Control(kind: .listBox(sizesItself: false), bounds: Rect(top: 5, left: 5, bottom: 45, right: 65))
        box.draw(in: Port(pixels: pixels))
        #expect(pixels.color(at: Point(v: 5, h: 5)) != .white && pixels.color(at: Point(v: 44, h: 64)) != .white)
        #expect(pixels.color(at: Point(v: 6, h: 6)) == .white && pixels.color(at: Point(v: 43, h: 63)) == .white)
        #expect(pixels.color(at: Point(v: 4, h: 5)) == .black && pixels.color(at: Point(v: 45, h: 30)) == .black)
    }
}
