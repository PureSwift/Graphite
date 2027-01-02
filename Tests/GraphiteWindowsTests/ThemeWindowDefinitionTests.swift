import GraphiteCore
import Graphite2D
import GraphiteWindows
import Testing

@Suite struct ThemeWindowDefinitionTests {

    private let theme = ThemeWindowDefinition()
    private let content = Rect(top: 100, left: 100, bottom: 400, right: 500)
    private let document = WindowKind(windowClass: .document, attributes: .standardDocument)

    private func manager() -> WindowManager {
        WindowManager(quickDraw: QuickDraw(screens: [GraphicsDevice.screen(width: 800, height: 600)]))
    }

    /// What a pixel of a picture is, without its alpha.
    private func color(_ picture: PixelBuffer, _ v: Int16, _ h: Int16) -> UInt32? {
        picture.value(at: Point(v: v, h: h)).map { $0 & 0xFFFFFF }
    }

    /// Mac OS X 10.5.8's content view was at 0, 22 in the window's view, as
    /// wide as the window asked for (HIViewControls-macos-10.5.8-ppc.txt,
    /// "in root id wind 1").
    @Test func aDocumentsContentIsWhereTheRecordingHasIt() {
        let structure = theme.structureBounds(around: content, of: document)
        #expect(structure == Rect(top: 78, left: 100, bottom: 400, right: 500))
        #expect(theme.contentBounds(within: structure, of: document, isCollapsed: false) == content)
        #expect(theme.contentBounds(within: structure, of: document, isCollapsed: true) == .zero)
    }

