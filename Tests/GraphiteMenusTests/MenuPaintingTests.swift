import Testing
import GraphiteCore
import Graphite2D
import GraphiteMenus

/// The bar's and the menus' places are this library's own layout; the
/// tests pin it, and that the painter draws inside it.
@Suite struct MenuPaintingTests {

    private let screen = Rect(top: 0, left: 0, bottom: 200, right: 320)

    private func menus() -> (bar: MenuBar, file: Menu, edit: Menu) {
        let file = Menu(menuID: 129, title: "File")
        file.append(classic: "New/N;Open;(-;(Close;Quit/Q")
        let edit = Menu(menuID: 130, title: "Edit")
        edit.append(classic: "Cut;Copy")
        let bar = MenuBar()
        bar.insert(file, beforeID: 0)
        bar.insert(edit, beforeID: 0)
        return (bar, file, edit)
    }

    /// Every character ten pixels wide.
    private func measure(_ text: PascalString) -> Int16 { Int16(text.bytes.count) * 10 }

    private func canvas() -> (pixels: PixelBuffer, port: Port) {
        let pixels = PixelBuffer(bounds: screen, format: .argb32)
        pixels.fill(screen, with: pixels.value(for: .white))
        return (pixels, Port(pixels: pixels))
    }

    private func colors(in rect: Rect, of pixels: PixelBuffer) -> Set<RGBColor> {
        var found: Set<RGBColor> = []
        for v in rect.top ..< rect.bottom {
            for h in rect.left ..< rect.right {
                if let color = pixels.color(at: Point(v: v, h: h)) { found.insert(color) }
            }
        }
        return found
    }

    @Test func titlesRunFromTheLeft() {
        let (bar, _, _) = menus()
        let layout = MenuBarLayout(menuBar: bar, screen: screen, height: 20, measuring: measure)
        #expect(layout.bounds == Rect(top: 0, left: 0, bottom: 20, right: 320))
        // Four characters and the theme's 18 pixels around a title.
        #expect(layout.titles[129] == Rect(top: 0, left: 10, bottom: 20, right: 68))
        #expect(layout.titles[130] == Rect(top: 0, left: 68, bottom: 20, right: 126))
        #expect(layout.menuID(at: Point(v: 5, h: 70)) == 130 && layout.menuID(at: Point(v: 5, h: 200)) == nil)
        #expect(layout.menuID(at: Point(v: 25, h: 20)) == nil)
    }

    @Test func aMenuOpensUnderItsTitleOrAtAnItem() {
        let (_, file, _) = menus()
        let size = file.size(measuring: measure)
        // Four items of 16 pixels and a separator of 6.
        #expect(size.height == 70 && size.width > 50)
        let title = Rect(top: 0, left: 10, bottom: 20, right: 68)
        let open = file.bounds(below: title, on: screen, measuring: measure)
        #expect(open == Rect(top: 20, left: 10, bottom: 90, right: 10 + size.width))
        let pushed = file.bounds(below: Rect(top: 0, left: 300, bottom: 20, right: 320), on: screen, measuring: measure)
        #expect(pushed.right == 320 && pushed.width == Int(size.width))
        let third = file.bounds(poppedUpAt: Point(v: 100, h: 50), item: 2, measuring: measure)
        #expect(third == Rect(top: 84, left: 50, bottom: 154, right: 50 + size.width))
        #expect(file.bounds(poppedUpAt: Point(v: 100, h: 50), item: 0, measuring: measure).top == 100)
        #expect(file.bounds(poppedUpAt: Point(v: 100, h: 50), item: 9, measuring: measure).top == 100)
    }

