// Tabs, menus, windows and grow boxes: the regions the theme gives them, as
// Mac OS X 10.5.8 answered (ReferenceTests/Carbon/Appearance-macos-10.5.8-ppc.txt).

import GraphiteCore
import Graphite2D

// MARK: - Tabs

/// ThemeTabDirection: which side of the pane the tabs are on.
public enum ThemeTabDirection: UInt16, Sendable {
    case north = 0, south, east, west
}

/// HIThemeTabPosition.
public enum ThemeTabPosition: UInt32, Sendable {
    case first = 0, middle, last, only
}

public enum ThemeTab {

    /// GetThemeTabRegion: the tab's rectangle, one pixel longer at its
    /// start, whatever its style.
    public static func region(bounds: Rect, direction: ThemeTabDirection) -> Region {
        let box = ThemeBox(bounds)
        let longer = direction == .north || direction == .south ? box.moved(0, -1, 0, 0) : box.moved(-1, 0, 0, 0)
        return Region(rect: longer.rect)
    }

    /// HIThemeGetTabShape: one pixel longer at its start for a tab in the
    /// middle or at the end, along the direction it lies.
    public static func shape(bounds: Rect, direction: ThemeTabDirection, position: ThemeTabPosition) -> Rect {
        guard position == .middle || position == .last else { return bounds }
        let box = ThemeBox(bounds)
        return (direction == .north || direction == .south ? box.moved(0, -1, 0, 0) : box.moved(-1, 0, 0, 0)).rect
    }

    /// HIThemeGetTabDrawShape: three pixels around the shape.
    public static func drawShape(bounds: Rect, direction: ThemeTabDirection, position: ThemeTabPosition) -> Rect {
        ThemeBox(shape(bounds: bounds, direction: direction, position: position)).outset(3).rect
    }

    /// HIThemeGetTabPaneContentShape: the pane less ten pixels on the tabs'
    /// side.
    public static func paneContent(bounds: Rect, direction: ThemeTabDirection) -> Rect {
        let box = ThemeBox(bounds)
        return switch direction {
        case .north: box.moved(10, 0, 0, 0).rect
        case .south: box.moved(0, 0, -10, 0).rect
        case .east: box.moved(0, 0, 0, -10).rect
        case .west: box.moved(0, 10, 0, 0).rect
        }
    }

    /// HIThemeGetTabPaneDrawShape: the pane and its shadow.
    public static func paneDraw(bounds: Rect) -> Rect { ThemeBox(bounds).moved(-6, -8, 8, 9).rect }
}

// MARK: - Menus

public enum ThemeMenu {

    /// GetThemeMenuBackgroundRegion: the menu four pixels taller each way,
    /// round at the bottom; a pop-up menu is round at the top too, and a
    /// submenu at its top right. paramErr for a type it doesn't know.
    public static func backgroundRegion(bounds: Rect, type: UInt16) throws(MacError) -> Region {
        let box = ThemeBox(bounds).moved(-4, 0, 4, 0)
        let bottom = [ThemeStep(-2, 1), ThemeStep(-1, 2)]
        switch type {
        case 0, 0x100, 0x101: return Region(box: box, steps: [ThemeStep(0, 0)] + bottom)
        case 1: return Region(box: box, steps: [ThemeStep(0, 2), ThemeStep(1, 1), ThemeStep(2, 0)] + bottom)
        case 2: return Region(box: box, steps: [ThemeStep(0, 0, 2), ThemeStep(1, 0, 1), ThemeStep(2, 0)] + bottom)
        default: throw .parameter
        }
    }
}

// MARK: - Windows

/// ThemeWindowType.
public enum ThemeWindowType: UInt16, Sendable {
    case document = 0, dialog, movableDialog, alert, movableAlert, plainDialog, shadowDialog, popup
    case utility = 8, utilitySide, sheet, drawer
}

/// ThemeWindowAttributes.
public struct ThemeWindowAttributes: OptionSet, Hashable, Sendable {
    public var rawValue: UInt32
    public init(rawValue: UInt32) { self.rawValue = rawValue }

