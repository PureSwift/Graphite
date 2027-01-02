// Window definitions, the WDEFs, as Swift sees them: the shape of a
// window's frame — where its content sits in its structure, where its
// title bar and its boxes are, what its parts can do — and the size its
// structure takes when the window is zoomed. The standard window classes
// have theirs built in, the look of Mac OS 8 and 9; the layer that exports
// Carbon implements this over a guest's WDEF.

import GraphiteCore
import Graphite2D

/// A window definition procedure: the shape of a window of a kind. The
/// Window Manager asks it for everything the frame decides and nothing the
/// program does.
public protocol WindowDefinition: Sendable {

    /// kWindowMsgGetFeatures: what the frame's parts can do.
    func features(of kind: WindowKind) -> WindowFeatures

    /// kWindowMsgCalculateShape: where the content sits in the structure.
    /// A collapsed window has none.
    func contentBounds(within structure: Rect, of kind: WindowKind, isCollapsed: Bool) -> Rect

    /// Where the structure sits around the content: what the Window Manager
    /// works out for a window placed by its content, as CreateNewWindow
    /// places it.
    func structureBounds(around content: Rect, of kind: WindowKind) -> Rect

    /// kWindowMsgGetRegion: a part of the frame, in the structure's
    /// coordinates. A part the window doesn't have is the empty region.
    func region(_ code: WindowRegion, of structure: Rect, kind: WindowKind, isCollapsed: Bool) -> Region

    /// kWindowMsgHitTest: the part of the window a point of its structure
    /// is on, wNoHit outside it. `isInStandardState` tells the zoom box's
    /// state.
    func hitTest(_ point: Point, in structure: Rect, kind: WindowKind,
                 isCollapsed: Bool, isInStandardState: Bool) -> WindowDefPart

    /// ZoomWindow's standard state: the structure the window takes to be
    /// as large as `screen` allows, centered on it. The zoom attributes say
    /// which of the window's dimensions grow to fill it; `contentSize` is
    /// the window's own, which the others keep.
    func standardBounds(of kind: WindowKind, contentSize: Point, on screen: Rect) -> Rect

    /// kWindowMsgDraw: the frame around the content, in the structure's
    /// coordinates, without the title's text. The content is left as it is
    /// but for a grow box that sits in it.
    func draw(structure: Rect, kind: WindowKind, isCollapsed: Bool, isActive: Bool, in port: Port)

    /// kWindowMsgDrawGrowBox: what the window has in its content's bottom
    /// right corner, in the coordinates of the content's port. Nothing for a
    /// definition whose frame has the grow box.
    func drawGrowBox(contentBounds: Rect, kind: WindowKind, isActive: Bool, in port: Port)

    // The same messages for one window, which a window asks its definition
    // once it exists: a definition that answers each window its own way (a
    // program's own definition, called with the window it is asked about)
    // implements these. Each forwards to the message above unless it is
    // implemented. A window asks for its first structure before it exists,
    // with the message above.

    func features(of kind: WindowKind, for window: Window) -> WindowFeatures

    func contentBounds(within structure: Rect, of kind: WindowKind, isCollapsed: Bool, for window: Window) -> Rect

    func structureBounds(around content: Rect, of kind: WindowKind, for window: Window) -> Rect

    func region(_ code: WindowRegion, of structure: Rect, kind: WindowKind, isCollapsed: Bool, for window: Window) -> Region

    func hitTest(_ point: Point, in structure: Rect, kind: WindowKind,
                 isCollapsed: Bool, isInStandardState: Bool, for window: Window) -> WindowDefPart

    func standardBounds(of kind: WindowKind, contentSize: Point, on screen: Rect, for window: Window) -> Rect

    func draw(structure: Rect, kind: WindowKind, isCollapsed: Bool, isActive: Bool, in port: Port, for window: Window)

    func drawGrowBox(contentBounds: Rect, kind: WindowKind, isActive: Bool, in port: Port, for window: Window)
}

extension WindowDefinition {

    public func features(of kind: WindowKind, for window: Window) -> WindowFeatures {
        features(of: kind)
    }

