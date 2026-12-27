import Testing
import GraphiteCore
import GraphiteMenus

@Suite struct MenuTests {

    // MARK: Constants

    @Test func constants() {
        #expect(MenuItemStyle.bold.rawValue == 1)
        #expect(MenuItemStyle.italic.rawValue == 2)
        #expect(MenuItemStyle.underline.rawValue == 4)
        #expect(MenuItemStyle.outline.rawValue == 8)
        #expect(MenuItemStyle.shadow.rawValue == 16)
        #expect(MenuItemStyle(rawValue: 32) == .condense)
        #expect(MenuItemStyle(rawValue: 64) == .extend)
        #expect(MenuItemStyle(rawValue: 0) == .plain)
        #expect(MenuMark.none.rawValue == 0)
        #expect(MenuMark.checkmark.rawValue == 0x12)
        #expect(MenuMark.diamond.rawValue == 0x13)
        #expect(MenuMark.command.rawValue == 0x11)
        #expect(MenuMark.shift.rawValue == 0x05)
        #expect(MenuMark.option.rawValue == 0x07)
        #expect(MenuMark.escape.rawValue == 0x1B)
        #expect(MenuMark.downArrow.rawValue == 0x6A)
        #expect(MenuMark("√").map(\.rawValue) == 0xC3)
        #expect(MenuMark("€")?.rawValue == 0xDB)
        #expect(MenuKeyModifiers.shift.rawValue == 1)
        #expect(MenuKeyModifiers.option.rawValue == 2)
        #expect(MenuKeyModifiers.control.rawValue == 4)
        #expect(MenuKeyModifiers.noCommand.rawValue == 8)
        #expect(MenuAttributes.excludesMarkColumn.rawValue == 1)
        #expect(MenuAttributes.autoDisable.rawValue == 4)
        #expect(MenuAttributes.hidden.rawValue == 16)
        #expect(MenuAttributes(rawValue: 1 << 5) == .condenseSeparators)
    }

    // MARK: The classic's AppendMenu strings

    @Test func classicItems() {
        // The text alone: an enabled item, plain, with no furniture.
        var item = MenuItem(classic: "About SurfWriter…")
        #expect(item.text == "About SurfWriter…")
        #expect(item.isEnabled && item.mark == .none && item.key == 0 && item.icon == 0)
        #expect(item.style == .plain && item.commandID == FourCharCode(rawValue: 0) && item.submenuID == 0)
        #expect(!item.isSeparator)
        // A hyphen divides.
        item = MenuItem(classic: "-")
        #expect(item.isSeparator && item.text == "-")
        // '(' disables; an item can be a divider and disabled.
        item = MenuItem(classic: "(-")
        #expect(item.isSeparator && !item.isEnabled)
        // '/' names the keyboard equivalent, and ends the item.
        item = MenuItem(classic: "Cut/X")
        #expect(item.text == "Cut" && item.key == UInt8(ascii: "X"))
        // '<' is followed by the style letters B, I, U, O and S, as many as
        // come; they are greedy, so a text that starts with one needs it
        // held back, as an AppendMenu string kept the classic's own.
        item = MenuItem(classic: "<BIUOS")
        #expect(item.style == [.bold, .italic, .underline, .outline, .shadow])
        #expect(item.text.isEmpty)
        item = MenuItem(classic: "<B1234")
        #expect(item.style == [.bold] && item.text == "1234")
        // '!' is followed by a mark, '^' by an icon: the character's MacRoman
        // code is the icon number, as the classic kept it.
        item = MenuItem(classic: "Zürich!√^A")
        #expect(item.text == "Zürich" && item.mark == MenuMark("√") && item.icon == 65)
        // What follows the key equivalent isn't part of the text.
        item = MenuItem(classic: "Bold/B")
        #expect(item.text == "Bold" && item.key == UInt8(ascii: "B"))
        // A blank item, as a string of spaces made: the spaces are its text.
        item = MenuItem(classic: " ")
        #expect(item.text == " " && !item.isSeparator && item.isEnabled)
        // A disabled item with a shift key and a mark.
        item = MenuItem(classic: "(Save As/S")
        #expect(!item.isEnabled && item.text == "Save As" && item.key == UInt8(ascii: "S"))
    }

    @Test func classicSubmenu() {
        // A submenu: $1B for the key, the submenu's menu ID in the mark —
        // the character whose MacRoman byte is the ID.
        let item = MenuItem(classic: "Size!\t/\u{1B}")
        #expect(item.text == "Size")
        #expect(item.submenuID == 9)
        #expect(item.mark == .none)
        #expect(item.key == 0x1B)
        #expect(!item.isSeparator)
    }

