import Testing
import GraphiteCore
import Graphite2D
import GraphiteControls
import GraphiteDialogs
import GraphiteWindows

@Suite struct DialogDrawingTests {

    private let screen = Rect(top: 0, left: 0, bottom: 200, right: 300)

    private func port() -> Port {
        let pixels = PixelBuffer(bounds: screen, format: .argb32)
        pixels.fill(screen, with: pixels.value(for: .white))
        return Port(pixels: pixels)
    }

    private func dark(_ port: Port, in area: Rect) -> Int {
        var count = 0
        for v in area.top..<area.bottom {
            for h in area.left..<area.right where isDark(port, Point(v: v, h: h)) { count += 1 }
        }
        return count
    }

    private func isDark(_ port: Port, _ point: Point) -> Bool {
        guard let color = port.pixels?.color(at: point) else { return false }
        return Int(color.red) + Int(color.green) + Int(color.blue) < 3 * 0x4000
    }

    private func dialog(_ items: [DialogItem]) throws -> Dialog {
        let manager = WindowManager(quickDraw: QuickDraw(screens: [GraphicsDevice.screen(width: 640, height: 480)]))
        let window = try manager.newWindow(windowClass: .document, attributes: [], bounds: Rect(top: 50, left: 50, bottom: 250, right: 350),
                                           title: "")
        let dialog = Dialog(kind: .modeless, bounds: Rect(top: 50, left: 50, bottom: 250, right: 350), items: items)
        try dialog.attach(to: window)
        return dialog
    }

    @Test func aHostsWindowIsKeptWhenTheDialogGoes() throws {
        let made = try dialog([DialogItem(bounds: Rect(top: 10, left: 10, bottom: 30, right: 80), kind: .button, text: "OK")])
        let window = made.window
        #expect(made.control(of: 1)?.kind == .button)
        #expect(throws: MacError.parameter) { try made.attach(to: window!) }
        made.dispose()
        #expect(made.window == nil)
        #expect(window?.isVisible == true)
    }

    @Test func textItemsAreDrawnWithTheirParamText() throws {
        let made = try dialog([
            DialogItem(bounds: Rect(top: 10, left: 10, bottom: 30, right: 200), kind: .staticText, text: "^0"),
            DialogItem(bounds: Rect(top: 60, left: 20, bottom: 76, right: 120), kind: .editText, text: ""),
            DialogItem(bounds: Rect(top: 100, left: 10, bottom: 120, right: 80), kind: .button, text: "OK"),
        ])
        let drawn = port()
        made.draw(in: drawn)
        #expect(dark(drawn, in: Rect(top: 10, left: 10, bottom: 30, right: 200)) == 0)
        #expect(dark(drawn, in: Rect(top: 100, left: 10, bottom: 120, right: 80)) > 0)
        // The edit text's frame, 3 pixels out.
        #expect(isDark(drawn, Point(v: 57, h: 60)))
        #expect(isDark(drawn, Point(v: 78, h: 60)))

        made.setParamText("Hello", "", "", "")
        made.draw(in: drawn)
        #expect(dark(drawn, in: Rect(top: 10, left: 10, bottom: 30, right: 200)) > 0)
    }

    @Test func hiddenItemsAreNotDrawn() throws {
        let made = try dialog([DialogItem(bounds: Rect(top: 10, left: 10, bottom: 30, right: 200), kind: .staticText, text: "Words")])
        made.hideItem(1)
        let drawn = port()
        made.draw(in: drawn)
        #expect(dark(drawn, in: screen) == 0)
        #expect(Dialog.editTextFrame(of: Rect(top: 10, left: 10, bottom: 20, right: 20)) == Rect(top: 7, left: 7, bottom: 23, right: 23))
    }

    @Test func controlResourcesCanComeFromTheHost() throws {
        let made = try dialog([DialogItem(bounds: Rect(top: 10, left: 10, bottom: 30, right: 80), kind: .control, resourceID: 128)])
        #expect(made.control(of: 1) == nil)
        let checkBox: [UInt8] = [0, 10, 0, 10, 0, 30, 0, 90, 0, 1, 1, 0, 0, 1, 0, 0, 0, 1, 0, 0, 0, 0, 2, 0x4F, 0x4B]
        try made.setControlResource(checkBox, id: 128)
        #expect(made.control(of: 1)?.kind == .checkBox)
        #expect(throws: MacError.self) { try made.setControlResource([0, 1], id: 129) }
    }
}
