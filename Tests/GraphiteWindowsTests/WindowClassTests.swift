import Testing
import GraphiteCore
import Graphite2D
import GraphiteWindows

@Suite struct WindowClassTests {

    @Test func documentsHaveEveryWidget() {
        let available = WindowClass.document.availableAttributes
        #expect(available.isSuperset(of: [.closeBox, .fullZoom, .collapseBox, .resizable, .toolbarButton,
                                          .textured, .inWindowMenu, .noTitleBar]))
        #expect(!available.contains(.sideTitlebar))
    }

    @Test func palettesAndModals() {
        #expect(WindowClass.utility.availableAttributes.isSuperset(of: [.closeBox, .collapseBox, .sideTitlebar]))
        #expect(!WindowClass.utility.availableAttributes.contains(.textured))
        #expect(WindowClass.floating.availableAttributes.contains(.textured))
        let movable = WindowClass.movableModal.availableAttributes
        #expect(movable.isSuperset(of: [.closeBox, .fullZoom, .resizable]))
        #expect(!movable.contains(.collapseBox))
        #expect(WindowClass.sheet.availableAttributes.contains(.resizable))
        #expect(!WindowClass.sheet.availableAttributes.contains(.closeBox))
    }

    @Test func behaviorsBelongToEveryClass() {
        for windowClass in [WindowClass.alert, .plain, .overlay, .help, .drawer, .simple] {
            let available = windowClass.availableAttributes
            #expect(available.isSuperset(of: [.noUpdates, .noActivates, .noShadow, .ignoreClicks, .noConstrain]))
            #expect(available.isDisjoint(with: [.closeBox, .resizable, .collapseBox]))
        }
    }

    @Test func changingTheClassReordersTheWindow() throws {
        let manager = WindowManager(quickDraw: QuickDraw(screens: [GraphicsDevice.screen(width: 640, height: 480)]))
        let palette = try manager.newWindow(windowClass: .floating, bounds: Rect(top: 50, left: 50, bottom: 100, right: 150))
        let document = try manager.newWindow(windowClass: .document, bounds: Rect(top: 60, left: 60, bottom: 200, right: 300))
        palette.show()
        document.show()
        #expect(manager.windows.first === palette)
        #expect(manager.activeWindow === document)
        let frame = document.structureBounds
        document.changeClass(to: .utility)
        #expect(document.windowClass == .utility)
        #expect(document.structureBounds == frame)
        #expect(manager.windows.first === document)
        #expect(manager.activeWindow == nil)
        document.changeClass(to: .document)
        #expect(manager.windows.first === palette)
        #expect(manager.activeWindow === document)
    }
}