    @Test func appendingClassic() {
        let menu = Menu(menuID: 3, title: "Edit")
        menu.append(classic: "Undo/Z;Cut/X;Copy/X;Paste/V;Clear")
        #expect(menu.count == 5)
        #expect(menu.items.map(\.text) == ["Undo", "Cut", "Copy", "Paste", "Clear"])
        #expect(menu.items[2].key == UInt8(ascii: "X"))
        menu.append(classic: "-;Select All/A")
        #expect(menu.count == 7)
        #expect(menu.items[5].isSeparator)
        #expect(menu.items[6].key == UInt8(ascii: "A"))
        // An empty string adds nothing.
        menu.append(classic: "")
        #expect(menu.count == 7)
        // Blank parts between semicolons are blank items.
        menu.append(classic: "One;;Three")
        #expect(menu.items[8].text.isEmpty)
        #expect(menu.items[9].text == "Three")
    }

    // MARK: The menu

    @Test func makingMenus() {
        let menu = Menu(menuID: 128, title: "File")
        #expect(menu.menuID == 128 && menu.title == "File")
        #expect(menu.count == 0 && menu.isEnabled)
        menu.title = "Document"
        #expect(menu.title == "Document")
        let withAttributes = Menu(menuID: 130, title: "Fonts", attributes: [.hidden, .autoDisable])
        #expect(withAttributes.attributes == [.hidden, .autoDisable])
        withAttributes.changeAttributes(add: .excludesMarkColumn, remove: .hidden)
        #expect(withAttributes.attributes == [.autoDisable, .excludesMarkColumn])
    }

    @Test func items() {
        let menu = Menu(menuID: 3, title: "Edit")
        menu.append(MenuItem(text: "Cut", commandID: "cut "))
        menu.append(MenuItem(text: "Copy", commandID: "copy"))
        menu.append(MenuItem(text: "Paste", commandID: "past"))
        #expect(menu.count == 3)
        #expect(menu.items.map(\.text) == ["Cut", "Copy", "Paste"])
        // InsertMenuItem: at an index, the rest pushed down; past the end,
        // at the end.
        menu.insert(MenuItem(text: "Undo", commandID: "undo"), at: 0)
        menu.insert(MenuItem(text: "Clear"), at: 99)
        #expect(menu.items.map(\.text) == ["Undo", "Cut", "Copy", "Paste", "Clear"])
        // DeleteMenuItem.
        menu.remove(at: 1)
        #expect(menu.items.map(\.text) == ["Undo", "Copy", "Paste", "Clear"])
        // DeleteMenuItems.
        menu.remove(in: 1..<3)
        #expect(menu.items.map(\.text) == ["Undo", "Clear"])
        menu.remove(in: 4..<6)
        #expect(menu.count == 2)
        // DeleteAllMenuItems.
        menu.removeAll()
        #expect(menu.count == 0)
        // Change an item whole, and in parts.
        menu.append(MenuItem(text: "Cut"))
        menu[0] = MenuItem(text: "Cutting")
        #expect(menu[0].text == "Cutting")
        menu.setMark(.checkmark, at: 0)
        #expect(menu[0].mark == .checkmark)
        menu.check(true, at: 0)
        #expect(menu[0].mark == .checkmark)
        menu.check(false, at: 0)
        #expect(menu[0].mark == .none)
        menu.setMark(.diamond, at: 0)
        #expect(menu[0].mark == .diamond)
        menu.setEnabled(false, at: 0)
        #expect(!menu.isEnabled(at: 0))
        menu.setEnabled(true, at: 0)
        #expect(menu.isEnabled(at: 0))
        menu.setKeyEquivalent(UInt8(ascii: "X"), modifiers: [.shift, .option], at: 0)
        #expect(menu[0].key == UInt8(ascii: "X"))
        #expect(menu[0].modifiers == [.shift, .option])
    }

    @Test func commands() {
        let menu = Menu(menuID: 129, title: "File")
        menu.append(MenuItem(text: "New", commandID: "new "))
        menu.append(MenuItem(text: "Open…", commandID: "open"))
        menu.append(MenuItem(text: "Save", commandID: "save"))
        menu.append(MenuItem(text: "Divider"))
        #expect(menu.index(ofCommandID: "save") == 2)
        #expect(menu.item(withCommandID: "open")?.text == "Open…")
        #expect(menu.index(ofCommandID: "nope") == nil)
        // A command ID of 0 is no command: it is never found.
        #expect(menu.index(ofCommandID: FourCharCode(rawValue: 0)) == nil)
    }