    @Test func theBarIsDrawnInItsBounds() {
        let (bar, _, _) = menus()
        let (pixels, port) = canvas()
        let painter = MenuPainter()
        let layout = MenuBarLayout(menuBar: bar, screen: screen, height: 20) { painter.width(of: $0, in: port) }
        let before = (port.text, port.foreColor)
        painter.draw(bar, layout: layout, in: port)
        #expect(port.text == before.0 && port.foreColor == before.1)
        #expect(colors(in: Rect(top: 19, left: 0, bottom: 20, right: 320), of: pixels) == [.black])
        #expect(colors(in: Rect(top: 20, left: 0, bottom: 200, right: 320), of: pixels) == [.white])
        let file = layout.titles[129]!
        #expect(colors(in: Rect(top: 0, left: file.left, bottom: 19, right: file.right), of: pixels).contains(.black))
        // A hilited title is filled, and its text is white.
        bar.hilite(menuID: 129)
        painter.draw(bar, layout: layout, in: port)
        let hilited = colors(in: Rect(top: 0, left: file.left, bottom: 19, right: file.right), of: pixels)
        #expect(hilited.contains(.white) && !hilited.contains(.black) && hilited.count >= 2)
        let edit = layout.titles[130]!
        #expect(colors(in: Rect(top: 0, left: edit.left, bottom: 19, right: edit.right), of: pixels).contains(.black))
    }

    @Test func aMenuIsDrawnInItsFrame() {
        let (_, file, _) = menus()
        let (pixels, port) = canvas()
        let painter = MenuPainter()
        let bounds = file.bounds(below: Rect(top: 0, left: 10, bottom: 20, right: 68), on: screen) {
            painter.width(of: $0, in: port)
        }
        painter.draw(file, bounds: bounds, hilitedItem: 1, in: port)
        let gray = RGBColor(red: 0x7777, green: 0x7777, blue: 0x7777)
        // The frame is a pixel outside the bounds, and nothing is drawn past it.
        #expect(pixels.color(at: Point(v: bounds.top - 1, h: bounds.left - 1)) == .black)
        #expect(pixels.color(at: Point(v: bounds.bottom, h: bounds.right)) == .black)
        #expect(pixels.color(at: Point(v: bounds.bottom + 1, h: bounds.right + 1)) == .white)
        func row(_ index: Int) -> Rect { file.definition.itemRect(at: index, in: bounds, items: file.items) }
        // The first item: black text on white, with its command key.
        #expect(colors(in: row(0), of: pixels) == [.white, .black])
        let keyColumn = Rect(top: row(0).top, left: row(0).right - 24, bottom: row(0).bottom, right: row(0).right)
        #expect(colors(in: keyColumn, of: pixels).contains(.black))
        // The hilited one: white text on the highlight.
        let hilited = colors(in: row(1), of: pixels)
        #expect(hilited.contains(.white) && !hilited.contains(.black) && hilited.count == 2)
        // The separator is a gray line, and the disabled item's text is gray.
        #expect(colors(in: row(2), of: pixels) == [.white, gray])
        #expect(colors(in: row(3), of: pixels) == [.white, gray])
        // A disabled item isn't hilited.
        painter.draw(file, bounds: bounds, hilitedItem: 3, in: port)
        #expect(colors(in: row(3), of: pixels) == [.white, gray])
        #expect(colors(in: row(1), of: pixels) == [.white, .black])
    }

    @Test func aMenusIconsAreBetweenTheMarksAndTheText() {
        let menu = Menu(menuID: 131, title: "View")
        menu.append(classic: "One;Two;(Three;Four")
        menu[0].mark = .checkmark
        menu[0].icon = 1
        menu[0].iconSize = Point(v: 32, h: 32)
        menu[1].icon = 2
        menu[2].iconSize = Point(v: 20, h: 10)
        let (_, port) = canvas()
        let painter = MenuPainter()
        let bounds = Rect(top: 10, left: 20, bottom: 10 + 32 + 16 + 20 + 16, right: 200)
        func places(hilited: Int?) -> [MenuItemIconPlace] {
            var found: [MenuItemIconPlace] = []
            painter.draw(menu, bounds: bounds, hilitedItem: hilited, in: port) { found.append($0) }
            return found
        }
        // The marks' column is from 22 and the icons', 32 wide, from 38.
        let first = Rect(top: 10, left: 38, bottom: 42, right: 70), second = Rect(top: 42, left: 46, bottom: 58, right: 62)
        let third = Rect(top: 58, left: 49, bottom: 78, right: 59)
        var shown = places(hilited: 1)
        #expect(shown.map(\.item) == [0, 1, 2] && shown.map(\.bounds) == [first, second, third])
        #expect(shown.map(\.isEnabled) == [true, true, false] && shown.map(\.isHilited) == [false, true, false])
        menu[0].isIconEnabled = false
        shown = places(hilited: nil)
        #expect(shown.map(\.isEnabled) == [false, true, false] && !shown.contains { $0.isHilited })
    }