    public func contentBounds(within structure: Rect, of kind: WindowKind, isCollapsed: Bool, for window: Window) -> Rect {
        contentBounds(within: structure, of: kind, isCollapsed: isCollapsed)
    }

    public func structureBounds(around content: Rect, of kind: WindowKind, for window: Window) -> Rect {
        structureBounds(around: content, of: kind)
    }

    public func region(_ code: WindowRegion, of structure: Rect, kind: WindowKind, isCollapsed: Bool, for window: Window) -> Region {
        region(code, of: structure, kind: kind, isCollapsed: isCollapsed)
    }

    public func hitTest(_ point: Point, in structure: Rect, kind: WindowKind,
                        isCollapsed: Bool, isInStandardState: Bool, for window: Window) -> WindowDefPart {
        hitTest(point, in: structure, kind: kind, isCollapsed: isCollapsed, isInStandardState: isInStandardState)
    }

    public func standardBounds(of kind: WindowKind, contentSize: Point, on screen: Rect, for window: Window) -> Rect {
        standardBounds(of: kind, contentSize: contentSize, on: screen)
    }

    /// A definition that only gives a shape draws nothing.
    public func draw(structure: Rect, kind: WindowKind, isCollapsed: Bool, isActive: Bool, in port: Port) {}

    public func draw(structure: Rect, kind: WindowKind, isCollapsed: Bool, isActive: Bool, in port: Port, for window: Window) {
        draw(structure: structure, kind: kind, isCollapsed: isCollapsed, isActive: isActive, in: port)
    }

    public func drawGrowBox(contentBounds: Rect, kind: WindowKind, isActive: Bool, in port: Port) {}

    public func drawGrowBox(contentBounds: Rect, kind: WindowKind, isActive: Bool, in port: Port, for window: Window) {
        drawGrowBox(contentBounds: contentBounds, kind: kind, isActive: isActive, in: port)
    }
}

/// The definition the standard window classes use, the look of Mac OS 8
/// and 9: a title bar with the boxes the attributes give it, a four-pixel
/// frame around a document's content, a shorter title bar and no frame on
/// a palette, and nothing at all on a frameless window.
public struct StandardWindowDefinition: WindowDefinition {

    public init() {}

    // MARK: The frame's shape

    /// The title bar's height, 0 for a class without one.
    private func titleBarHeight(of kind: WindowKind) -> Int16 {
        guard !kind.attributes.contains(.noTitleBar) else { return 0 }
        switch kind.windowClass {
        case .alert, .movableAlert, .modal, .movableModal, .document: return 20
        case .floating, .utility, .toolbar: return 17
        default: return 0
        }
    }

    /// The frame around the content's left, right and bottom edges: a
    /// document's platinum border, a plain window's single pixel, nothing
    /// on a frameless window.
    private func frameThickness(of kind: WindowKind) -> Int16 {
        switch kind.windowClass {
        case .alert, .movableAlert, .modal, .movableModal, .document: return 4
        case .plain, .alternatePlain: return 1
        default: return 0
        }
    }

    private func hasTitleBar(of kind: WindowKind) -> Bool {
        titleBarHeight(of: kind) > 0
    }

    public func features(of kind: WindowKind) -> WindowFeatures {
        let attributes = kind.attributes
        var features: WindowFeatures = [.canGetWindowRegion, .isOpaque]
        if attributes.contains(.resizable) { features.insert(.canGrow) }
        if attributes.contains(.fullZoom) { features.insert(.canZoom) }
        if attributes.contains(.collapseBox) { features.insert(.canCollapse) }
        if hasTitleBar(of: kind) {
            features.formUnion([.hasTitleBar, .supportsModifiedBit, .canMeasureTitle])
        }
        switch kind.windowClass {
        case .modal, .movableModal: features.insert(.isModal)
        case .alert, .movableAlert, .sheetAlert: features.insert(.isAlert)
        default: break
        }
        return features
    }

