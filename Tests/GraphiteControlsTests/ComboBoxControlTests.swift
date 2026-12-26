import GraphiteCore
import Graphite2D
import GraphiteViews
import Testing
@testable import GraphiteControls

// HIComboBox.h: text to type, finished with an item of the list if it is
// asked for, and a button that shows the list.

@Suite struct ComboBoxControlTests {

    private let area = Rect(top: 0, left: 0, bottom: 40, right: 140)

    private func port() -> Port {
        let pixels = PixelBuffer(bounds: area, format: .argb32)
        pixels.fill(area, with: pixels.value(for: .white))
        return Port(pixels: pixels)
    }

    private func box(_ attributes: ComboBoxList.Attributes = .completes) -> Control {
        let made = Control(kind: .comboBox, bounds: Rect(top: 8, left: 8, bottom: 28, right: 128))
        made.comboBoxList = ComboBoxList(["Berlin", "Bern", "Paris"], attributes: attributes)
        return made
    }

    private func type(_ text: String, into control: Control) {
        for byte in text.utf8 { _ = control.type(byte, in: port()) }
    }

    @Test func parts() {
        let control = box()
        #expect(control.isEditText && !control.isPassword && control.supportsFocus && control.kind?.definitionID == nil)
        #expect(control.comboBoxButton == Rect(top: 8, left: 110, bottom: 28, right: 128))
        #expect(control.hitTest(Point(v: 12, h: 109)) == .editText && control.hitTest(Point(v: 12, h: 110)) == .comboBoxDisclosure)
        #expect(control.hitTest(Point(v: 2, h: 110)) == .none)
        control.disable()
        #expect(control.hitTest(Point(v: 12, h: 110)) == .disabled)
    }

    @Test func whatIsTypedIsFinished() {
        let control = box()
        type("b", into: control)
        #expect(control.text == Array("berlin".utf8) && control.selection == 1 ..< 6)
        type("ern", into: control)
        #expect(control.text == Array("bern".utf8) && control.selection == 4 ..< 4)
        type("\u{8}", into: control)
        #expect(control.text == Array("ber".utf8) && control.selection == 3 ..< 3)
        type("x", into: control)
        #expect(control.text == Array("berx".utf8))
        let took = control.type(0x0D, in: port())
        #expect(!took && control.text == Array("berx".utf8))
    }

    @Test func onlyIfAskedAndAtTheEnd() {
        let plain = box([])
        type("b", into: plain)
        #expect(plain.text == Array("b".utf8))
        let control = box()
        control.text = Array("er".utf8)
        control.selection = 0 ..< 0
        type("b", into: control)
        #expect(control.text == Array("ber".utf8) && control.selection == 1 ..< 1)
    }

    @Test func choosing() {
        let control = box()
        #expect(control.chooseComboBoxItem(2) && control.text == Array("Paris".utf8) && control.selection == 0 ..< 5)
        #expect(!control.chooseComboBoxItem(3) && !control.chooseComboBoxItem(-1) && control.text == Array("Paris".utf8))
        #expect(!Control(kind: .editText(isPassword: false), bounds: area).chooseComboBoxItem(0))
    }

    @Test func itDraws() {
        func pixels(_ change: (Control) -> Void) -> [UInt32] {
            let control = box(), port = port()
            change(control)
            control.draw(in: port)
            var values: [UInt32] = []
            for v in area.top ..< area.bottom { for h in area.left ..< area.right { values.append(port.pixels?.value(at: Point(v: v, h: h)) ?? 0) } }
            return values
        }
        let plain = pixels { _ in }
        let isDrawn = Set(plain).count > 1
        #expect(isDrawn)
        let hasText = pixels { $0.text = Array("Paris".utf8) } != plain
        #expect(hasText)
        let showsPress = pixels { $0.hilitedPart = .comboBoxDisclosure } != plain
        #expect(showsPress)
        // Text too long for its place stays off the button.
        let long = pixels { $0.text = Array(repeating: 0x57, count: 40) }, width = Int(area.width)
        let isClear = (9 ..< 27).allSatisfy { v in (111 ..< 127).allSatisfy { h in long[v * width + h] == plain[v * width + h] } }
        #expect(isClear)
    }
}