    /// Inside Macintosh: a triangle in the key's place says an item has a
    /// submenu.
    @Test func aSubmenusTitleHasATriangle() {
        let menu = Menu(menuID: 131, title: "View")
        menu.append(classic: "One;Two")
        let plain = menu.size(measuring: measure).width
        menu[0].submenuID = 9
        #expect(menu.size(measuring: measure).width == plain + 16)
        let (pixels, port) = canvas()
        let bounds = Rect(top: 10, left: 20, bottom: 42, right: 200)
        MenuPainter().draw(menu, bounds: bounds, hilitedItem: nil, in: port)
        func ink(_ v: Int16, _ h: Int16) -> Bool { pixels.color(at: Point(v: v, h: h)) == .black }
        // Nine pixels tall at its left, and one at its right.
        #expect(ink(14, 190) && ink(22, 190) && !ink(13, 190) && !ink(23, 190))
        #expect(ink(18, 194) && !ink(17, 194) && !ink(19, 194) && !ink(18, 195) && !ink(18, 189))
        #expect(colors(in: Rect(top: 26, left: 184, bottom: 42, right: 200), of: pixels) == [.white])
    }

    @Test func aSubmenuOpensBesideItsTitle() {
        let (_, file, edit) = menus()
        let parent = Rect(top: 20, left: 10, bottom: 90, right: 110), size = edit.size(measuring: measure)
        func place(_ item: Int, _ parent: Rect) -> Rect { edit.bounds(asSubmenuOf: item, of: file, at: parent, on: screen, measuring: measure) }
        #expect(place(1, parent) == Rect(top: 36, left: 110, bottom: 36 + size.height, right: 110 + size.width))
        // No room on the right, or below.
        #expect(place(0, parent.offsetBy(dh: 200, dv: 0)).right == 210)
        #expect(place(4, parent.offsetBy(dh: 0, dv: 100)).bottom == 200)
    }

    @Test func aPoppedUpMenuEndsAtTheFirstRelease() {
        let (bar, file, _) = menus()
        let bounds = Rect(top: 50, left: 50, bottom: 120, right: 150)
        var tracker = MenuTracker(menuBar: bar, poppingUp: file, bounds: bounds)
        #expect(tracker.openMenu === file && tracker.hilitedItem == nil)
        tracker.move(to: Point(v: 70, h: 60))
        #expect(tracker.hilitedItem == 1)
        #expect(tracker.mouseUp(at: Point(v: 70, h: 60)) == MenuSelection(menuID: 129, itemIndex: 2))
        #expect(tracker.openMenu == nil)
        var away = MenuTracker(menuBar: bar, poppingUp: file, bounds: bounds)
        #expect(away.mouseUp(at: Point(v: 10, h: 10)) == MenuSelection.none)
        // The disabled item is MenuChoice's, and nothing is chosen.
        var disabled = MenuTracker(menuBar: bar, poppingUp: file, bounds: bounds)
        #expect(disabled.mouseUp(at: Point(v: 50 + 16 + 16 + 6 + 2, h: 60)) == MenuSelection.none)
        #expect(disabled.menuChoice == MenuSelection(menuID: 129, itemIndex: 4))
    }
}