    public static let grow = ThemeWindowAttributes(rawValue: 1 << 0)
    public static let horizontalZoom = ThemeWindowAttributes(rawValue: 1 << 3)
    public static let verticalZoom = ThemeWindowAttributes(rawValue: 1 << 4)
    public static let fullZoom: ThemeWindowAttributes = [.horizontalZoom, .verticalZoom]
    public static let closeBox = ThemeWindowAttributes(rawValue: 1 << 5)
    public static let collapseBox = ThemeWindowAttributes(rawValue: 1 << 6)
    public static let titleText = ThemeWindowAttributes(rawValue: 1 << 7)
    public static let isCollapsed = ThemeWindowAttributes(rawValue: 1 << 8)
    public static let toolbarButton = ThemeWindowAttributes(rawValue: 1 << 11)
}

/// WindowRegionCode, for the theme's windows.
public enum ThemeWindowRegion: UInt16, Sendable {
    case titleBar = 0, titleText, closeBox, zoomBox, drag = 5, grow, collapseBox, titleProxyIcon
    case structure = 32, content, toolbarButton = 41
}

public struct ThemeWindow: Hashable, Sendable {

    public var type: ThemeWindowType
    /// The content's rectangle, in the frame's coordinates.
    public var content: Rect
    public var attributes: ThemeWindowAttributes
    /// The title's width, which only places a utility window's.
    public var titleWidth: Int16

    public init(type: ThemeWindowType, content: Rect, attributes: ThemeWindowAttributes, titleWidth: Int16 = 0) {
        self.type = type
        self.content = content
        self.attributes = attributes
        self.titleWidth = titleWidth
    }

    /// Whether 10.5.8 draws it: the plain, shadow and pop-up types answer
    /// paramErr.
    public static func isDrawn(_ type: UInt16) -> Bool {
        ThemeWindowType(rawValue: type).map { ![.plainDialog, .shadowDialog, .popup].contains($0) } ?? false
    }

    private var box: ThemeBox { ThemeBox(content) }
    private var isUtility: Bool { type == .utility }
    private var isCollapsed: Bool { attributes.contains(.isCollapsed) && [.document, .utility, .utilitySide].contains(type) }
    /// Alerts and sheets put their title in the content.
    private var titleInContent: Bool { (type == .alert || type == .sheet) && attributes.contains(.titleText) }

    /// The title bar, above the content, or at the left of a side utility.
    private var titleBar: ThemeBox? {
        switch type {
        case .document: return ThemeBox(box.top - 22, box.left, box.top, box.right)
        case .movableDialog, .movableAlert: return ThemeBox(box.top - 22, box.left - 4, box.top, box.right + 4)
        case .utility: return ThemeBox(box.top - (attributes.isEmpty ? 12 : 16), box.left, box.top, box.right)
        case .utilitySide: return ThemeBox(box.top, box.left - (attributes.isEmpty ? 12 : 16), box.bottom, box.left)
        default: return nil
        }
    }

    private var titleBarRegion: Region {
        guard let bar = titleBar else { return Region() }
        switch type {
        case .document, .movableDialog, .movableAlert:
            return Region(box: bar, steps: [ThemeStep(0, 4), ThemeStep(1, 2), ThemeStep(2, 1), ThemeStep(4, 0)])
        default: return Region(rect: bar.rect)
        }
    }