    public func contentBounds(within structure: Rect, of kind: WindowKind, isCollapsed: Bool) -> Rect {
        guard !isCollapsed else { return .zero }
        let title = titleBarHeight(of: kind), frame = frameThickness(of: kind)
        let top = title > 0 ? title : frame
        return Rect(top: structure.top + top, left: structure.left + frame,
                    bottom: structure.bottom - frame, right: structure.right - frame)
    }

    public func structureBounds(around content: Rect, of kind: WindowKind) -> Rect {
        let title = titleBarHeight(of: kind), frame = frameThickness(of: kind)
        let top = title > 0 ? title : frame
        return Rect(top: content.top - top, left: content.left - frame,
                    bottom: content.bottom + frame, right: content.right + frame)
    }

    // MARK: The frame's parts

    /// A box in the title bar: 11 pixels square, four from a side, set to
    /// the bar's middle.
    private func boxRect(topOf bar: Int16, fromEdge: Int16, kind: WindowKind) -> Rect {
        let top = bar + (titleBarHeight(of: kind) - 11) / 2
        return Rect(top: top, left: fromEdge, bottom: top + 11, right: fromEdge + 11)
    }

    private func closeBoxRect(in structure: Rect, kind: WindowKind) -> Rect? {
        guard kind.attributes.contains(.closeBox) else { return nil }
        return boxRect(topOf: structure.top, fromEdge: structure.left + 4, kind: kind)
    }

    private func zoomBoxRect(in structure: Rect, kind: WindowKind) -> Rect? {
        guard kind.attributes.contains(.fullZoom) else { return nil }
        return boxRect(topOf: structure.top, fromEdge: structure.right - 15, kind: kind)
    }

    private func collapseBoxRect(in structure: Rect, kind: WindowKind) -> Rect? {
        guard kind.attributes.contains(.collapseBox) else { return nil }
        // A zoom box, when there is one, sits at the right edge; the
        // collapse box takes the next place to its left.
        let fromEdge = kind.attributes.contains(.fullZoom) ? structure.right - 30 : structure.right - 15
        return boxRect(topOf: structure.top, fromEdge: fromEdge, kind: kind)
    }

    /// The grow box: the bottom-right corner of the content, where a
    /// document's scroll bars meet.
    private func growRect(in structure: Rect, kind: WindowKind) -> Rect? {
        guard kind.attributes.contains(.resizable) else { return nil }
        let content = contentBounds(within: structure, of: kind, isCollapsed: false)
        guard !content.isEmpty, content.width > 15, content.height > 15 else { return nil }
        return Rect(top: content.bottom - 15, left: content.right - 15, bottom: content.bottom, right: content.right)
    }

    private func titleBarRect(of structure: Rect, kind: WindowKind) -> Rect? {
        let height = titleBarHeight(of: kind)
        guard height > 0 else { return nil }
        return Rect(top: structure.top, left: structure.left, bottom: structure.top + height, right: structure.right)
    }

    public func region(_ code: WindowRegion, of structure: Rect, kind: WindowKind, isCollapsed: Bool) -> Region {
        switch code {
        case .structure:
            return Region(rect: structure)
        case .content:
            return Region(rect: contentBounds(within: structure, of: kind, isCollapsed: isCollapsed))
        case .grow:
            return (isCollapsed ? nil : growRect(in: structure, kind: kind)).map { Region(rect: $0) } ?? Region()
        case .update, .globalPort:
            // The Window Manager's own, which it answers before asking the
            // definition.
            return Region()
        case .titleBar, .titleText, .drag, .closeBox, .zoomBox, .collapseBox, .titleProxyIcon, .toolbarButton, .opaque:
            guard let bar = titleBarRect(of: structure, kind: kind) else { return Region() }
            let close = closeBoxRect(in: structure, kind: kind)
            let zoom = isCollapsed ? nil : zoomBoxRect(in: structure, kind: kind)
            let collapse = collapseBoxRect(in: structure, kind: kind)
            switch code {
            case .titleBar:
                return Region(rect: bar)
            case .titleText:
                let left = (close?.right ?? bar.left) + 4
                let right = [zoom?.left, collapse?.left].compactMap { $0 }.min().map { $0 - 4 } ?? bar.right - 4
                guard left < right else { return Region() }
                return Region(rect: Rect(top: bar.top, left: left, bottom: bar.bottom, right: right))
            case .drag:
                var drag = Region(rect: bar)
                for box in [close, zoom, collapse] {
                    if let box { drag = drag.subtracting(Region(rect: box)) }
                }
                return drag
            case .closeBox:
                return close.map { Region(rect: $0) } ?? Region()
            case .zoomBox:
                return zoom.map { Region(rect: $0) } ?? Region()
            case .collapseBox:
                return collapse.map { Region(rect: $0) } ?? Region()
            default:
                return Region()
            }
        }
    }

