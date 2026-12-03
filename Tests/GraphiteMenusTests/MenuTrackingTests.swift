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