    @Test func keys() {
        let menu = Menu(menuID: 129, title: "File")
        menu.append(classic: "New/N;Open…/O;Save/S;Save As…/S")
        menu[3].modifiers = [.shift]
        #expect(menu.index(ofKey: UInt8(ascii: "N"), modifiers: []) == 0)
        #expect(menu.index(ofKey: UInt8(ascii: "S"), modifiers: []) == 2)
        #expect(menu.index(ofKey: UInt8(ascii: "S"), modifiers: [.shift]) == 3)
        #expect(menu.index(ofKey: UInt8(ascii: "S"), modifiers: [.option]) == nil)
        #expect(menu.index(ofKey: UInt8(ascii: "Q"), modifiers: []) == nil)
        // A disabled item's key finds nothing.
        menu.setEnabled(false, at: 0)
        #expect(menu.index(ofKey: UInt8(ascii: "N"), modifiers: []) == nil)
    }

    // MARK: 'MENU' resources

    /// A 'MENU' resource's bytes: the ID, the width and height
    /// placeholders, the definition's resource ID, a placeholder, the
    /// enabled flags, the title, and five bytes an item.
    private func menuBytes(id: Int16, enabledFlags: UInt32, title: String,
                           items: [(text: String, icon: UInt8, key: UInt8, mark: UInt8, style: UInt8)]) -> [UInt8] {
        var bytes: [UInt8] = []
        bytes += [UInt8(UInt16(bitPattern: id) >> 8), UInt8(UInt16(bitPattern: id) & 0xFF)]
        bytes += [0, 0, 0, 0, 0, 0, 0, 0] // width, height, definition ID, placeholder
        bytes += [UInt8(enabledFlags >> 24 & 0xFF), UInt8(enabledFlags >> 16 & 0xFF),
                  UInt8(enabledFlags >> 8 & 0xFF), UInt8(enabledFlags & 0xFF)]
        let titleBytes = MacRoman.encode(title)!
        bytes += [UInt8(titleBytes.count)] + titleBytes
        for item in items {
            let textBytes = MacRoman.encode(item.text)!
            bytes += [UInt8(textBytes.count)] + textBytes
            bytes += [item.icon, item.key, item.mark, item.style]
        }
        bytes += [0]
        return bytes
    }

    @Test func readingResources() throws {
        // The Apple menu of the manual's listing — whose Rez bit string
        // reads its low bit first — with the menu enabled, the About item
        // enabled, the divider disabled.
        let bytes = menuBytes(id: 128, enabledFlags: 0xFFFF_FFFB, title: "apple", items: [
            ("About SurfWriter…", 0, 0, 0, 0),
            ("-", 0, 0, 0, 0),
        ])
        let menu = try Menu(bytes: bytes)
        #expect(menu.menuID == 128)
        #expect(menu.title == "apple")
        #expect(menu.isEnabled)
        #expect(menu.count == 2)
        #expect(menu[0].text == "About SurfWriter…" && menu[0].isEnabled)
        #expect(menu[1].isSeparator && !menu[1].isEnabled)
        // An item's furniture: icon, key, mark and style.
        let edit = try Menu(bytes: menuBytes(id: 3, enabledFlags: 1, title: "Edit", items: [
            ("Bold", 1, 66, 18, 1),
        ]))
        #expect(edit[0].icon == 1)
        #expect(edit[0].key == UInt8(ascii: "B"))
        #expect(edit[0].mark == .checkmark)
        #expect(edit[0].style == .bold)
        // Bit 0 the menu's own state: a disabled menu.
        let disabled = try Menu(bytes: menuBytes(id: 4, enabledFlags: 0, title: "Edit", items: [
            ("Cut", 0, 0, 0, 0),
        ]))
        #expect(!disabled.isEnabled)
        #expect(disabled[0].isEnabled == false)
        // Items past the first 31 are enabled, whatever the flags.
        let many = (0..<35).map { ("Item \($0)", UInt8(0), UInt8(0), UInt8(0), UInt8(0)) }
        let long = try Menu(bytes: menuBytes(id: 5, enabledFlags: 0, title: "Long", items: many))
        #expect(long.count == 35)
        #expect(!long[0].isEnabled)
        #expect(!long[30].isEnabled)
        #expect(long[31].isEnabled && long[34].isEnabled)
        // A submenu, kept as the classic kept it: $1B for the key, the
        // menu ID in the mark field.
        let size = try Menu(bytes: menuBytes(id: 6, enabledFlags: 1, title: "Font", items: [
            ("Sizes", 0, 0x1B, 9, 0),
        ]))
        #expect(size[0].submenuID == 9)
        #expect(size[0].mark == .none)
        #expect(size[0].key == 0x1B)
        // An 'mctb' after the items is ignored, as GetMenu ignored one.
        var withExtra = menuBytes(id: 7, enabledFlags: 1, title: "File", items: [
            ("New", 0, 0, 0, 0),
        ])
        withExtra += [0, 128]
        let ignoring = try Menu(bytes: withExtra)
        #expect(ignoring.count == 1 && ignoring[0].text == "New")
    }