    /// The three buttons, which a document window's title bar keeps a
    /// place for even without them.
    private func button(_ region: ThemeWindowRegion) -> (box: ThemeBox, steps: [ThemeStep], isPresent: Bool)? {
        let index = switch region {
        case .closeBox: 0
        case .collapseBox: 1
        case .zoomBox: 2
        default: -1
        }
        guard index >= 0, titleBar != nil else { return nil }
        let has: Bool = switch region {
        case .closeBox: attributes.contains(.closeBox)
        case .collapseBox: attributes.contains(.collapseBox)
        default: !attributes.isDisjoint(with: .fullZoom)
        }
        let small = [ThemeStep(0, 2), ThemeStep(1, 1), ThemeStep(2, 0), ThemeStep(10, 1), ThemeStep(11, 2)]
        switch type {
        case .document:
            let left = box.left + 6 + 22 * index
            let steps = has
                ? [ThemeStep(0, 6, 6), ThemeStep(1, 4), ThemeStep(2, 3), ThemeStep(3, 2), ThemeStep(4, 1), ThemeStep(6, 0),
                   ThemeStep(13, 1), ThemeStep(15, 2), ThemeStep(16, 3), ThemeStep(17, 4)]
                : [ThemeStep(0, 8), ThemeStep(1, 5), ThemeStep(2, 3), ThemeStep(3, 2), ThemeStep(5, 1), ThemeStep(8, 0),
                   ThemeStep(11, 1), ThemeStep(14, 2), ThemeStep(16, 3), ThemeStep(17, 5), ThemeStep(18, 8)]
            return (ThemeBox(box.top - 20, left, box.top - (has ? 2 : 1), left + 19), steps, has)
        case .utility where has:
            let left = box.left + 6 + 18 * index
            return (ThemeBox(box.top - 14, left, box.top - 2, left + 11), small, true)
        case .utilitySide where has:
            let top = box.top + 5 + 18 * index
            return (ThemeBox(top, box.left - 14, top + 12, box.left - 3), small, true)
        default: return nil
        }
    }

    private var growBox: Region {
        guard attributes.contains(.grow) else { return Region() }
        // A triangle in the corner, a pixel in from it; striped, with every
        // fourth diagonal missing.
        let diagonal = { (size: Int, isStriped: Bool) -> Region in
            var region = Region()
            let right = box.right - 1, top = box.bottom - 1 - size
            for row in 0 ..< size {
                for distance in 0 ... row where !isStriped || (row - distance) % 4 != 3 {
                    let x = right - 1 - distance
                    region = region.union(Region(rect: ThemeBox(top + row, x, top + row + 1, x + 1).rect))
                }
            }
            return region
        }
        switch type {
        case .document: return Region(rect: ThemeBox(box.bottom - 15, box.right - 15, box.bottom, box.right).rect)
        case .movableDialog where !attributes.contains(.isCollapsed):
            return Region(rect: ThemeBox(box.bottom - 15, box.right - 11, box.bottom, box.right + 4).rect)
        case .alert, .sheet: return diagonal(11, true)
        case .utility, .utilitySide: return diagonal(9, false)
        default: return Region()
        }
    }

    /// GetThemeWindowRegion: paramErr for a type 10.5.8 doesn't draw.
    public func region(_ region: ThemeWindowRegion) throws(MacError) -> Region {
        guard Self.isDrawn(type.rawValue) else { throw .parameter }
        return shape(region)
    }

