// The window definition of Mac OS X's theme: the frames GraphiteAppearance
// has from Mac OS X 10.5.8. A document window's content starts 22 pixels
// below its structure's top and reaches its other three edges there
// (ReferenceTests/Carbon/HIViewControls-macos-10.5.8-ppc.txt, the content
// view's frame); the other classes' sizes are their theme windows'
// (ReferenceTests/Carbon/Appearance-macos-10.5.8-ppc.txt).

import GraphiteCore
import Graphite2D
import GraphiteAppearance

public struct ThemeWindowDefinition: WindowDefinition {

    /// For the classes the theme has no window for, and for what a frame's
    /// look doesn't decide.
    private let standard = StandardWindowDefinition()

    public init() {}

    /// The theme's window for a class, nil for one it has none for: a plain
    /// or frameless window, or one without its title bar.
    public static func type(of kind: WindowKind) -> ThemeWindowType? {
        guard !kind.attributes.contains(.noTitleBar) else { return nil }
        switch kind.windowClass {
        case .document: return .document
        case .modal: return .dialog
        case .movableModal: return .movableDialog
        case .alert: return .alert
        case .movableAlert: return .movableAlert
        case .floating, .utility, .toolbar: return kind.attributes.contains(.sideTitlebar) ? .utilitySide : .utility
        case .sheet, .sheetAlert: return .sheet
        case .drawer: return .drawer
        case .help, .plain, .overlay, .alternatePlain, .simple: return nil
        }
    }

    // MARK: The theme's window

    private func attributes(of kind: WindowKind, type: ThemeWindowType, isCollapsed: Bool) -> ThemeWindowAttributes {
        var attributes: ThemeWindowAttributes = []
        // An alert's or a sheet's title would take the top of its content.
        if type != .alert, type != .sheet { attributes.insert(.titleText) }
        if kind.attributes.contains(.closeBox) { attributes.insert(.closeBox) }
        if kind.attributes.contains(.collapseBox) { attributes.insert(.collapseBox) }
        if kind.attributes.contains(.toolbarButton) { attributes.insert(.toolbarButton) }
        if isCollapsed {
            // Its title bar alone, with no zoom box.
            attributes.insert(.isCollapsed)
        } else {
            if kind.attributes.contains(.resizable) { attributes.insert(.grow) }
            if kind.attributes.contains(.horizontalZoom) { attributes.insert(.horizontalZoom) }
            if kind.attributes.contains(.verticalZoom) { attributes.insert(.verticalZoom) }
        }
        return attributes
    }

    /// A movable dialog's content is four pixels wider on each side than the
    /// rectangle the theme is given.
    private func overhang(of type: ThemeWindowType) -> Int16 { type == .movableDialog ? 4 : 0 }

    /// The frame's width on each side of the content.
    private func widths(of kind: WindowKind, type: ThemeWindowType) -> Rect {
        let content = Rect(top: 100, left: 100, bottom: 300, right: 300)
        let window = ThemeWindow(type: type, content: content, attributes: attributes(of: kind, type: type, isCollapsed: false))
        guard let structure = try? window.region(.structure).bounds else { return .zero }
        let over = overhang(of: type)
        return Rect(top: content.top - structure.top, left: content.left - over - structure.left,
                    bottom: structure.bottom - content.bottom, right: structure.right - content.right - over)
    }

    private func window(in structure: Rect, of kind: WindowKind, type: ThemeWindowType, isCollapsed: Bool) -> ThemeWindow {
        let frame = widths(of: kind, type: type), over = overhang(of: type)
        let top = structure.top &+ frame.top
        let content = Rect(top: top, left: structure.left &+ frame.left &+ over,
                           bottom: max(top, structure.bottom &- frame.bottom), right: structure.right &- frame.right &- over)
        return ThemeWindow(type: type, content: content, attributes: attributes(of: kind, type: type, isCollapsed: isCollapsed))
    }

    // MARK: The frame's shape

    public func features(of kind: WindowKind) -> WindowFeatures { standard.features(of: kind) }

    public func contentBounds(within structure: Rect, of kind: WindowKind, isCollapsed: Bool) -> Rect {
        guard let type = Self.type(of: kind) else {
            return standard.contentBounds(within: structure, of: untitled(kind), isCollapsed: isCollapsed)
        }
        guard !isCollapsed else { return .zero }
        let frame = widths(of: kind, type: type)
        return Rect(top: structure.top &+ frame.top, left: structure.left &+ frame.left,
                    bottom: structure.bottom &- frame.bottom, right: structure.right &- frame.right)
    }

