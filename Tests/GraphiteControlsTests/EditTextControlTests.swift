import Testing
import GraphiteCore
import Graphite2D
@testable import GraphiteControls

// The edit text control: its definition IDs and part, what typing does to
// its text, and that it draws in its rectangle.

@Suite struct EditTextControlTests {

    private let bounds = Rect(top: 8, left: 8, bottom: 28, right: 108)

    private let area = Rect(top: 0, left: 0, bottom: 40, right: 120)

    private func port() -> Port {
        let pixels = PixelBuffer(bounds: area, format: .argb32)
        pixels.fill(area, with: pixels.value(for: .white))
        return Port(pixels: pixels)
    }

    /// How many pixels in the control's rectangle aren't white.
    private func marks(_ port: Port) -> Int {
        var count = 0
        for v in bounds.top ..< bounds.bottom {
            for h in bounds.left ..< bounds.right where port.pixels?.color(at: Point(v: v, h: h)) != .white { count += 1 }
        }
        return count
    }

    private func field(_ text: String, password: Bool = false) -> Control {
        let control = Control(kind: .editText(isPassword: password), bounds: bounds)
        control.text = Array(text.utf8)
        return control
    }

    @Test func definitionIDsNameTheKinds() {
        #expect(ControlKind(definitionID: 272) == .editText(isPassword: false))
        #expect(ControlKind(definitionID: 274) == .editText(isPassword: true))
        #expect(ControlKind.editText(isPassword: false).definitionID == 272)
        #expect(ControlKind.editText(isPassword: true).definitionID == 274)
    }

    @Test func aClickIsInItsText() {
        let control = field("a")
        #expect(control.hitTest(Point(v: 10, h: 10)) == .editText)
        #expect(control.hitTest(Point(v: 2, h: 10)) == .none)
        control.isEnabled = false
        #expect(control.hitTest(Point(v: 10, h: 10)) == .disabled)
    }

    @Test func settingTheTextPutsTheInsertionPointAtItsEnd() {
        let control = field("abc")
        #expect(control.selection == 3 ..< 3)
        control.selection = 1 ..< 99
        #expect(control.selection == 1 ..< 3)
        #expect(control.replaceSelection(with: Array("XY".utf8)))
        #expect(control.text == Array("aXY".utf8))
        #expect(control.selection == 3 ..< 3)
    }

    @Test func keysEditTheText() {
        let control = field("ab"), port = port()
        #expect(control.type(0x63, in: port))
        #expect(control.text == Array("abc".utf8))
        #expect(control.type(0x1C, in: port))
        #expect(control.selection == 2 ..< 2)
        #expect(control.type(0x08, in: port))
        #expect(control.text == Array("ac".utf8))
        for unused: UInt8 in [0x09, 0x1B, 0x03, 0x7F] { #expect(!control.type(unused, in: port)) }
        #expect(control.text == Array("ac".utf8))
    }

    @Test func aControlThatIsNotTextTakesNoKeys() {
        let button = Control(kind: .button, bounds: bounds)
        #expect(!button.type(0x61, in: port()))
        #expect(!button.replaceSelection(with: [0x61]))
        #expect(button.text.isEmpty)
    }

    @Test func aPasswordShowsBullets() {
        let control = field("no no", password: true)
        #expect(control.shownText == [UInt8](repeating: 0xA5, count: 5))
        #expect(control.text == Array("no no".utf8))
        #expect(control.word(around: 1) == 0 ..< 5)
        #expect(field("no no").word(around: 1) == 0 ..< 2)
    }

    @Test func aPointFindsItsCharacter() {
        let control = field("iiii"), port = port()
        #expect(control.textOffset(at: Point(v: 10, h: 8), in: port) == 0)
        #expect(control.textOffset(at: Point(v: 10, h: 107), in: port) == 4)
    }

    @Test func theInsertionPointShowsOnlyWithTheFocus() throws {
        let list = ControlList(), control = field("")
        try list.createRoot()
        list.add(control)
        let without = port(), with = port()
        control.draw(in: without)
        try list.setFocus(control, part: .editText)
        control.draw(in: with)
        // An inactive control keeps the focus and doesn't show it.
        control.isActive = false
        let inactive = port()
        control.draw(in: inactive)
        #expect(marks(inactive) == 0)
        #expect(marks(without) == 0)
        #expect(marks(with) > 0)
    }
}