    private func shape(_ region: ThemeWindowRegion) -> Region {
        if type == .drawer {
            if region == .content { return Region(rect: content) }
            guard region == .structure || region == .titleProxyIcon else { return Region() }
            let around = box.moved(-14, -8, 8, 8)
            return Region(box: around, steps: [ThemeStep(0, 3), ThemeStep(1, 2), ThemeStep(2, 1), ThemeStep(3, 0),
                                               ThemeStep(-3, 1), ThemeStep(-2, 2), ThemeStep(-1, 3)])
        }
        switch region {
        case .titleBar:
            return titleBarRegion
        case .drag:
            // A movable alert is dragged by its sides too.
            return type == .movableAlert ? frame.subtracting(Region(rect: content)) : titleBarRegion
        case .titleText:
            guard attributes.contains(.titleText) else { return Region() }
            if titleInContent { return Region(rect: ThemeBox(box.top, box.left, box.top + 27, box.right).rect) }
            guard let bar = titleBar else { return Region() }
            switch type {
            case .document: return Region(rect: ThemeBox(bar.top, box.left + 75, bar.bottom, box.left + 155).rect)
            case .movableDialog, .movableAlert:
                let middle = (box.left + box.right) / 2
                return Region(rect: ThemeBox(bar.top + 1, middle - 40, bar.bottom, middle + 40).rect)
            case .utility:
                let middle = (box.left + box.right) / 2
                return Region(rect: ThemeBox(bar.top, middle - 40, bar.bottom, middle + 40).rect)
            case .utilitySide:
                let buttons = attributes.isDisjoint(with: [.closeBox, .collapseBox, .fullZoom])
                let top = buttons ? (box.top + box.bottom) / 2 - 40 : box.top + 59
                return Region(rect: ThemeBox(top, bar.left, buttons ? top + 80 : box.bottom - 4, bar.right).rect)
            default: return Region()
            }
        case .closeBox, .zoomBox, .collapseBox:
            guard let button = button(region), button.isPresent || type == .document else { return Region() }
            return Region(box: button.box, steps: button.steps)
        case .grow:
            return growBox
        case .titleProxyIcon, .structure:
            return frame
        case .content:
            if isCollapsed { return Region() }
            var top = box.top
            if titleInContent { top += 27 }
            var left = box.left, right = box.right
            if type == .movableDialog { left -= 4; right += 4 }
            let content = Region(rect: ThemeBox(top, left, box.bottom, right).rect)
            return content.subtracting(growBox)
        case .toolbarButton:
            guard attributes.contains(.toolbarButton), titleBar != nil, type == .document || type == .utility else { return Region() }
            if type == .utility {
                return Region(box: ThemeBox(box.top - 13, box.right - 24, box.top - 3, box.right - 5),
                              steps: [ThemeStep(0, 1), ThemeStep(1, 0)])
            }
            return Region(box: ThemeBox(box.top - 19, box.right - 31, box.top - 4, box.right - 5),
                          steps: [ThemeStep(0, 5), ThemeStep(1, 3), ThemeStep(2, 2), ThemeStep(3, 1), ThemeStep(5, 0),
                                  ThemeStep(10, 1), ThemeStep(12, 2), ThemeStep(13, 3), ThemeStep(14, 5)])
        }
    }

    /// The whole window: its title bar and its content, or a collapsed
    /// one's title bar and grow box.
    private var frame: Region {
        let bar = titleBarRegion
        if isCollapsed { return bar.union(growBox) }
        var whole = box
        if type == .movableDialog || type == .movableAlert { whole = whole.moved(0, -4, 0, 4) }
        return bar.union(Region(rect: whole.rect))
    }

    /// GetThemeWindowRegionHit: the part at a point, the buttons first, and
    /// any part of the title bar that isn't a button or the title dragging.
    public func part(at point: Point) -> ThemeWindowRegion? {
        guard Self.isDrawn(type.rawValue) else { return nil }
        if type == .drawer { return shape(.structure).contains(point) ? .structure : nil }
        guard titleBar != nil, titleBarRegion.contains(point) else { return nil }
        // A utility window's buttons answer a pixel to each side of where
        // they are drawn, and its toolbar button a pixel in.
        let reach = type == .document ? 0 : 1
        for part in [ThemeWindowRegion.closeBox, .collapseBox, .zoomBox] {
            if let button = button(part), button.isPresent,
               Region(box: button.box, steps: button.steps).insetBy(dh: Int16(-reach), dv: 0).contains(point) {
                return part
            }
        }
        if shape(.toolbarButton).insetBy(dh: Int16(reach), dv: 0).contains(point) { return .toolbarButton }
        if type == .document {
            // An absent button's place is part of the window, not its title.
            for index in 0 ..< 3 {
                let left = Int(content.left) + 6 + 22 * index
                if Int(point.h) >= left, Int(point.h) < left + 19 { return .structure }
            }
        }
        if shape(.titleText).contains(point) { return .titleText }
        return .drag
    }
}

// MARK: - Grow boxes

public enum ThemeGrowBox {

    /// GetThemeStandaloneGrowBoxBounds: fifteen pixels square at the origin,
    /// or a small one eleven for an even direction and fourteen for an odd
    /// one, whichever way it grows.
    public static func bounds(origin: Point, direction: UInt16, isSmall: Bool) -> Rect {
        let size: Int16 = isSmall ? (direction & 1 == 0 ? 11 : 14) : 15
        return Rect(top: origin.v, left: origin.h, bottom: origin.v &+ size, right: origin.h &+ size)
    }
}
