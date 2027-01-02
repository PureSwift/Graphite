// MenuSelect's tracking: which menu is open, which item the pointer is on,
// and what the release chooses. The classic call looped while the button was
// down; here the host has the loop, and gives the tracker the mouse. The host
// also lays out the bar and the menus, so it says where they are. Compared
// with Mac OS 9.2.2 in ReferenceTests/Retro68 (TrackingCapture.c).
// Submenus open beside the item they belong to once the pointer has rested on
// it, as Inside Macintosh describes; those weren't compared.

import GraphiteCore

public struct MenuTracker {

    /// A menu that is open.
    public struct OpenMenu {
        public let menu: Menu
        public let bounds: Rect

        /// The item hilited, from 0: the one the pointer is on, or the title
        /// of the submenu that is open.
        public fileprivate(set) var hilitedItem: Int?
    }

    public let menuBar: MenuBar

    /// Where each menu's title is in the bar, by menu ID.
    private let titles: [Int16: Rect]

    /// Where a menu is when it is open.
    private let bounds: (Menu) -> Rect

    /// The submenu an item of an open menu has and where it opens; nil for
    /// none.
    private let submenu: (_ item: Int, _ parent: OpenMenu) -> (menu: Menu, bounds: Rect)?

    /// The menus that are open: the one from the bar, or popped up, and then
    /// the submenus, each of an item of the one before it.
    public private(set) var openMenus: [OpenMenu] = []

    /// The menu that is open, whose submenus may be open too.
    public var openMenu: Menu? { openMenus.first?.menu }

    /// That menu's hilited item, from 0.
    public var hilitedItem: Int? { openMenus.first?.hilitedItem }

    /// MenuChoice: the last open menu, and the number from 1 of the item the
    /// pointer was last on, enabled or not; 0 off every item.
    public private(set) var menuChoice = MenuSelection.none

    /// Whether the pointer has left the title since the menu opened: until
    /// then a release leaves the menu open.
    private var hasLeftTitle = false

    /// Whether the button went down on a submenu's title, whose release then
    /// leaves the menus open.
    private var pressedSubmenuTitle = false

    /// Tracks the bar's menus. Without `submenu` no submenus open.
    public init(menuBar: MenuBar, titles: [Int16: Rect],
                submenu: @escaping (_ item: Int, _ parent: OpenMenu) -> (menu: Menu, bounds: Rect)? = { _, _ in nil },
                bounds: @escaping (Menu) -> Rect) {
        self.menuBar = menuBar
        self.titles = titles
        self.bounds = bounds
        self.submenu = submenu
    }

    /// PopUpMenuSelect's tracking: a menu open away from the bar, which
    /// has no title to hold it open, so the first release ends it.
    public init(menuBar: MenuBar, poppingUp menu: Menu, bounds: Rect,
                submenu: @escaping (_ item: Int, _ parent: OpenMenu) -> (menu: Menu, bounds: Rect)? = { _, _ in nil }) {
        self.menuBar = menuBar
        self.titles = [:]
        self.bounds = { _ in bounds }
        self.submenu = submenu
        openMenus = [OpenMenu(menu: menu, bounds: bounds)]
        hasLeftTitle = true
    }

    /// The button went down, to open a menu or, with one left open, to choose
    /// from it. Returns the answer if that ends the tracking.
    public mutating func mouseDown(at point: Point) -> MenuSelection? {
        move(to: point)
        // A press away from the open menus and the titles closes them.
        if !openMenus.isEmpty, title(at: point) == nil, level(at: point) == nil {
            return end(MenuSelection.none)
        }
        // A press on a submenu's title opens it with no wait.
        rest(at: point)
        pressedSubmenuTitle = submenuTitle(at: point) != nil
        return nil
    }

    /// The pointer moved.
    public mutating func move(to point: Point) {
        if let menu = title(at: point), menu !== openMenu {
            openMenus = [OpenMenu(menu: menu, bounds: bounds(menu))]
            hasLeftTitle = false
            menuBar.hilite(menuID: menu.menuID)
        }
        guard let root = openMenu else { return }
        if title(at: point) !== root { hasLeftTitle = true }
        guard let level = level(at: point) else {
            // Off the menus: the submenus stay open, with their titles hilited.
            openMenus[openMenus.count - 1].hilitedItem = nil
            menuChoice = MenuSelection(menuID: openMenus[openMenus.count - 1].menu.menuID, itemIndex: 0)
            return
        }
        let open = openMenus[level], menu = open.menu
        let index = menu.definition.hitTest(point, in: open.bounds, items: menu.items)
        menuChoice = MenuSelection(menuID: menu.menuID, itemIndex: index.map { Int16($0 + 1) } ?? 0)
        if level + 1 < openMenus.count {
            if let index, index == open.hilitedItem {
                // On the title of a submenu: what was open from it closes.
                openMenus.removeLast(openMenus.count - level - 2)
                openMenus[level + 1].hilitedItem = nil
                return
            }
            openMenus.removeLast(openMenus.count - level - 1)
        }
        if let index, menu.isEnabled, menu.items[index].isEnabled, !menu.items[index].isSeparator {
            openMenus[level].hilitedItem = index
        } else {
            openMenus[level].hilitedItem = nil
        }
    }

    /// The pointer has rested at a point for as long as the host waits: the
    /// submenu of the item there opens.
    public mutating func rest(at point: Point) {
        move(to: point)
        guard let item = submenuTitle(at: point), level(at: point) == openMenus.count - 1,
              let opened = submenu(item, openMenus[openMenus.count - 1]), !opened.menu.items.isEmpty,
              !openMenus.contains(where: { $0.menu === opened.menu }) else { return }
        openMenus.append(OpenMenu(menu: opened.menu, bounds: opened.bounds))
    }

    /// The button was released. Returns MenuSelect's answer, or nil when the
    /// menu stays open: the release of a click on its title, or on the title
    /// of a submenu.
    public mutating func mouseUp(at point: Point) -> MenuSelection? {
        move(to: point)
        if let menu = openMenu, !hasLeftTitle, title(at: point) === menu { return nil }
        let isClick = pressedSubmenuTitle
        pressedSubmenuTitle = false
        if let level = level(at: point), let item = openMenus[level].hilitedItem {
            let menu = openMenus[level].menu
            if menu.items[item].isChoosable { return end(MenuSelection(menuID: menu.menuID, itemIndex: Int16(item + 1))) }
            if isClick { return nil }
        }
        return end(MenuSelection.none)
    }

    /// The menus close. A choice leaves the title hilited, for HiliteMenu(0)
    /// to undo.
    private mutating func end(_ selection: MenuSelection) -> MenuSelection {
        if selection.isNone { menuBar.hilite(menuID: 0) }
        openMenus = []
        return selection
    }

    private func title(at point: Point) -> Menu? {
        titles.first { $0.value.contains(point) }.flatMap { menuBar.menu(id: $0.key) }
    }

    /// Which open menu a point is in, the front one of those that overlap.
    private func level(at point: Point) -> Int? {
        openMenus.lastIndex { $0.bounds.contains(point) }
    }

    /// The hilited item a point is on, if it is the title of a submenu.
    private func submenuTitle(at point: Point) -> Int? {
        guard let level = level(at: point), let item = openMenus[level].hilitedItem,
              openMenus[level].menu.items[item].hasSubmenu else { return nil }
        return item
    }
}
