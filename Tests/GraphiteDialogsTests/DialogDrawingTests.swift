import Testing
import GraphiteCore
import Graphite2D
import GraphiteControls
import GraphiteDialogs
import GraphiteText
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

    /// Inside Macintosh: Macintosh Toolbox Essentials puts the icon at
    /// (10, 20, 42, 52), before the items are drawn.
    @Test(arguments: [AlertKind.stop, .note, .caution]) func anAlertsIconIsAtItsUpperLeft(_ kind: AlertKind) throws {
        let alert = try dialog([DialogItem(bounds: Rect(top: 20, left: 30, bottom: 40, right: 60), kind: .editText, text: "")])
        let plain = port(), drawn = port()
        alert.draw(in: plain)
        alert.alertKind = kind
        alert.draw(in: drawn)
        var changed = 0
        for v in screen.top ..< screen.bottom {
            for h in screen.left ..< screen.right where drawn.pixels?.color(at: Point(v: v, h: h)) != plain.pixels?.color(at: Point(v: v, h: h)) {
                changed += 1
                #expect(AlertKind.iconBounds.contains(Point(v: v, h: h)))
            }
        }
        #expect(changed > 100)
        // The item is over the icon.
        #expect(drawn.pixels?.color(at: Point(v: 30, h: 45)) == .white)
        #expect(drawn.foreColor == .black && drawn.pen == plain.pen)
    }

    @Test func anAlertsIcons() {
        #expect([AlertKind.stop, .note, .caution, .plain].map(\.iconID) == [0, 1, 2, nil])
        let drawn = port()
        AlertKind.plain.drawIcon(in: drawn)
        #expect(dark(drawn, in: screen) == 0)
        for kind in [AlertKind.stop, .note, .caution] {
            let alert = StandardAlert(kind: kind, message: "M").dialog(bounds: Rect(top: 0, left: 0, bottom: 130, right: 420))
            #expect(alert.alertKind == kind)
            #expect(alert.itemList.items.allSatisfy { $0.bounds.isEmpty || !$0.bounds.intersects(AlertKind.iconBounds) })
        }
        var plain = StandardAlert(kind: .plain, message: "M")
        #expect(!plain.hasIcon && plain.dialog(bounds: screen).itemBounds(4)?.left == 16)
        plain.hasIcon = true
        #expect(plain.dialog(bounds: screen).itemBounds(4)?.left == 75)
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

    @Test func aControlItemCanHaveTheHostsDefinition() throws {
        let made = try dialog([DialogItem(bounds: Rect(top: 10, left: 10, bottom: 30, right: 80), kind: .control, resourceID: 128)])
        // Definition ID 3205, which no standard kind has.
        let custom: [UInt8] = [0, 10, 0, 10, 0, 30, 0, 90, 0, 4, 1, 0, 0, 9, 0, 1, 12, 133, 0, 0, 0, 7, 2, 0x4F, 0x4B]
        #expect(throws: MacError.self) { try made.setControlResource(custom, id: 128) }
        #expect(made.control(of: 1) == nil)
        try made.setControlResource(custom, id: 128, definition: StandardControlDefinition())
        let control = try #require(made.control(of: 1))
        #expect(control.kind == nil && control.title == "OK" && control.reference == 7)
        #expect(control.value == 4 && control.minimum == 1 && control.maximum == 9 && control.isVisible)
        #expect(control.bounds == Rect(top: 10, left: 10, bottom: 30, right: 90))
        // It is kept when the items change.
        var item = try #require(made.item(1))
        item.isEnabled = false
        made.setItem(1, to: item)
        #expect(made.control(of: 1) === control && !control.isEnabled)
    }

    @Test func movedItemsKeepTheirControls() throws {
        let made = try dialog([
            DialogItem(bounds: Rect(top: 10, left: 10, bottom: 30, right: 80), kind: .button, text: "OK"),
            DialogItem(bounds: Rect(top: 40, left: 10, bottom: 60, right: 90), kind: .control, resourceID: 128),
        ])
        let checkBox: [UInt8] = [0, 10, 0, 10, 0, 30, 0, 90, 0, 1, 1, 0, 0, 1, 0, 0, 0, 1, 0, 0, 0, 0, 2, 0x4F, 0x4B]
        try made.setControlResource(checkBox, id: 128)
        let button = try #require(made.control(of: 1)), check = try #require(made.control(of: 2))
        for number in 1 ... 2 {
            var item = try #require(made.item(number))
            item.bounds = item.bounds.offsetBy(dh: 5, dv: 50)
            made.setItem(number, to: item)
        }
        #expect(made.control(of: 1) === button && button.bounds == Rect(top: 60, left: 15, bottom: 80, right: 85))
        #expect(made.control(of: 2) === check && check.bounds == Rect(top: 90, left: 15, bottom: 110, right: 95))
    }

    @Test func aDialogGrowsToHoldItsText() throws {
        let made = try dialog([
            DialogItem(bounds: Rect(top: 10, left: 10, bottom: 26, right: 110), kind: .staticText, text: "Short"),
            DialogItem(bounds: Rect(top: 40, left: 10, bottom: 56, right: 110), kind: .staticText, text: "^0"),
            DialogItem(bounds: Rect(top: 60, left: 10, bottom: 80, right: 80), kind: .button, text: "OK"),
            DialogItem(bounds: Rect(top: 40, left: 200, bottom: 60, right: 280), kind: .button, text: "Beside"),
        ])
        let drawn = port()
        #expect(try !made.sizeToText(in: drawn))
        made.setParamText("Many words that will not all go on one line of this item", "", "", "")
        let height = Int(made.bounds.height)
        #expect(try made.sizeToText(in: drawn))
        let grown = Int(made.bounds.height) - height
        #expect(grown > 0 && made.window?.contentBounds == made.bounds)
        #expect(made.itemBounds(1) == Rect(top: 10, left: 10, bottom: 26, right: 110))
        #expect(made.itemBounds(2) == Rect(top: 40, left: 10, bottom: Int16(56 + grown), right: 110))
        #expect(made.control(of: 3)?.bounds == Rect(top: Int16(60 + grown), left: 10, bottom: Int16(80 + grown), right: 80))
        #expect(made.itemBounds(4)?.top == 40)
        #expect(try !made.sizeToText(in: drawn))
        // All of the text is drawn in the item's new rectangle.
        made.draw(in: drawn)
        #expect(dark(drawn, in: Rect(top: Int16(56 + grown - 14), left: 10, bottom: Int16(56 + grown), right: 110)) > 0)
    }

    /// A face of blank glyphs, whose lines are 40 tall.
    private final class Tall: FontFace {
        let familyName = "Tall"
        func metrics(size: Int) -> FontMetrics { FontMetrics(ascent: 30, descent: 10, widMax: 8, leading: 0) }
        func glyph(for character: Unicode.Scalar, size: Int) -> GlyphImage? { .blank(advance: 5) }
    }

    @Test func aDialogsFontIsItsTexts() throws {
        let fonts = FontRegistry()
        let tall = fonts.register(Tall())
        let made = try dialog([DialogItem(bounds: Rect(top: 10, left: 10, bottom: 30, right: 290), kind: .staticText, text: "Some words")])
        let drawn = port()
        #expect(try !made.sizeToText(in: drawn, fonts: fonts))
        made.textFont = tall
        #expect(try made.sizeToText(in: drawn, fonts: fonts))
        #expect(made.itemBounds(1)?.height == 40)
        // The port's own font is left as it was.
        made.draw(in: drawn, fonts: fonts)
        #expect(drawn.text == port().text)
    }
}