    public func hitTest(_ point: Point, in structure: Rect, kind: WindowKind,
                        isCollapsed: Bool, isInStandardState: Bool) -> WindowDefPart {
        guard structure.contains(point) else { return .noHit }
        if hasTitleBar(of: kind), let bar = titleBarRect(of: structure, kind: kind), bar.contains(point) {
            if let box = closeBoxRect(in: structure, kind: kind), Region(rect: box).contains(point) { return .goAway }
            // A collapsed window keeps its close and collapse boxes but
            // shows no zoom box.
            if !isCollapsed, let box = zoomBoxRect(in: structure, kind: kind), Region(rect: box).contains(point) {
                return isInStandardState ? .zoomOut : .zoomIn
            }
            if let box = collapseBoxRect(in: structure, kind: kind), Region(rect: box).contains(point) { return .collapseBox }
            return .drag
        }
        if !isCollapsed, let box = growRect(in: structure, kind: kind), Region(rect: box).contains(point) {
            return .grow
        }
        if contentBounds(within: structure, of: kind, isCollapsed: isCollapsed).contains(point) {
            return .content
        }
        return .structure
    }

    public func standardBounds(of kind: WindowKind, contentSize: Point, on screen: Rect) -> Rect {
        let attributes = kind.attributes
        let width = attributes.contains(.horizontalZoom) ? screen.width : Int(contentSize.h)
        let height = attributes.contains(.verticalZoom) ? screen.height : Int(contentSize.v)
        // Centered on the screen, at its edge where the window fills it.
        let left = screen.left + Int16(clamping: (screen.width - width) / 2)
        let top = screen.top + Int16(clamping: (screen.height - height) / 2)
        return Rect(top: top, left: left,
                    bottom: top + Int16(clamping: height), right: left + Int16(clamping: width))
    }

    public func draw(structure: Rect, kind: WindowKind, isCollapsed: Bool, isActive: Bool, in port: Port) {
        drawPlainFrame(structure: structure, kind: kind, isCollapsed: isCollapsed, isActive: isActive, in: port)
    }
}

extension WindowDefinition {

    /// A plain frame for any sizes: one outline around the structure,
    /// another around the content, and gray between.
    func drawPlainFrame(structure: Rect, kind: WindowKind, isCollapsed: Bool, isActive: Bool, in port: Port) {
        let content = contentBounds(within: structure, of: kind, isCollapsed: isCollapsed)
        guard content != structure, !structure.isEmpty else { return }
        func fill(_ area: Region, _ color: RGBColor) {
            for piece in area.rectangles { port.paint(piece, color: color) }
        }
        let inside = Region(rect: content)
        let gray: UInt16 = isActive ? 0xCCCC : 0xDDDD
        fill(Region(rect: structure).subtracting(inside), .black)
        let edge = content.isEmpty ? content : content.insetBy(dh: -1, dv: -1)
        fill(Region(rect: structure.insetBy(dh: 1, dv: 1)).subtracting(Region(rect: edge)), RGBColor(red: gray, green: gray, blue: gray))
        for code in [WindowRegion.closeBox, .zoomBox, .collapseBox] where isActive {
            let box = region(code, of: structure, kind: kind, isCollapsed: isCollapsed)
            fill(box.subtracting(box.insetBy(dh: 1, dv: 1)), .black)
        }
    }
}
