import Testing
import Foundation
import GraphiteCore
import GraphiteMenus

/// MenuSelect's answers and MenuChoice against what Mac OS 9.2.2 gave for the
/// same presses and releases (ReferenceTests/Retro68, TrackingCapture.c).
@Suite struct MenuTrackingTests {

    private static let capture: [String] = {
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
            .deletingLastPathComponent().deletingLastPathComponent()
        let data = try! Data(contentsOf: root.appendingPathComponent("ReferenceTests/Retro68/Tracking-macos-9.2.2-ppc.txt"))
        return String(decoding: data, as: UTF8.self).split(separator: "\r").map(String.init)
    }()

    private func numbers(_ text: String) -> [Int16] {
        text.split { !$0.isNumber }.map { Int16($0)! }
    }

    /// The probe's two menus, where Mac OS put their titles and the menus.
    private func menus() -> (bar: MenuBar, file: Menu, edit: Menu) {
        let file = Menu(menuID: 129, title: "File")
        file.append(classic: "New/N;Open…;(-;(Close;Quit/Q")
        let edit = Menu(menuID: 130, title: "Edit")
        edit.append(classic: "Cut;Copy")
        let bar = MenuBar()
        bar.insert(file, beforeID: 0)
        bar.insert(edit, beforeID: 0)
        return (bar, file, edit)
    }

    private func layout(_ id: Int16) -> (left: Int16, width: Int16, height: Int16) {
        let n = numbers(Self.capture.first { $0.hasPrefix("menu \(id) ") }!)
        return (n[1], n[2], n[3])
    }

    private func tracker(_ bar: MenuBar) -> MenuTracker {
        let right = numbers(Self.capture.first { $0.hasPrefix("screen ") }!).last!
        let titles: [Int16: Rect] = [
            129: Rect(top: 0, left: layout(129).left, bottom: 20, right: layout(130).left),
            130: Rect(top: 0, left: layout(130).left, bottom: 20, right: right),
        ]
        return MenuTracker(menuBar: bar, titles: titles) { menu in
            let layout = layout(menu.menuID)
            return Rect(top: 20, left: layout.left, bottom: 20 + menu.definition.menuHeight(of: menu.items),
                        right: layout.left + layout.width)
        }
    }

    /// A menu with two submenus, one of which has the other's ID in it too.
    private func hierarchy() -> (tracker: MenuTracker, view: Menu, sizes: Menu, more: Menu) {
        let view = Menu(menuID: 131, title: "View"), sizes = Menu(menuID: 9, title: "Sizes"), more = Menu(menuID: 10, title: "More")
        view.append(classic: "Plain;Sizes;Other")
        view[1].submenuID = 9
        sizes.append(classic: "Small;More;Large")
        sizes[1].submenuID = 10
        more.append(classic: "Huge;Again")
        more[1].submenuID = 9
        let bar = MenuBar()
        bar.insert(view, beforeID: 0)
        bar.insert(sizes, beforeID: -1)
        bar.insert(more, beforeID: -1)
        let screen = Rect(top: 0, left: 0, bottom: 480, right: 640)
        let tracker = MenuTracker(menuBar: bar, titles: [131: Rect(top: 0, left: 0, bottom: 20, right: 100)], submenu: { item, parent in
            bar.submenu(of: parent.menu.items[item]).map { menu in
                let row = parent.menu.definition.itemRect(at: item, in: parent.bounds, items: parent.menu.items)
                return (menu, Rect(top: row.top, left: row.right, bottom: row.top + 48, right: row.right + 100).intersection(screen))
            }
        }, bounds: { _ in Rect(top: 20, left: 0, bottom: 68, right: 100) })
        return (tracker, view, sizes, more)
    }

    // The menu is from (20, 0), the submenu of its second item from (36, 100),
    // and that one's second item's from (52, 200).
    private let plainItem = Point(v: 25, h: 50), sizesItem = Point(v: 45, h: 50), small = Point(v: 40, h: 150)
    private let moreItem = Point(v: 60, h: 150), large = Point(v: 76, h: 150), huge = Point(v: 55, h: 250), again = Point(v: 75, h: 250)

    /// Inside Macintosh: a submenu is displayed once the pointer has rested on
    /// its title, which stays hilited while the user is in the submenu; a
    /// choice from it has the submenu's ID, and hilites the bar's title.
    @Test func aSubmenuOpensWhenThePointerRests() {
        var (tracker, view, sizes, more) = hierarchy()
        #expect(tracker.mouseDown(at: Point(v: 10, h: 50)) == nil)
        tracker.move(to: sizesItem)
        #expect(tracker.openMenus.count == 1 && tracker.hilitedItem == 1)
        tracker.rest(at: plainItem)
        #expect(tracker.openMenus.count == 1 && tracker.hilitedItem == 0)
        tracker.rest(at: sizesItem)
        #expect(tracker.openMenus.count == 2 && tracker.openMenus[1].menu === sizes && tracker.openMenu === view)
        tracker.move(to: small)
        #expect(tracker.hilitedItem == 1 && tracker.openMenus[1].hilitedItem == 0)
        #expect(tracker.menuChoice == MenuSelection(menuID: 9, itemIndex: 1))
        tracker.rest(at: moreItem)
        #expect(tracker.openMenus.count == 3 && tracker.openMenus[2].menu === more)
        // An open menu isn't opened again from its own submenu.
        tracker.rest(at: again)
        #expect(tracker.openMenus.count == 3 && tracker.openMenus.map(\.hilitedItem) == [1, 1, 1])
        // Off them all they stay open; on another item the submenus close.
        tracker.move(to: Point(v: 300, h: 300))
        #expect(tracker.openMenus.map(\.hilitedItem) == [1, 1, nil])
        tracker.move(to: large)
        #expect(tracker.openMenus.map(\.hilitedItem) == [1, 2])
        tracker.move(to: sizesItem)
        #expect(tracker.openMenus.map(\.hilitedItem) == [1, nil])
        tracker.move(to: small)
        #expect(tracker.mouseUp(at: small) == MenuSelection(menuID: 9, itemIndex: 1))
        #expect(tracker.openMenus.isEmpty && tracker.menuBar.hilitedMenuID == 131)
    }

