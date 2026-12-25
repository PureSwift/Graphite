// Drawing the theme's pieces. Aqua's artwork is Apple's, and isn't copied
// here: each piece is flat areas in the theme's own colors, in the shapes
// above, kept within what the Mac draws over
// (ReferenceTests/Carbon/Appearance-macos-10.5.8-ppc.txt).

import GraphiteCore
import Graphite2D

/// An area of one color: what drawing a piece comes to, for a port or any
/// other surface to fill.
public struct ThemeFill: Hashable, Sendable {
    public var region: Region
    public var color: RGBColor

    public init(_ region: Region, _ color: RGBColor) {
        self.region = region
        self.color = color
    }

    public init(_ rect: Rect, _ color: RGBColor) {
        self.init(Region(rect: rect), color)
    }
}

/// ThemeDrawState.
public enum ThemeDrawState: UInt32, Sendable {
    case inactive = 0, active, pressed
    case rollover = 6, unavailable, unavailableInactive

    var isActive: Bool { self == .active || self == .pressed || self == .rollover }
}

/// The pieces DrawThemeX draws on their own.
public enum ThemePiece: Sendable {
    case windowHeader, windowListViewHeader, placard, editTextFrame, listBoxFrame, focusRect
    case primaryGroup, secondaryGroup, separator, modelessDialogFrame, genericWell(filled: Bool), tabPane, tickMark
    case menuBarBackground, menuSeparator, selectedMenuItem
}

public enum ThemeDrawing {

    // MARK: Colors

    private static func brush(_ brush: Int) -> RGBColor { (try? Theme.brushColor(brush)) ?? .black }

    private static func frame(_ state: ThemeDrawState) -> RGBColor { brush(state.isActive ? 27 : 28) }

    private static func face(_ state: ThemeDrawState) -> RGBColor {
        switch state {
        case .pressed: brush(31)
        case .active, .rollover: brush(29)
        default: brush(30)
        }
    }

    private static let highlight = RGBColor(red: 0x3838, green: 0x7575, blue: 0xD7D7)

    /// A shape outlined in the frame's color and filled with the face's.
    private static func framed(_ region: Region, _ state: ThemeDrawState, face: RGBColor? = nil) -> [ThemeFill] {
        guard !region.isEmpty else { return [] }
        return [ThemeFill(region, frame(state)), ThemeFill(region.insetBy(dh: 1, dv: 1), face ?? Self.face(state))]
    }

    /// The ring between a rectangle and the same rectangle moved out.
    private static func ring(_ rect: Rect, outset: Int16, width: Int16 = 1) -> Region {
        let outer = Region(rect: rect).insetBy(dh: -outset, dv: -outset)
        return outer.subtracting(outer.insetBy(dh: width, dv: width))
    }

    // MARK: Buttons

    /// DrawThemeButton: the button's shape, and for a check box or radio
    /// button only its mark. On, it is filled with the highlight.
    public static func button(_ button: ThemeButton, state: ThemeDrawState, isOn: Bool = false) -> [ThemeFill] {
        // A round button is its circle; its region also takes in its bounds.
        if let circle = button.circleRegion { return framed(circle, state) }
        guard let region = try? button.region() else {
            return framed(Region(rect: button.bounds), state)
        }
        // A mark's button draws the mark, not its text.
        let shape = region.subtracting(Region(rect: button.contentBounds))
        let drawn = shape.isEmpty ? region : shape
        var fills = framed(drawn, state)
        if isOn, state.isActive { fills.append(ThemeFill(drawn.insetBy(dh: 2, dv: 2), highlight)) }
        return fills
    }

    // MARK: Tracks

    /// DrawThemeTrack: the track, a progress bar's done part and a thumb.
    public static func track(_ track: ThemeTrack, state: ThemeDrawState) -> [ThemeFill] {
        // A bar whose arrows aren't its own has no parts, and fills its bounds.
        if track.kind == .scrollBar || track.kind == .scrollBarSmall, track.attributes.contains(.noScrollBarArrows) {
            return framed(Region(rect: track.bounds), state, face: brush(29))
        }
        var bounds = Region(rect: track.trackBounds)
        if case .scrollBar = track.kind {} else if case .scrollBarSmall = track.kind {} else {
            bounds = Region(rect: track.dragRect.isEmpty ? track.trackBounds : track.dragRect)
        }
        var fills = framed(bounds, state, face: brush(track.kind == .scrollBar || track.kind == .scrollBarSmall ? 29 : 32))
        if [.progressBar, .progressBarLarge, .relevanceBar].contains(track.kind), track.maximum > track.minimum {
            let drag = track.dragRect
            let horizontal = track.isHorizontal
            // In 64 bits: the length times the value needn't fit an Int, nor
            // the length an Int16.
            let length = horizontal ? Int64(drag.right) - Int64(drag.left) : Int64(drag.bottom) - Int64(drag.top)
            let done = length * (Int64(track.value) - Int64(track.minimum)) / (Int64(track.maximum) - Int64(track.minimum))
            let part = horizontal
                ? Rect(top: drag.top, left: drag.left, bottom: drag.bottom, right: Int16(clamping: Int64(drag.left) + done))
                : Rect(top: Int16(clamping: Int64(drag.bottom) - done), left: drag.left, bottom: drag.bottom, right: drag.right)
            fills.append(ThemeFill(part, state.isActive ? highlight : brush(28)))
        }
        let thumb = track.thumbRegion
        if !thumb.isEmpty { fills += framed(thumb, state, face: state.isActive ? brush(35) : brush(30)) }
        return fills
    }

