import Testing
import GraphiteCore
import GraphiteMenus

@Suite struct MenuDefinitionTests {

    /// The width of a text in the Chicago look: wide.
    private func measure(_ text: PascalString) -> Int16 {
        Int16(text.count * 8)
    }

    @Test func standardSizes() {
        let definition = StandardMenuDefinition()
        #expect(definition.menuBarHeight == 20)
        #expect(definition.itemHeight == 16)
        #expect(definition.menuHeight(itemCount: 5) == 80)
        #expect(definition.menuHeight(itemCount: 0) == 0)
        // A menu's width: the margins, the widest text, and a column each
        // for the marks, icons and keys that are there.
        var items = [MenuItem(text: "About SurfWriter…"),
                     MenuItem(text: "Cut"),
                     MenuItem(text: "Paste")]
        #expect(definition.menuWidth(of: items, attributes: [], measuring: measure) == 2 + 17 * 8 + 2)
        items[0].icon = 1
        #expect(definition.menuWidth(of: items, attributes: [], measuring: measure) == 2 + 16 + 17 * 8 + 2)
        items[1].mark = .checkmark
        #expect(definition.menuWidth(of: items, attributes: [], measuring: measure) == 2 + 16 + 16 + 17 * 8 + 2)
        items[2].key = UInt8(ascii: "V")
        #expect(definition.menuWidth(of: items, attributes: [], measuring: measure) == 2 + 16 + 16 + 17 * 8 + 16 + 2)
        // kMenuAttrExcludesMarkColumn keeps none for the marks.
        #expect(definition.menuWidth(of: items, attributes: [.excludesMarkColumn], measuring: measure)
            == 2 + 16 + 17 * 8 + 16 + 2)
        // An empty menu: its margins alone.
        #expect(definition.menuWidth(of: [], attributes: [], measuring: measure) == 4)
        // A submenu's $1B is no key column.
        var submenu = [MenuItem(text: "Sizes")]
        submenu[0].key = 0x1B
        #expect(definition.menuWidth(of: submenu, attributes: [], measuring: measure) == 2 + 5 * 8 + 2)
    }

    /// Inside Macintosh: a menu item's rectangle is enlarged to fit a 32 by 32
    /// 'ICON' or a 'cicn' of any size; $1B through $1E in the key's place are
    /// no keys, and with $1C the icon number is a script code.
    @Test func iconsMakeTheirItemsTaller() {
        let definition = StandardMenuDefinition()
        var items = [MenuItem(text: "One", icon: 5), MenuItem(text: "Two"), MenuItem(text: "-", isSeparator: true)]
        #expect(items[0].iconID == 261 && items[0].hasIcon && items[1].iconID == nil && !items[1].hasIcon)
        #expect(definition.menuHeight(of: items) == 16 + 16 + 6 && definition.iconColumnWidth(of: items) == 16)
        items[0].iconSize = Point(v: 32, h: 40)
        items[1].iconSize = Point(v: 8, h: 8)
        items[2].iconSize = Point(v: 32, h: 99)
        #expect(definition.menuHeight(of: items) == 32 + 16 + 6 && definition.iconColumnWidth(of: items) == 40)
        #expect(definition.menuWidth(of: items, attributes: [], measuring: measure) == 2 + 40 + 3 * 8 + 2)
        #expect(definition.hitTest(Point(v: 31, h: 5), in: Rect(top: 0, left: 0, bottom: 54, right: 60), items: items) == 0)
        for key in UInt8(0x1B)...0x1E {
            let item = MenuItem(text: "One", icon: 5, key: key)
            #expect(!item.hasKeyEquivalent && item.iconID == (key == 0x1C ? nil : 261))
            #expect(definition.menuWidth(of: [item], attributes: [], measuring: measure) == (key == 0x1C ? 28 : 44))
        }
        #expect(MenuItem(text: "One", key: UInt8(ascii: "N")).hasKeyEquivalent && !MenuItem(text: "One").hasKeyEquivalent)
    }

    @Test func itemsGeometry() {
        let definition = StandardMenuDefinition()
        let bounds = Rect(top: 40, left: 100, bottom: 120, right: 200)
        #expect(definition.itemRect(at: 0, in: bounds) == Rect(top: 40, left: 100, bottom: 56, right: 200))
        #expect(definition.itemRect(at: 2, in: bounds) == Rect(top: 72, left: 100, bottom: 88, right: 200))
        // mChooseMsg: the item a point is on, from the first.
        #expect(definition.hitTest(Point(v: 45, h: 130), in: bounds, itemCount: 5) == 0)
        #expect(definition.hitTest(Point(v: 71, h: 130), in: bounds, itemCount: 5) == 1)
        #expect(definition.hitTest(Point(v: 100, h: 130), in: bounds, itemCount: 5) == 3)
        // Past the last item there is, or outside the menu, none.
        #expect(definition.hitTest(Point(v: 119, h: 130), in: bounds, itemCount: 2) == nil)
        #expect(definition.hitTest(Point(v: 30, h: 130), in: bounds, itemCount: 5) == nil)
        #expect(definition.hitTest(Point(v: 50, h: 99), in: bounds, itemCount: 5) == nil)
        #expect(definition.hitTest(Point(v: 50, h: 201), in: bounds, itemCount: 5) == nil)
        // The rectangle of an item past the last: below them all.
        #expect(definition.itemRect(at: 5, in: bounds).top == 40 + 5 * 16)
    }
}