    public func structureBounds(around content: Rect, of kind: WindowKind) -> Rect {
        guard let type = Self.type(of: kind) else { return standard.structureBounds(around: content, of: untitled(kind)) }
        let frame = widths(of: kind, type: type)
        return Rect(top: content.top &- frame.top, left: content.left &- frame.left,
                    bottom: content.bottom &+ frame.bottom, right: content.right &+ frame.right)
    }

    /// A window that gave up its title bar has no frame here, where the
    /// standard definition would leave it its border.
    private func untitled(_ kind: WindowKind) -> WindowKind {
        kind.attributes.contains(.noTitleBar) ? WindowKind(windowClass: .simple, attributes: kind.attributes) : kind
    }

    public func region(_ code: WindowRegion, of structure: Rect, kind: WindowKind, isCollapsed: Bool) -> Region {
        guard let type = Self.type(of: kind) else {
            return standard.region(code, of: structure, kind: untitled(kind), isCollapsed: isCollapsed)
        }
        let window = window(in: structure, of: kind, type: type, isCollapsed: isCollapsed)
        func part(_ part: ThemeWindowRegion) -> Region { (try? window.region(part)) ?? Region() }
        switch code {
        case .content: return Region(rect: contentBounds(within: structure, of: kind, isCollapsed: isCollapsed))
        case .structure: return part(.structure)
        case .titleBar: return part(.titleBar)
        case .drag: return part(.drag)
        case .grow: return part(.grow)
        case .toolbarButton: return part(.toolbarButton)
        // A document window's title bar has a place for each button, which
        // the theme answers with even for a button that isn't there.
        case .closeBox: return window.attributes.contains(.closeBox) ? part(.closeBox) : Region()
        case .collapseBox: return window.attributes.contains(.collapseBox) ? part(.collapseBox) : Region()
        case .zoomBox: return window.attributes.isDisjoint(with: .fullZoom) ? Region() : part(.zoomBox)
        case .titleText: return titleText(of: window)
        case .titleProxyIcon, .opaque, .update, .globalPort: return Region()
        }
    }

    /// Where the title has room: the title bar between its buttons and its
    /// end, four pixels from each. Graphite's own choice: the theme answers
    /// for a title of one width.
    private func titleText(of window: ThemeWindow) -> Region {
        guard window.type != .utilitySide, let bar = try? window.region(.titleBar).bounds, !bar.isEmpty else { return Region() }
        func bounds(_ part: ThemeWindowRegion) -> Rect? {
            guard let region = try? window.region(part), !region.isEmpty else { return nil }
            return region.bounds
        }
        let left = [ThemeWindowRegion.closeBox, .collapseBox, .zoomBox].compactMap { bounds($0)?.right }.max() ?? bar.left
        let right = bounds(.toolbarButton)?.left ?? bar.right
        guard left &+ 4 < right &- 4 else { return Region() }
        return Region(rect: Rect(top: bar.top, left: left &+ 4, bottom: bar.bottom, right: right &- 4))
    }

    public func hitTest(_ point: Point, in structure: Rect, kind: WindowKind,
                        isCollapsed: Bool, isInStandardState: Bool) -> WindowDefPart {
        guard let type = Self.type(of: kind) else {
            return standard.hitTest(point, in: structure, kind: untitled(kind), isCollapsed: isCollapsed, isInStandardState: isInStandardState)
        }
        let window = window(in: structure, of: kind, type: type, isCollapsed: isCollapsed)
        switch type == .drawer ? nil : window.part(at: point) {
        case .closeBox: return .goAway
        case .zoomBox: return isInStandardState ? .zoomOut : .zoomIn
        case .collapseBox: return .collapseBox
        case .toolbarButton: return .toolbarButton
        case .drag, .titleText: return .drag
        default: break
        }
        func holds(_ part: ThemeWindowRegion) -> Bool { (try? window.region(part).contains(point)) ?? false }
        if holds(.grow) { return .grow }
        if contentBounds(within: structure, of: kind, isCollapsed: isCollapsed).contains(point) { return .content }
        if type == .movableAlert, holds(.drag) { return .drag }
        return holds(.structure) ? .structure : .noHit
    }

    public func standardBounds(of kind: WindowKind, contentSize: Point, on screen: Rect) -> Rect {
        standard.standardBounds(of: kind, contentSize: contentSize, on: screen)
    }

    // MARK: Drawing

    public func draw(structure: Rect, kind: WindowKind, isCollapsed: Bool, isActive: Bool, in port: Port) {
        guard let type = Self.type(of: kind) else {
            return standard.draw(structure: structure, kind: untitled(kind), isCollapsed: isCollapsed, isActive: isActive, in: port)
        }
        let window = window(in: structure, of: kind, type: type, isCollapsed: isCollapsed)
        if let fills = try? ThemeDrawing.window(window, state: isActive ? .active : .inactive) { port.draw(fills) }
    }
}
