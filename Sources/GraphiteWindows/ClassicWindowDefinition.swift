// The classic window definitions a procID names, with the frames Mac OS 9.2.2
// gave them around a window's content (ReferenceTests/Retro68/WindowRecord-
// macos-9.2.2-ppc.txt). These are the structure boxes alone: the capture does
// not say what shape the region within a box is. Where the boxes of a title
// bar sit wasn't captured either; they are where the standard definition puts
// them.

import GraphiteCore
import Graphite2D

public struct ClassicWindowDefinition: WindowDefinition {

    /// A procID NewWindow takes: documentProc (0), dBoxProc (1), plainDBox
    /// (2), altDBoxProc (3), noGrowDocProc (4), movableDBoxProc (5),
    /// zoomDocProc (8), zoomNoGrow (12) and rDocProc (16).
    public let procID: Int16

    /// Nil for a procID that isn't one of those.
    public init?(procID: Int16) {
        switch procID {
        case 0, 1, 2, 3, 4, 5, 8, 12, 16: self.procID = procID
        default: return nil
        }
    }

    /// GetWVariant: rDocProc's low bits are its corner radius, not a variant.
    public var variant: Int16 { procID & 0x0F }

    /// A record's spareFlag: set for the zooming kinds.
    public var zooms: Bool { procID == 8 || procID == 12 }

    /// A record's goAwayFlag for NewWindow's: the two dialog kinds, 1 and 5,
    /// recorded none; the others kept it, with or without a title bar.
    public func recordsGoAway(_ goAway: Bool) -> Bool {
        goAway && procID != 1 && procID != 5
    }

    /// The class and attributes to make the window with. `goAway` is
    /// NewWindow's goAwayFlag.
    public func kind(goAway: Bool) -> WindowKind {
        let windowClass: WindowClass = switch procID {
        case 1: .modal
        case 2: .plain
        case 3: .alternatePlain
        case 5: .movableModal
        default: .document
        }
        var attributes: WindowAttributes = []
        if goAway, hasTitleBar { attributes.insert(.closeBox) }
        if procID == 0 || procID == 8 { attributes.insert(.resizable) }
        if zooms { attributes.insert(.fullZoom) }
        return WindowKind(windowClass: windowClass, attributes: attributes)
    }

    private var hasTitleBar: Bool {
        switch procID {
        case 1, 2, 3: false
        default: true
        }
    }

    /// The structure past the content on each side.
    private var frame: (top: Int16, left: Int16, bottom: Int16, right: Int16) {
        switch procID {
        case 1: (6, 6, 7, 7)
        case 2: (1, 1, 1, 1)
        case 3: (1, 1, 3, 3)
        case 5: (27, 6, 7, 7)
        case 16: (19, 1, 1, 1)
        default: (22, 6, 7, 7)
        }
    }

    public func features(of kind: WindowKind) -> WindowFeatures {
        var features: WindowFeatures = [.canGetWindowRegion, .isOpaque]
        if kind.attributes.contains(.resizable) { features.insert(.canGrow) }
        if kind.attributes.contains(.fullZoom) { features.insert(.canZoom) }
        if hasTitleBar { features.formUnion([.hasTitleBar, .canMeasureTitle]) }
        if procID == 1 || procID == 5 { features.insert(.isModal) }
        return features
    }

    public func contentBounds(within structure: Rect, of kind: WindowKind, isCollapsed: Bool) -> Rect {
        guard !isCollapsed else { return .zero }
        return Rect(top: structure.top + frame.top, left: structure.left + frame.left,
                    bottom: structure.bottom - frame.bottom, right: structure.right - frame.right)
    }

    public func structureBounds(around content: Rect, of kind: WindowKind) -> Rect {
        Rect(top: content.top - frame.top, left: content.left - frame.left,
             bottom: content.bottom + frame.bottom, right: content.right + frame.right)
    }

    private func titleBar(of structure: Rect) -> Rect? {
        guard hasTitleBar else { return nil }
        return Rect(top: structure.top, left: structure.left, bottom: structure.top + frame.top, right: structure.right)
    }

