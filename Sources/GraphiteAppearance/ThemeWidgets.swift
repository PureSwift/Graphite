// The Appearance Manager's last drawing calls: a title bar's widgets, the
// square where a window can't grow, a menu's background, and the brush a
// piece's background is erased with.

import GraphiteCore

/// ThemeTitleBarWidget.
public enum ThemeTitleBarWidget: UInt16, Sendable {
    case closeBox = 0, zoomBox, collapseBox
    /// kThemeWidgetDirtyCloseBox: the close box of a window with unsaved
    /// changes, drawn as the close box.
    case dirtyCloseBox = 6

    /// The frame region it is drawn in.
    var region: ThemeWindowRegion {
        switch self {
        case .closeBox, .dirtyCloseBox: .closeBox
        case .zoomBox: .zoomBox
        case .collapseBox: .collapseBox
        }
    }
}

/// ThemeBackgroundKind.
public enum ThemeBackgroundKind: UInt32, Sendable {
    case tabPane = 1, placard, windowHeader, listViewWindowHeader, secondaryGroupBox

    /// The brush ApplyThemeBackground sets for it: the face of the piece it
    /// is, as that piece draws itself.
    public func brush(isActive: Bool) -> Int {
        switch self {
        case .tabPane: isActive ? 1 : 2
        case .placard, .windowHeader, .listViewWindowHeader: isActive ? 29 : 30
        case .secondaryGroupBox: 36
        }
    }
}

public extension ThemeDrawing {

    /// DrawThemeTitleBarWidget: the frame's drawing where the widget is.
    static func titleBarWidget(_ widget: ThemeTitleBarWidget, of window: ThemeWindow,
                               state: ThemeDrawState) throws(MacError) -> [ThemeFill] {
        let area = try window.region(widget.region)
        return try ThemeDrawing.window(window, state: state).compactMap { fill in
            let part = fill.region.intersection(area)
            return part.isEmpty ? nil : ThemeFill(part, fill.color)
        }
    }

    /// DrawThemeStandaloneNoGrowBox: the grow box's square in the face's
    /// color, without its frame.
    static func noGrowBox(origin: Point, direction: UInt16, isSmall: Bool) -> [ThemeFill] {
        let face = (try? Theme.brushColor(29)) ?? .white
        return [ThemeFill(ThemeGrowBox.bounds(origin: origin, direction: direction, isSmall: isSmall), face)]
    }

    /// DrawThemeMenuBackground: the menu's background region, in white.
    static func menuBackground(bounds: Rect, type: UInt16) throws(MacError) -> [ThemeFill] {
        [ThemeFill(try ThemeMenu.backgroundRegion(bounds: bounds, type: type), .white)]
    }
}
