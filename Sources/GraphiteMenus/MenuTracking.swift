// MenuSelect's tracking: which menu is open, which item the pointer is on,
// and what the release chooses. The classic call looped while the button was
// down; here the host has the loop, and gives the tracker the mouse. The host
// also lays out the bar and the menus, so it says where they are. Compared
// with Mac OS 9.2.2 in ReferenceTests/Retro68 (TrackingCapture.c).
// Submenus aren't tracked.

import GraphiteCore

public struct MenuTracker {

    public let menuBar: MenuBar

    /// Where each menu's title is in the bar, by menu ID.
    private let titles: [Int16: Rect]

    /// Where a menu is when it is open.
    private let bounds: (Menu) -> Rect

    /// The menu that is open.
    public private(set) var openMenu: Menu?

    /// The item the pointer is on and a release would choose, from 0.
    public private(set) var hilitedItem: Int?

    /// MenuChoice: the last open menu, and the number from 1 of the item the
    /// pointer was last on, enabled or not; 0 off every item.
    public private(set) var menuChoice = MenuSelection.none

    /// Whether the pointer has left the title since the menu opened: until
    /// then a release leaves the menu open.
    private var hasLeftTitle = false

    public init(menuBar: MenuBar, titles: [Int16: Rect], bounds: @escaping (Menu) -> Rect) {
        self.menuBar = menuBar
        self.titles = titles
        self.bounds = bounds
    }

    /// PopUpMenuSelect's tracking: a menu open away from the bar, which
    /// has no title to hold it open, so the first release ends it.
    public init(menuBar: MenuBar, poppingUp menu: Menu, bounds: Rect) {
        self.menuBar = menuBar
        self.titles = [:]
        self.bounds = { _ in bounds }
        self.openMenu = menu
        self.hasLeftTitle = true
    }

    /// The button went down, to open a menu or, with one left open, to choose
    /// from it. Returns the answer if that ends the tracking.
    public mutating func mouseDown(at point: Point) -> MenuSelection? {
        move(to: point)
        // A press away from an open menu and the titles closes it.
        if openMenu != nil, title(at: point) == nil, !isInOpenMenu(point) {
            return end(MenuSelection.none)
        }
        return nil
    }

    /// The pointer moved.
    public mutating func move(to point: Point) {
        if let menu = title(at: point), menu !== openMenu {
            openMenu = menu
            hasLeftTitle = false
            menuBar.hilite(menuID: menu.menuID)
        }
        hilitedItem = nil
        guard let menu = openMenu else { return }
        if title(at: point) !== menu { hasLeftTitle = true }
        let index = menu.definition.hitTest(point, in: bounds(menu), items: menu.items)
        menuChoice = MenuSelection(menuID: menu.menuID, itemIndex: index.map { Int16($0 + 1) } ?? 0)
        if let index, menu.isEnabled, menu.items[index].isEnabled, !menu.items[index].isSeparator {
            hilitedItem = index
        }
    }

    /// The button was released. Returns MenuSelect's answer, or nil when the
    /// menu stays open: the release of a click on its title.
    public mutating func mouseUp(at point: Point) -> MenuSelection? {
        move(to: point)
        if let menu = openMenu, !hasLeftTitle, title(at: point) === menu { return nil }
        if let menu = openMenu, let item = hilitedItem {
            return end(MenuSelection(menuID: menu.menuID, itemIndex: Int16(item + 1)))
        }
        return end(MenuSelection.none)
    }

    /// The menu closes. A choice leaves its title hilited, for HiliteMenu(0)
    /// to undo.
    private mutating func end(_ selection: MenuSelection) -> MenuSelection {
        if selection.isNone { menuBar.hilite(menuID: 0) }
        openMenu = nil
        hilitedItem = nil
        return selection
    }

    private func title(at point: Point) -> Menu? {
        titles.first { $0.value.contains(point) }.flatMap { menuBar.menu(id: $0.key) }
    }

    private func isInOpenMenu(_ point: Point) -> Bool {
        openMenu.map { bounds($0).contains(point) } ?? false
    }
}
