import Testing
import GraphiteCore
import Graphite2D
import GraphiteWindows

/// A definition that answers each window by its reference constant: a
/// frame as wide as the constant, and a title bar that size again. It
/// keeps the windows it was asked about.
private final class PerWindowDefinition: WindowDefinition, @unchecked Sendable {

    var asked: [ObjectIdentifier] = []

    func features(of kind: WindowKind) -> WindowFeatures { [] }
    func contentBounds(within structure: Rect, of kind: WindowKind, isCollapsed: Bool) -> Rect { structure }
    func structureBounds(around content: Rect, of kind: WindowKind) -> Rect { content }
    func region(_ code: WindowRegion, of structure: Rect, kind: WindowKind, isCollapsed: Bool) -> Region { Region() }
    func hitTest(_ point: Point, in structure: Rect, kind: WindowKind, isCollapsed: Bool, isInStandardState: Bool) -> WindowDefPart {
        structure.contains(point) ? .content : .noHit
    }
    func standardBounds(of kind: WindowKind, contentSize: Point, on screen: Rect) -> Rect { screen }

    private func frame(_ window: Window) -> Int16 {
        asked.append(ObjectIdentifier(window))
        return Int16(window.referenceConstant)
    }

    func contentBounds(within structure: Rect, of kind: WindowKind, isCollapsed: Bool, for window: Window) -> Rect {
        let width = frame(window)
        return Rect(top: structure.top + width * 2, left: structure.left + width,
                    bottom: structure.bottom - width, right: structure.right - width)
    }

    func structureBounds(around content: Rect, of kind: WindowKind, for window: Window) -> Rect {
        let width = frame(window)
        return Rect(top: content.top - width * 2, left: content.left - width,
                    bottom: content.bottom + width, right: content.right + width)
    }

    func region(_ code: WindowRegion, of structure: Rect, kind: WindowKind, isCollapsed: Bool, for window: Window) -> Region {
        guard code == .titleBar else { return Region() }
        let width = frame(window)
        return Region(rect: Rect(top: structure.top, left: structure.left, bottom: structure.top + width * 2, right: structure.right))
    }

    func hitTest(_ point: Point, in structure: Rect, kind: WindowKind, isCollapsed: Bool, isInStandardState: Bool,
                 for window: Window) -> WindowDefPart {
        _ = frame(window)
        guard structure.contains(point) else { return .noHit }
        return contentBounds(within: structure, of: kind, isCollapsed: isCollapsed, for: window).contains(point) ? .content : .drag
    }
}

@Suite struct WindowDefinitionWindowTests {

    private let manager = WindowManager(quickDraw: QuickDraw(screens: [GraphicsDevice.screen(width: 640, height: 480)]))

    @Test func aDefinitionAnswersEachWindowItsOwnWay() throws {
        let definition = PerWindowDefinition()
        let content = Rect(top: 100, left: 100, bottom: 200, right: 300)
        let thin = try manager.newWindow(windowClass: .document, bounds: content, definition: definition)
        let thick = try manager.newWindow(windowClass: .document, bounds: content, definition: definition)
        thin.referenceConstant = 2
        thick.referenceConstant = 10
        try thin.setBounds(content, region: .content)
        try thick.setBounds(content, region: .content)
        #expect(thin.structureBounds == Rect(top: 96, left: 98, bottom: 202, right: 302))
        #expect(thick.structureBounds == Rect(top: 80, left: 90, bottom: 210, right: 310))
        #expect(thin.contentBounds == content && thick.contentBounds == content)
        #expect(thick.region(.titleBar).bounds.height == 20)
        #expect(thick.hitTest(Point(v: 85, h: 150)) == .drag)
        #expect(thin.hitTest(Point(v: 85, h: 150)) == nil)
        #expect(definition.asked.contains(ObjectIdentifier(thin)) && definition.asked.contains(ObjectIdentifier(thick)))
    }

    @Test func theStandardDefinitionAnswersAsBefore() throws {
        let content = Rect(top: 100, left: 100, bottom: 200, right: 300)
        let window = try manager.newWindow(windowClass: .document, bounds: content)
        let standard = StandardWindowDefinition()
        #expect(window.structureBounds == standard.structureBounds(around: content, of: window.kind))
        #expect(window.region(.titleBar) == standard.region(.titleBar, of: window.structureBounds, kind: window.kind, isCollapsed: false))
    }
}