    private func box(_ left: Int16, in structure: Rect) -> Rect {
        let top = structure.top + (frame.top - 11) / 2
        return Rect(top: top, left: left, bottom: top + 11, right: left + 11)
    }

    private func closeBox(of structure: Rect, kind: WindowKind) -> Rect? {
        kind.attributes.contains(.closeBox) ? box(structure.left + 4, in: structure) : nil
    }

    private func zoomBox(of structure: Rect, kind: WindowKind) -> Rect? {
        kind.attributes.contains(.fullZoom) ? box(structure.right - 15, in: structure) : nil
    }

    private func growBox(of structure: Rect, kind: WindowKind) -> Rect? {
        guard kind.attributes.contains(.resizable) else { return nil }
        let content = contentBounds(within: structure, of: kind, isCollapsed: false)
        guard content.width > 15, content.height > 15 else { return nil }
        return Rect(top: content.bottom - 15, left: content.right - 15, bottom: content.bottom, right: content.right)
    }

    public func region(_ code: WindowRegion, of structure: Rect, kind: WindowKind, isCollapsed: Bool) -> Region {
        func region(_ rect: Rect?) -> Region { rect.map { Region(rect: $0) } ?? Region() }
        let close = closeBox(of: structure, kind: kind)
        let zoom = isCollapsed ? nil : zoomBox(of: structure, kind: kind)
        switch code {
        case .structure: return Region(rect: structure)
        case .content: return Region(rect: contentBounds(within: structure, of: kind, isCollapsed: isCollapsed))
        case .grow: return region(isCollapsed ? nil : growBox(of: structure, kind: kind))
        case .titleBar, .titleText: return region(titleBar(of: structure))
        case .drag: return region(titleBar(of: structure)).subtracting(region(close)).subtracting(region(zoom))
        case .closeBox: return region(close)
        case .zoomBox: return region(zoom)
        default: return Region()
        }
    }

    public func hitTest(_ point: Point, in structure: Rect, kind: WindowKind,
                        isCollapsed: Bool, isInStandardState: Bool) -> WindowDefPart {
        guard structure.contains(point) else { return .noHit }
        if titleBar(of: structure)?.contains(point) == true {
            if closeBox(of: structure, kind: kind)?.contains(point) == true { return .goAway }
            if !isCollapsed, zoomBox(of: structure, kind: kind)?.contains(point) == true {
                return isInStandardState ? .zoomOut : .zoomIn
            }
            return .drag
        }
        if !isCollapsed, growBox(of: structure, kind: kind)?.contains(point) == true { return .grow }
        return contentBounds(within: structure, of: kind, isCollapsed: isCollapsed).contains(point) ? .content : .structure
    }

    public func standardBounds(of kind: WindowKind, contentSize: Point, on screen: Rect) -> Rect {
        // As large as the screen allows.
        screen
    }

    /// A document window's frame is the one captured; the other kinds',
    /// whose looks weren't, are plain ones.
    public func draw(structure: Rect, kind: WindowKind, isCollapsed: Bool, isActive: Bool, in port: Port) {
        switch procID {
        case 0 where !isCollapsed, 4 where !isCollapsed, 8 where !isCollapsed, 12 where !isCollapsed:
            PlatinumDocumentFrame(isActive: isActive, hasCloseBox: kind.attributes.contains(.closeBox),
                                  hasZoomBox: zooms).draw(structure: structure, in: port)
        default:
            drawPlainFrame(structure: structure, kind: kind, isCollapsed: isCollapsed, isActive: isActive, in: port)
        }
    }

    /// The captured box of a document window that has one.
    public func drawGrowBox(contentBounds content: Rect, kind: WindowKind, isActive: Bool, in port: Port) {
        guard procID == 0 || procID == 8, kind.attributes.contains(.resizable), content.width > 15, content.height > 15 else { return }
        PlatinumDocumentFrame.drawGrowBox(contentBounds: content, isActive: isActive, in: port)
    }
}