    /// The same recording's grow box is at 385, 307 in the window, 15 by 15.
    @Test func theGrowBoxIsWhereTheRecordingHasIt() {
        let structure = Rect(top: 0, left: 0, bottom: 322, right: 400)
        #expect(theme.region(.grow, of: structure, kind: document, isCollapsed: false).bounds
                == Rect(top: 307, left: 385, bottom: 322, right: 400))
    }

    @Test(arguments: [WindowClass.alert, .movableAlert, .modal, .movableModal, .floating, .document, .utility, .help, .sheet,
                      .toolbar, .plain, .overlay, .sheetAlert, .alternatePlain, .simple, .drawer])
    func theContentComesBackFromItsStructure(_ windowClass: WindowClass) {
        for attributes in [WindowAttributes(), .closeBox, .noTitleBar, .sideTitlebar] {
            let kind = WindowKind(windowClass: windowClass, attributes: attributes)
            let structure = theme.structureBounds(around: content, of: kind)
            #expect(theme.contentBounds(within: structure, of: kind, isCollapsed: false) == content)
            #expect(theme.region(.structure, of: structure, kind: kind, isCollapsed: false).bounds == structure)
        }
    }

    @Test func aWindowWithoutItsTitleBarHasNoFrame() {
        let kind = WindowKind(windowClass: .document, attributes: [.noTitleBar, .closeBox])
        #expect(theme.structureBounds(around: content, of: kind) == content)
        #expect(theme.region(.titleBar, of: content, kind: kind, isCollapsed: false).isEmpty)
    }

    @Test func thePartsAnswerWhereTheyAre() {
        let structure = theme.structureBounds(around: content, of: document)
        func part(_ code: WindowRegion, collapsed: Bool = false, standard: Bool = false) -> WindowDefPart {
            let box = theme.region(code, of: structure, kind: document, isCollapsed: false).bounds
            let middle = Point(v: (box.top + box.bottom) / 2, h: (box.left + box.right) / 2)
            let bounds = collapsed ? Rect(top: 78, left: 100, bottom: 100, right: 500) : structure
            return theme.hitTest(middle, in: bounds, kind: document, isCollapsed: collapsed, isInStandardState: standard)
        }
        #expect(part(.closeBox) == .goAway)
        #expect(part(.zoomBox) == .zoomIn)
        #expect(part(.zoomBox, standard: true) == .zoomOut)
        #expect(part(.collapseBox) == .collapseBox)
        #expect(part(.titleText) == .drag)
        #expect(part(.grow) == .grow)
        #expect(part(.content) == .content)
        #expect(part(.closeBox, collapsed: true) == .goAway)
        #expect(part(.grow, collapsed: true) == .noHit)
        #expect(theme.hitTest(Point(v: 10, h: 10), in: structure, kind: document, isCollapsed: false, isInStandardState: false) == .noHit)
        // The title bar's corners are round.
        #expect(theme.hitTest(Point(v: 78, h: 100), in: structure, kind: document, isCollapsed: false, isInStandardState: false) == .noHit)
    }

    @Test func aButtonThatIsNotThereHasNoRegion() {
        let kind = WindowKind(windowClass: .document)
        let structure = theme.structureBounds(around: content, of: kind)
        for code in [WindowRegion.closeBox, .zoomBox, .collapseBox, .grow, .toolbarButton] {
            #expect(theme.region(code, of: structure, kind: kind, isCollapsed: false).isEmpty)
        }
    }

    @Test(arguments: [false, true]) func aPictureHasTheFrameAndTheContent(isStandard: Bool) throws {
        let manager = manager()
        let definition: any WindowDefinition = isStandard ? StandardWindowDefinition() : theme
        let window = try manager.newWindow(attributes: .standardDocument, bounds: content, definition: definition)
        let red = RGBColor(red: 0xFFFF, green: 0, blue: 0)
        window.port.visibleRegion = Region(rect: window.pixels.bounds)
        window.port.paint(window.pixels.bounds, color: red)
        let picture = window.picture(isActive: true)
        #expect(picture.bounds == window.structureBounds)
        #expect(color(picture, 100, 100) == 0xFF0000)
        #expect(color(picture, 250, 300) == 0xFF0000)
        // The title bar is drawn, in neither the content's color nor white.
        let bar = color(picture, window.structureBounds.top + 10, 350)
        #expect(bar != 0xFF0000 && bar != 0xFFFFFF)
        #expect(picture.bytes != window.picture(isActive: false).bytes)
    }

    @Test func aCollapsedWindowsPictureIsItsTitleBar() throws {
        let manager = manager()
        let window = try manager.newWindow(attributes: .standardDocument, bounds: content, definition: theme)
        window.collapse()
        #expect(window.picture(isActive: true).bounds == Rect(top: 78, left: 100, bottom: 100, right: 500))
        window.expand()
        #expect(window.contentBounds == content)
    }

    @Test func aFramelessWindowIsItsContent() throws {
        let manager = manager()
        let window = try manager.newWindow(windowClass: .simple, bounds: content, definition: theme)
        let picture = window.picture(isActive: true)
        #expect(picture.bounds == content)
        #expect(color(picture, 100, 100) == 0xFFFFFF)
    }

    /// A classic document window has the frame captured from Mac OS 9.2.2,
    /// whose sizes it has too; the content stays as it is.
    @Test func aClassicWindowHasThePlatinumFrame() throws {
        let classic = try #require(ClassicWindowDefinition(procID: 8))
        let manager = manager(), kind = classic.kind(goAway: true)
        let window = try manager.newWindow(windowClass: kind.windowClass, attributes: kind.attributes, bounds: content, definition: classic)
        let structure = window.structureBounds
        let expected = PixelBuffer(bounds: structure, format: .argb32)
        expected.fill(structure, with: expected.value(for: .white))
        PlatinumDocumentFrame().draw(structure: structure, in: Port(pixels: expected))
        #expect(window.picture(isActive: true).bytes == expected.bytes)
    }

    @Test(arguments: [Int16(0), 1, 2, 3, 4, 5, 8, 12, 16]) func everyClassicWindowDrawsAFrameAroundItsContent(_ procID: Int16) throws {
        let classic = try #require(ClassicWindowDefinition(procID: procID))
        let manager = manager(), kind = classic.kind(goAway: true)
        let window = try manager.newWindow(windowClass: kind.windowClass, attributes: kind.attributes, bounds: content, definition: classic)
        let picture = window.picture(isActive: true), structure = window.structureBounds
        #expect(color(picture, 250, structure.left) == 0)
        #expect(color(picture, 250, 300) == 0xFFFFFF)
        #expect(color(picture, 100, 100) == 0xFFFFFF)
    }

    /// A program's own definition is told to draw, for its own window.
    @Test func theDefinitionOfTheWindowDraws() throws {
        struct Own: WindowDefinition {
            let base = StandardWindowDefinition()
            func features(of kind: WindowKind) -> WindowFeatures { base.features(of: kind) }
            func contentBounds(within structure: Rect, of kind: WindowKind, isCollapsed: Bool) -> Rect {
                base.contentBounds(within: structure, of: kind, isCollapsed: isCollapsed)
            }
            func structureBounds(around content: Rect, of kind: WindowKind) -> Rect { base.structureBounds(around: content, of: kind) }
            func region(_ code: WindowRegion, of structure: Rect, kind: WindowKind, isCollapsed: Bool) -> Region { Region() }
            func hitTest(_ point: Point, in structure: Rect, kind: WindowKind, isCollapsed: Bool, isInStandardState: Bool) -> WindowDefPart { .noHit }
            func standardBounds(of kind: WindowKind, contentSize: Point, on screen: Rect) -> Rect { screen }
            func draw(structure: Rect, kind: WindowKind, isCollapsed: Bool, isActive: Bool, in port: Port, for window: Window) {
                port.paint(Rect(top: structure.top, left: structure.left, bottom: window.contentBounds.top, right: structure.right),
                           color: RGBColor(red: 0, green: 0, blue: 0xFFFF))
            }
        }
        let manager = manager()
        let window = try manager.newWindow(bounds: content, definition: Own())
        let picture = window.picture(isActive: true)
        #expect(color(picture, 85, 200) == 0x0000FF)
        #expect(color(picture, 200, 200) == 0xFFFFFF)
    }
}