    @Test func theDefinitionOfAResource() throws {
        var bytes = menuBytes(id: 9, enabledFlags: 1, title: "Own", items: [])
        #expect(try Menu(bytes: bytes).definitionResourceID == 0)
        bytes[7] = 200
        #expect(try Menu(bytes: bytes).definitionResourceID == 200)
    }

    /// An item of an 'xmnu' resource, its first four fields and its last
    /// three given.
    private func extension28(_ command: String, _ modifiers: UInt8, _ key: UInt8, _ attributes: [UInt8], indent: UInt8,
                             submenu: UInt8, font: UInt8, glyph: UInt8) -> [UInt8] {
        [0, 1] + Array(command.utf8) + [modifiers, key] + attributes + [0, 0, 0, 5] + [0, 0, 1, 0] + [0, 0, 0, indent]
            + [0, submenu, 0, font, 0, glyph]
    }

    @Test func extendedResources() throws {
        let items = [("Close", UInt8(0), UInt8(87), UInt8(0), UInt8(0)), ("-", 0, 0, 0, 0), ("Close All", 0, 87, 0, 0), ("Last", 0, 0, 0, 0)]
        let menu = try Menu(bytes: menuBytes(id: 8, enabledFlags: 0xFFFF_FFFF, title: "File", items: items))
        // Dynamic and disabled, the second item skipped, the last not there.
        try menu.extendItems(bytes: [0, 1, 0, 3] + extension28("clos", 0, 0, [0, 0, 0, 0], indent: 0, submenu: 0, font: 0, glyph: 0) + [0, 0]
            + extension28("clsa", 2, 0x24, [0, 0, 4, 9], indent: 2, submenu: 12, font: 3, glyph: 0x0B))
        #expect(menu[0].commandID == "clos" && menu[0].isEnabled && menu[0].key == 87 && menu[0].submenuID == 0)
        #expect(menu[1].isSeparator && menu[1].commandID.rawValue == 0)
        let all = menu[2]
        #expect(all.commandID == "clsa" && all.modifiers == .option && all.virtualKey == 0x24 && all.attributes == [.dynamic, .useVirtualKey])
        #expect(!all.isEnabled && all.textEncoding == 5 && all.refCon == 256 && all.indent == 2)
        #expect(all.submenuID == 12 && all.fontID == 3 && all.keyGlyph == 0x0B)
        #expect(menu[3].commandID.rawValue == 0)
        // Version 0 has no key, attributes or indent.
        let old = try Menu(bytes: menuBytes(id: 8, enabledFlags: 0xFFFF_FFFF, title: "File", items: items))
        let bytes = [0, 0, 0, 1] + extension28("clsa", 2, 0x24, [0, 0, 4, 9], indent: 2, submenu: 0, font: 0, glyph: 0)
        try old.extendItems(bytes: bytes)
        #expect(old[0].commandID == "clsa" && old[0].isEnabled && old[0].virtualKey == 0 && old[0].attributes.isEmpty && old[0].indent == 0)
        // Bytes cut short, and a version there isn't, change nothing.
        old[0].commandID = "same"
        #expect(throws: MacError.menuInvalid) { try old.extendItems(bytes: bytes.dropLast(3)) }
        #expect(throws: MacError.menuInvalid) { try old.extendItems(bytes: [0, 2] + bytes.dropFirst(2)) }
        #expect(old[0].commandID == "same")
    }

    @Test func damagedResources() {
        // Cut off inside the enable flags, before any title.
        #expect(throws: MacError.menuInvalid) {
            _ = try Menu(bytes: [0, 3, 0, 0, 0, 0, 0, 0, 0, 0, 0, 1])
        }
        // Nothing at all.
        #expect(throws: MacError.menuInvalid) {
            _ = try Menu(bytes: [])
        }
        // An item cut off in the middle of its bytes.
        #expect(throws: MacError.menuInvalid) {
            _ = try Menu(bytes: [0, 3, 0, 0, 0, 0, 0, 0, 0, 0, 0, 1, 4, 72, 101, 121])
        }
        // The last item's bytes cut short.
        #expect(throws: MacError.menuInvalid) {
            _ = try Menu(bytes: [0, 3, 0, 0, 0, 0, 0, 0, 0, 0, 0, 1, 3, 72, 101, 121, 0, 0, 0])
        }
    }
}

