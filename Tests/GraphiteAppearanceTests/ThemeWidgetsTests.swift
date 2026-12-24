import Testing
import GraphiteCore
import Graphite2D
import GraphiteAppearance

@Suite struct ThemeWidgetsTests {

    private let document = ThemeWindow(type: .document, content: Rect(top: 60, left: 40, bottom: 200, right: 260),
                                       attributes: [.closeBox, .collapseBox], titleWidth: 50)

    @Test func widgetsDrawOnlyInTheirRegions() throws {
        for widget in [ThemeTitleBarWidget.closeBox, .collapseBox, .dirtyCloseBox] {
            let fills = try ThemeDrawing.titleBarWidget(widget, of: document, state: .active)
            let area = try document.region(widget == .collapseBox ? .collapseBox : .closeBox)
            #expect(!fills.isEmpty)
            for fill in fills { #expect(fill.region.subtracting(area).isEmpty) }
        }
        #expect(ThemeTitleBarWidget(rawValue: 3) == nil)
    }

    @Test func noGrowBoxFillsTheGrowBoxSquare() {
        let origin = Point(v: 100, h: 100)
        let fills = ThemeDrawing.noGrowBox(origin: origin, direction: 0, isSmall: false)
        #expect(fills.count == 1)
        #expect(fills.first?.region == Region(rect: ThemeGrowBox.bounds(origin: origin, direction: 0, isSmall: false)))
    }

    @Test func menuBackgroundIsWhite() throws {
        let bounds = Rect(top: 40, left: 50, bottom: 100, right: 200)
        let fills = try ThemeDrawing.menuBackground(bounds: bounds, type: 0)
        #expect(fills.map(\.color) == [.white])
        #expect(fills.first?.region == (try ThemeMenu.backgroundRegion(bounds: bounds, type: 0)))
    }

    @Test func backgroundBrushes() {
        #expect(ThemeBackgroundKind.tabPane.brush(isActive: true) == 1)
        #expect(ThemeBackgroundKind.tabPane.brush(isActive: false) == 2)
        #expect(ThemeBackgroundKind.placard.brush(isActive: true) == 29)
        #expect(ThemeBackgroundKind.windowHeader.brush(isActive: false) == 30)
        #expect(ThemeBackgroundKind.secondaryGroupBox.brush(isActive: false) == 36)
        #expect(ThemeBackgroundKind(rawValue: 0) == nil)
    }
}