    /// DrawThemeTrackTickMarks.
    public static func tickMarks(_ track: ThemeTrack, count: Int, state: ThemeDrawState) -> [ThemeFill] {
        track.tickMarks(count).map { ThemeFill($0, frame(state)) }
    }

    // MARK: Windows

    /// DrawThemeWindowFrame: the title bar and the frame around the content.
    /// Dialogs, alerts and sheets draw only their grow box.
    public static func window(_ window: ThemeWindow, state: ThemeDrawState) throws(MacError) -> [ThemeFill] {
        if [.dialog, .alert, .sheet].contains(window.type) {
            let grow = try window.region(.grow)
            return grow.isEmpty ? [] : [ThemeFill(grow, frame(state))]
        }
        let structure = try window.region(.structure)
        let content = try window.region(.content)
        var fills = [ThemeFill(structure.subtracting(content), frame(state))]
        let bar = try window.region(.titleBar)
        if !bar.isEmpty { fills.append(ThemeFill(bar.insetBy(dh: 1, dv: 1), face(state))) }
        for button in [ThemeWindowRegion.closeBox, .collapseBox, .zoomBox, .toolbarButton] {
            let region = try window.region(button)
            if !region.isEmpty { fills += framed(region, state) }
        }
        let grow = try window.region(.grow)
        if !grow.isEmpty { fills.append(ThemeFill(grow, frame(state))) }
        return fills
    }

    /// DrawThemeStandaloneGrowBox.
    public static func growBox(origin: Point, direction: UInt16, isSmall: Bool, state: ThemeDrawState) -> [ThemeFill] {
        let bounds = ThemeGrowBox.bounds(origin: origin, direction: direction, isSmall: isSmall)
        return [ThemeFill(ThemeBox(bounds).moved(0, 0, -1, -1).rect, frame(state))]
    }

    // MARK: Tabs and menus

    /// DrawThemeTab: the tab with its frame.
    public static func tab(bounds: Rect, direction: ThemeTabDirection, isFront: Bool, state: ThemeDrawState) -> [ThemeFill] {
        let box = ThemeBox(bounds)
        // A tab on a side is as wide as the title is tall.
        let shape: ThemeBox = switch direction {
        case .north: box.moved(0, -2, -1, 2)
        case .south: box.moved(1, -2, 0, 2)
        case .east: ThemeBox(box.top - 1, box.right - 27, box.bottom + 1, box.right + 2)
        case .west: ThemeBox(box.top - 1, box.left - 2, box.bottom + 1, box.left + 25)
        }
        return framed(Region(rect: shape.rect), state, face: isFront ? brush(35) : nil)
    }

    /// DrawThemeMenuItem: only a selected one draws, the menu's background
    /// being drawn already.
    public static func menuItem(_ item: Rect, isSelected: Bool) -> [ThemeFill] {
        isSelected ? [ThemeFill(item, highlight)] : []
    }

    /// DrawThemeMenuTitle: as a menu's item, two pixels further down.
    public static func menuTitle(_ title: Rect, isSelected: Bool) -> [ThemeFill] {
        menuItem(title.offsetBy(dh: 0, dv: 2), isSelected: isSelected)
    }

    // MARK: Pieces