    @Test func aSubmenusTitleIsChosenOnlyIfItSaysSo() {
        var (tracker, view, _, _) = hierarchy()
        _ = tracker.mouseDown(at: Point(v: 10, h: 50))
        #expect(tracker.mouseUp(at: sizesItem) == MenuSelection.none)
        view[1].attributes.insert(.submenuParentChoosable)
        _ = tracker.mouseDown(at: Point(v: 10, h: 50))
        #expect(tracker.mouseUp(at: sizesItem) == MenuSelection(menuID: 131, itemIndex: 2))
    }

    /// A submenu the host attached opens like one that an ID names.
    @Test func anAttachedSubmenuOpens() {
        let view = Menu(menuID: 131, title: "View"), sizes = Menu(menuID: 9, title: "Sizes")
        view.append(classic: "Plain;Sizes")
        sizes.append(classic: "Small")
        let bounds = Rect(top: 20, left: 0, bottom: 52, right: 100), beside = Rect(top: 36, left: 100, bottom: 52, right: 200)
        var tracker = MenuTracker(menuBar: MenuBar(), poppingUp: view, bounds: bounds, submenu: { item, _ in item == 1 ? (sizes, beside) : nil })
        tracker.rest(at: sizesItem)
        #expect(tracker.openMenus.count == 1)
        view[1].hasAttachedSubmenu = true
        tracker.rest(at: sizesItem)
        #expect(tracker.openMenus.count == 2 && !view[1].isChoosable)
        #expect(tracker.mouseUp(at: small) == MenuSelection(menuID: 9, itemIndex: 1))
    }

    /// With the menu left open by a click, a click on a submenu's title opens
    /// it and leaves the menus open.
    @Test func aClickOpensASubmenu() {
        var (tracker, _, _, _) = hierarchy()
        let title = Point(v: 10, h: 50)
        #expect(tracker.mouseDown(at: title) == nil && tracker.mouseUp(at: title) == nil)
        #expect(tracker.mouseDown(at: sizesItem) == nil && tracker.openMenus.count == 2)
        #expect(tracker.mouseUp(at: sizesItem) == nil && tracker.openMenus.count == 2)
        #expect(tracker.mouseDown(at: small) == nil)
        #expect(tracker.mouseUp(at: small) == MenuSelection(menuID: 9, itemIndex: 1))
        #expect(tracker.mouseDown(at: title) == nil && tracker.mouseUp(at: title) == nil)
        #expect(tracker.mouseDown(at: sizesItem) == nil && tracker.mouseUp(at: sizesItem) == nil)
        #expect(tracker.mouseDown(at: Point(v: 300, h: 300)) == MenuSelection.none)
    }

    @Test func menusAreAsTallAsMacOSMadeThem() {
        let (_, file, edit) = menus()
        #expect(file.definition.menuHeight(of: file.items) == layout(129).height)
        #expect(edit.definition.menuHeight(of: edit.items) == layout(130).height)
    }

    @Test func choosesAsTheCaptureDid() {
        let lines = Self.capture
        // Steps 8 to 11 are drags from a title.
        let starts = lines.indices.filter { lines[$0].hasPrefix("# step ") }.dropFirst(7).prefix(4)
        for start in starts {
            let (bar, _, _) = menus()
            var tracking = tracker(bar)
            let press = numbers(lines[start]), answer = numbers(lines[start + 2]), choice = numbers(lines[start + 3])
            #expect(tracking.mouseDown(at: Point(v: press[1], h: press[2])) == nil)
            let release = Point(v: answer[2], h: answer[3])
            tracking.move(to: release)
            let selection = tracking.mouseUp(at: release)
            #expect(selection == MenuSelection(menuID: answer[0], itemIndex: answer[1]), "\(lines[start + 2])")
            #expect(tracking.menuChoice == MenuSelection(menuID: choice[0], itemIndex: choice[1]), "\(lines[start + 3])")
            #expect(bar.hilitedMenuID == answer[4], "\(lines[start + 2])")
            #expect(tracking.openMenu == nil)
        }
        #expect(starts.count == 4)
    }

    /// Step 12: a click on a title leaves the menu open until the next click.
    @Test func aClickLeavesTheMenuOpen() {
        let (bar, file, _) = menus()
        var tracking = tracker(bar)
        let title = Point(v: 9, h: 24)
        #expect(tracking.mouseDown(at: title) == nil)
        #expect(tracking.mouseUp(at: title) == nil)
        #expect(tracking.openMenu === file && bar.hilitedMenuID == 129)
        #expect(tracking.mouseDown(at: Point(v: 229, h: 334)) == MenuSelection.none)
        #expect(tracking.openMenu == nil && bar.hilitedMenuID == 0)
        #expect(tracking.menuChoice == MenuSelection(menuID: 129, itemIndex: 0))
    }

    @Test func movingAlongTheBarChangesMenus() {
        let (bar, _, edit) = menus()
        var tracking = tracker(bar)
        #expect(tracking.mouseDown(at: Point(v: 9, h: 24)) == nil)
        tracking.move(to: Point(v: 9, h: 61))
        #expect(tracking.openMenu === edit && bar.hilitedMenuID == 130)
        #expect(tracking.mouseUp(at: Point(v: 28, h: 60)) == MenuSelection(menuID: 130, itemIndex: 1))
    }
}
