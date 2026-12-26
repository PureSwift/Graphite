import GraphiteCore
import Graphite2D
import Testing
@testable import GraphiteControls

// HISearchField.h: text to type between a search icon, which can have a
// menu, and a cancel icon.

@Suite struct SearchFieldControlTests {

    private let area = Rect(top: 0, left: 0, bottom: 40, right: 180)

    private func port() -> Port {
        let pixels = PixelBuffer(bounds: area, format: .argb32)
        pixels.fill(area, with: pixels.value(for: .white))
        return Port(pixels: pixels)
    }

    private func field(_ attributes: SearchField.Attributes = [.cancel, .searchIcon], hasMenu: Bool = false) -> Control {
        let made = Control(kind: .searchField, bounds: Rect(top: 8, left: 8, bottom: 28, right: 168))
        made.searchField = SearchField(attributes: attributes, hasMenu: hasMenu)
        return made
    }

    @Test func aMenuBringsTheIcon() {
        var field = SearchField(attributes: .cancel, hasMenu: true)
        #expect(field.attributes == [.cancel, .searchIcon])
        field.change(set: [], clear: [.searchIcon, .cancel])
        #expect(field.attributes == .searchIcon)
        field.hasMenu = false
        #expect(field.attributes == [])
        // An icon can be there without a menu.
        field.change(set: .searchIcon, clear: [])
        #expect(field.attributes == .searchIcon && !field.hasMenu)
    }

    @Test func parts() {
        let control = field()
        #expect(control.isEditText && !control.isPassword && control.supportsFocus && control.kind?.definitionID == nil)
        #expect(control.searchIconBounds == Rect(top: 8, left: 8, bottom: 28, right: 26))
        #expect(control.searchCancelBounds == Rect(top: 8, left: 150, bottom: 28, right: 168))
        #expect(control.hitTest(Point(v: 12, h: 25)) == .searchFieldMenu && control.hitTest(Point(v: 12, h: 26)) == .editText)
        #expect(control.hitTest(Point(v: 12, h: 150)) == .searchFieldCancel && control.hitTest(Point(v: 2, h: 150)) == .none)
        #expect(field(hasMenu: true).searchIconBounds.right == 32)
        let plain = field([])
        #expect(plain.hitTest(Point(v: 12, h: 9)) == .editText && plain.hitTest(Point(v: 12, h: 160)) == .editText)
        control.disable()
        #expect(control.hitTest(Point(v: 12, h: 10)) == .disabled)
    }

    @Test func aNarrowFieldHasNoOverlap() {
        let control = field()
        control.bounds.right = 30
        #expect(control.searchCancelBounds == Rect(top: 8, left: 26, bottom: 28, right: 30))
        control.draw(in: port())
    }

    @Test func typing() {
        let control = field(), port = port()
        for byte in "tea".utf8 { _ = control.type(byte, in: port) }
        let took = control.type(0x0D, in: port)
        #expect(!took && control.text == Array("tea".utf8))
    }

    @Test func theIconsAreOnWhite() {
        let pixels = PixelBuffer(bounds: area, format: .argb32), control = field()
        control.draw(in: Port(pixels: pixels))
        let white = pixels.value(for: .white)
        let isWhite = pixels.value(at: Point(v: 11, h: 12)) == white && pixels.value(at: Point(v: 11, h: 153)) == white
        #expect(isWhite && control.editBox == Rect(top: 8, left: 26, bottom: 28, right: 150))
    }

    @Test func itDraws() {
        func pixels(_ change: (Control) -> Void) -> [UInt32] {
            let control = field(), port = port()
            change(control)
            control.draw(in: port)
            var values: [UInt32] = []
            for v in area.top ..< area.bottom { for h in area.left ..< area.right { values.append(port.pixels?.value(at: Point(v: v, h: h)) ?? 0) } }
            return values
        }
        let plain = pixels { _ in }
        let hasIcons = pixels { $0.searchField.change(set: [], clear: [.cancel, .searchIcon]) } != plain
        #expect(hasIcons)
        let showsPress = pixels { $0.hilitedPart = .searchFieldCancel } != plain
        #expect(showsPress)
        let described = pixels { $0.searchField.descriptiveText = "Subject" }
        #expect(described != plain)
        // The description gives way to text.
        let typed = pixels { $0.text = Array("tea".utf8) }
        let typedOver = pixels { $0.text = Array("tea".utf8); $0.searchField.descriptiveText = "Subject" }
        #expect(typed != described && typed == typedOver)
        let focused = pixels { $0.focusedPart = .editText; $0.searchField.descriptiveText = "Subject" }
        let focusedPlain = pixels { $0.focusedPart = .editText }
        #expect(focused == focusedPlain)
    }
}