    /// What each piece covers for a rectangle, and its fills.
    public static func piece(_ piece: ThemePiece, in rect: Rect, state: ThemeDrawState) -> [ThemeFill] {
        let box = ThemeBox(rect)
        switch piece {
        case .windowHeader, .windowListViewHeader, .placard, .tabPane:
            return framed(Region(rect: rect), state)
        case .menuBarBackground:
            return [ThemeFill(rect, brush(33)), ThemeFill(box.moved(box.height - 1, 0, 0, 0).rect, brush(28))]
        case .editTextFrame, .listBoxFrame:
            return [ThemeFill(ring(rect, outset: 1), frame(state))]
        case .focusRect:
            return [ThemeFill(ring(rect, outset: 4, width: 3), highlight)]
        case .primaryGroup:
            return [ThemeFill(ring(ThemeBox(rect).moved(1, 1, -2, -1).rect, outset: 1), frame(state))]
        case .secondaryGroup:
            return framed(Region(rect: box.moved(0, 0, -1, 0).rect), state, face: brush(36))
        case .separator:
            // A line across the middle of whichever way the rectangle is
            // longer.
            if box.width >= box.height {
                let y = (box.top + box.bottom) / 2
                return [ThemeFill(ThemeBox(y, box.left, y + 1, box.right).rect, frame(state))]
            }
            let x = (box.left + box.right) / 2
            return [ThemeFill(ThemeBox(box.top, x, box.bottom, x + 1).rect, frame(state))]
        case .modelessDialogFrame:
            return [ThemeFill(ThemeBox(box.top - 22, box.left - 4, box.top, box.right + 4).rect, face(state))]
        case .genericWell(let filled):
            let outer = Region(rect: box.outset(3).rect)
            return filled ? framed(outer, state, face: brush(29)) : [ThemeFill(outer.subtracting(Region(rect: rect)), frame(state))]
        case .tickMark:
            return [ThemeFill(ThemeBox(box.bottom - 1, box.left, box.bottom, box.left + 4).rect, frame(state))]
        case .menuSeparator:
            let y = (box.top + box.bottom) / 2 - 1
            return [ThemeFill(ThemeBox(y, box.left + 1, y + 1, box.right - 1).rect, brush(28))]
        case .selectedMenuItem:
            return [ThemeFill(rect, highlight)]
        }
    }

    /// DrawThemeFocusRegion: a ring around the region.
    public static func focusRegion(_ region: Region) -> [ThemeFill] {
        let outer = region.insetBy(dh: -4, dv: -4)
        return [ThemeFill(outer.subtracting(outer.insetBy(dh: 3, dv: 3)), highlight)]
    }

    /// DrawThemePopupArrow: a triangle 3, 5, 7 or 9 pixels across by its
    /// size, pointing left, down, right or up by its orientation, from the
    /// rectangle's top left.
    public static func popupArrow(in rect: Rect, orientation: UInt16, size: UInt16, state: ThemeDrawState) -> [ThemeFill] {
        let index = Int(min(size, 3))
        let base = [3, 5, 7, 9][index], depth = [3, 4, 5, 7][index]
        let box = ThemeBox(rect)
        var region = Region()
        for row in 0 ..< depth {
            // Down the triangle from its wide side; up and left are flipped.
            let width = max(1, base - 2 * row)
            let inset = (base - width) / 2
            let along = orientation == 0 || orientation == 3 ? depth - 1 - row : row
            let piece = orientation == 0 || orientation == 2
                ? ThemeBox(box.top + inset, box.left + along, box.top + inset + width, box.left + along + 1)
                : ThemeBox(box.top + along, box.left + inset, box.top + along + 1, box.left + inset + width)
            region = region.union(Region(rect: piece.rect))
        }
        return [ThemeFill(region, state.isActive ? brush(20) : brush(22))]
    }

    /// DrawThemeChasingArrows: a ring of arrows 32 pixels across.
    public static func chasingArrows(in rect: Rect, index: UInt32, state: ThemeDrawState) -> [ThemeFill] {
        let box = ThemeBox(rect.top, rect.left, rect.top &+ 32, rect.left &+ 32)
        let ring = Region(box: box, steps: [ThemeStep(0, 11), ThemeStep(2, 7), ThemeStep(4, 4), ThemeStep(7, 2), ThemeStep(11, 0),
                                                      ThemeStep(21, 2), ThemeStep(25, 4), ThemeStep(28, 7), ThemeStep(30, 11)])
        let hole = Region(rect: box.outset(-8).rect)
        return [ThemeFill(ring.subtracting(hole), frame(state))]
    }
}

extension ThemeBox {
    init(_ top: Int16, _ left: Int16, _ bottom: Int16, _ right: Int16) {
        self.init(Int(top), Int(left), Int(bottom), Int(right))
    }
}

public extension Port {

    /// Fills each area with its color, whatever the port's pen and colors.
    func draw(_ fills: [ThemeFill]) {
        for fill in fills {
            let saved = foreColor
            foreColor = fill.color
            draw(fill.region, pattern: .black, mode: .patCopy)
            foreColor = saved
        }
    }
}