@Suite struct MenuItemStateTests {

    @Test func attributeBits() {
        #expect(MenuItemAttributes.disabled.rawValue == 1)
        #expect(MenuItemAttributes.iconDisabled.rawValue == 2)
        #expect(MenuItemAttributes.submenuParentChoosable.rawValue == 4)
        #expect(MenuItemAttributes.dynamic.rawValue == 8)
        #expect(MenuItemAttributes.hidden.rawValue == 32)
        #expect(MenuItemAttributes.separator.rawValue == 64)
        #expect(MenuItemAttributes.sectionHeader.rawValue == 128)
        #expect(MenuItemAttributes.useVirtualKey.rawValue == 1 << 10)
        #expect(MenuItemAttributes.updateSingleItem.rawValue == 1 << 14)
        #expect(MenuProperty.persistent == 1)
    }

    @Test func newItemsHaveNoCarbonState() {
        let item = MenuItem(classic: "Open…/O")
        #expect(item.attributes == [] && item.indent == 0 && item.textEncoding == 0 && item.refCon == 0)
        #expect(item.fontID == 0 && item.keyGlyph == 0 && item.virtualKey == 0)
        #expect(item.isIconEnabled && item.properties.isEmpty)
    }

    @Test func propertiesAreKeptByCreatorAndTag() {
        var item = MenuItem(text: "Save")
        let key = MenuPropertyKey(creator: "SURF", tag: "size")
        item.properties[key] = MenuProperty(data: [1, 2, 3])
        item.properties[MenuPropertyKey(creator: "SURF", tag: "name")] = MenuProperty(data: [9], attributes: MenuProperty.persistent)
        #expect(item.properties[key]?.data == [1, 2, 3])
        #expect(item.properties[MenuPropertyKey(creator: "OTHR", tag: "size")] == nil)
        #expect(item.properties.count == 2)
    }

    @Test func commandOccurrences() {
        let menu = Menu(menuID: 128, title: "File")
        menu.append(MenuItem(text: "New", commandID: "new "))
        menu.append(MenuItem(text: "Open", commandID: "open"))
        menu.append(MenuItem(text: "New Window", commandID: "new "))
        menu.append(MenuItem(text: "Plain"))
        #expect(menu.count(ofCommandID: "new ") == 2)
        #expect(menu.count(ofCommandID: "quit") == 0)
        #expect(menu.count(ofCommandID: FourCharCode(rawValue: 0)) == 0, "no command is no command ID to count")
        #expect(menu.index(ofCommandID: "new ", occurrence: 0) == 0)
        #expect(menu.index(ofCommandID: "new ", occurrence: 1) == 2)
        #expect(menu.index(ofCommandID: "new ", occurrence: 2) == nil)
        #expect(menu.index(ofCommandID: "new ", occurrence: -1) == nil)
    }

    @Test func menusChangeIDFontAndSize() {
        let menu = Menu(menuID: 128, title: "Edit")
        #expect(menu.fontID == 0 && menu.fontSize == 0 && menu.width == nil && menu.height == nil)
        menu.menuID = 129
        menu.fontID = 3
        menu.fontSize = 10
        menu.width = 120
        #expect(menu.menuID == 129 && menu.fontID == 3 && menu.fontSize == 10 && menu.width == 120)
        let bar = MenuBar()
        bar.insert(menu, beforeID: 0)
        #expect(bar.menu(id: 129) === menu && bar.menu(id: 128) == nil, "the menu list finds a menu by its present ID")
    }

    @Test func unicodeText() {
        var item = MenuItem(classic: "Café")
        #expect(item.unicodeText == nil && item.displayText == "Café")
        item.setText("日本語 Café")
        #expect(item.unicodeText == "日本語 Café" && item.displayText == "日本語 Café")
        #expect(item.text == " Café", "the MacRoman text keeps what MacRoman has")
        item.setText("Résumé")
        #expect(item.text == "Résumé")

        let menu = Menu(menuID: 1, title: "Edit")
        #expect(menu.unicodeTitle == nil && menu.displayTitle == "Edit")
        menu.setTitle("编辑")
        #expect(menu.unicodeTitle == "编辑" && menu.displayTitle == "编辑" && menu.title.bytes.isEmpty)
        menu.title = "Edit"
        #expect(menu.unicodeTitle == nil && menu.displayTitle == "Edit", "a MacRoman title replaces the Unicode one")
    }
}
