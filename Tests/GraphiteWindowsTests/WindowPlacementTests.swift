import Testing
import GraphiteCore
import Graphite2D
import GraphiteWindows

/// Keeping windows on a screen, and placing sheets and drawers, from the
/// options ConstrainWindowToScreen and OpenDrawer document.
@Suite struct WindowPlacementTests {

    private let screen = Rect(top: 22, left: 0, bottom: 480, right: 640)

    @Test func aRectangleOnTheScreenStays() {
        let rect = Rect(top: 50, left: 50, bottom: 150, right: 250)
        #expect(WindowConstraint.fit(rect, within: screen) == rect)
    }

    @Test func aRectangleOffTheScreenMovesOn() {
        let rect = Rect(top: 400, left: 600, bottom: 500, right: 700)
        #expect(WindowConstraint.fit(rect, within: screen) == Rect(top: 380, left: 540, bottom: 480, right: 640))
        let above = Rect(top: 0, left: -20, bottom: 100, right: 80)
        #expect(WindowConstraint.fit(above, within: screen) == Rect(top: 22, left: 0, bottom: 122, right: 100))
    }

    @Test func partialOverlapIsEnoughWhenAllowed() {
        let rect = Rect(top: 400, left: 600, bottom: 500, right: 700)
        #expect(WindowConstraint.fit(rect, within: screen, options: [.moveRegardlessOfFit, .allowPartial]) == rect)
    }

    @Test func tooBigMovesToTheTopLeftOrShrinks() {
        let rect = Rect(top: 100, left: 100, bottom: 700, right: 900)
        #expect(WindowConstraint.fit(rect, within: screen, options: []) == rect)
        #expect(WindowConstraint.fit(rect, within: screen) == Rect(top: 22, left: 0, bottom: 622, right: 800))
        #expect(WindowConstraint.fit(rect, within: screen, options: .mayResize) == screen)
    }

    @Test func movingTheMinimum() {
        let rect = Rect(top: 50, left: 700, bottom: 150, right: 900)
        #expect(WindowConstraint.fit(rect, within: screen, options: .moveMinimum, minimumVisible: Point(v: 10, h: 20))
            == Rect(top: 50, left: 620, bottom: 150, right: 820))
    }

    private func window(_ manager: WindowManager, _ bounds: Rect, _ windowClass: WindowClass = .document) throws -> Window {
        try manager.newWindow(windowClass: windowClass, attributes: .standardDocument, bounds: bounds)
    }

    @Test func constrainingAWindowMovesItsStructure() throws {
        let manager = WindowManager(quickDraw: QuickDraw(screens: []))
        let window = try window(manager, Rect(top: 400, left: 600, bottom: 500, right: 700))
        let before = window.structureBounds
        let only = window.constrain(.structure, within: screen, options: [.moveRegardlessOfFit, .calculateOnly])
        #expect(window.structureBounds == before)
        let after = window.constrain(.structure, within: screen)
        #expect(after == only && window.structureBounds == after)
        #expect(after.right == screen.right && after.bottom == screen.bottom)
        #expect(after.width == before.width && after.height == before.height)
    }

    @Test func aSheetHangsFromItsParent() throws {
        let manager = WindowManager(quickDraw: QuickDraw(screens: []))
        let parent = try window(manager, Rect(top: 100, left: 100, bottom: 300, right: 500))
        let sheet = try manager.newWindow(windowClass: .sheet, bounds: Rect(top: 0, left: 0, bottom: 80, right: 200))
        let bounds = sheet.sheetBounds(over: parent)
        #expect(bounds.top == parent.contentBounds.top)
        #expect(Int(bounds.left) + Int(bounds.right) == Int(parent.contentBounds.left) + Int(parent.contentBounds.right))
        #expect(bounds.width == sheet.structureBounds.width && bounds.height == sheet.structureBounds.height)
    }

    @Test func aDrawerOpensBesideItsParent() throws {
        let manager = WindowManager(quickDraw: QuickDraw(screens: []))
        let parent = try window(manager, Rect(top: 100, left: 300, bottom: 300, right: 500))
        let drawer = try manager.newWindow(windowClass: .drawer, bounds: Rect(top: 0, left: 0, bottom: 50, right: 120))
        let depth = drawer.structureBounds.width
        let left = try #require(drawer.drawerBounds(beside: parent, leading: 10, trailing: 5, screen: screen))
        #expect(left.edge == .left && left.structure.right == parent.structureBounds.left)
        #expect(left.structure.width == depth)
        #expect(left.structure.top == parent.contentBounds.top + 10 && left.structure.bottom == parent.contentBounds.bottom - 5)
        let bottom = try #require(drawer.drawerBounds(beside: parent, edge: .bottom, screen: screen))
        #expect(bottom.edge == .bottom && bottom.structure.top == parent.structureBounds.bottom)
        #expect(drawer.drawerBounds(beside: parent, edge: .left, leading: 200, trailing: 200, screen: screen) == nil)
        // No room on the left of the screen: the right.
        let edgeParent = try window(manager, Rect(top: 100, left: 20, bottom: 300, right: 200))
        #expect(drawer.drawerBounds(beside: edgeParent, screen: screen)?.edge == .right)
    }

    @Test func theIdealStandardStateFitsTheScreen() throws {
        let manager = WindowManager(quickDraw: QuickDraw(screens: [.screen(width: 640, height: 480)]))
        let window = try window(manager, Rect(top: 300, left: 400, bottom: 350, right: 450))
        let small = window.idealStandardState(contentSize: Point(v: 100, h: 120))
        #expect(small.width == 120 && small.height == 100)
        let huge = window.idealStandardState(contentSize: Point(v: 2000, h: 2000))
        #expect(huge.width < 640 && huge.height < 480 - manager.menuBarHeight)
        #expect(huge.left >= 0 && huge.top >= manager.menuBarHeight)
        #expect(manager.mainDesktopBounds == Rect(top: manager.menuBarHeight, left: 0, bottom: 480, right: 640))
        #expect(manager.desktopBounds(of: window) == manager.mainDesktopBounds)
    }
}
