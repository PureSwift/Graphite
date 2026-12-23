// Where windows go: kept on a screen (ConstrainWindowToScreen and
// HIWindowConstrain), sheets over their parents (ShowSheetWindow) and
// drawers beside them (OpenDrawer).

import GraphiteCore

/// ConstrainWindowToScreen's options.
public struct WindowConstraintOptions: OptionSet, Hashable, Sendable {
    public let rawValue: UInt32
    public init(rawValue: UInt32) { self.rawValue = rawValue }

    /// The window may shrink to fit.
    public static let mayResize = WindowConstraintOptions(rawValue: 1 << 0)
    /// The window moves even if it can't fit; its top left stays on the
    /// screen.
    public static let moveRegardlessOfFit = WindowConstraintOptions(rawValue: 1 << 1)
    /// A region partly on the screen is left where it is.
    public static let allowPartial = WindowConstraintOptions(rawValue: 1 << 2)
    /// The new bounds are worked out but the window stays.
    public static let calculateOnly = WindowConstraintOptions(rawValue: 1 << 3)
    /// The move is meant to slide; it happens at once here.
    public static let useTransition = WindowConstraintOptions(rawValue: 1 << 4)
    /// The window moves only as far as it takes to show a minimum of it.
    public static let moveMinimum = WindowConstraintOptions(rawValue: 1 << 6)
    /// The region is taken to be at bounds the caller gives.
    public static let useSpecifiedBounds = WindowConstraintOptions(rawValue: 1 << 8)

    /// kWindowConstrainStandardOptions.
    public static let standard: WindowConstraintOptions = .moveRegardlessOfFit
}

public enum WindowConstraint {

    /// A rectangle kept within a screen rectangle, as the options say. With
    /// `moveMinimum`, it moves just far enough for `minimumVisible` (width
    /// in h, height in v) of it to be on the screen.
    public static func fit(_ rect: Rect, within screen: Rect, options: WindowConstraintOptions = .standard,
                           minimumVisible: Point = Point(v: 1, h: 1)) -> Rect {
        guard !screen.isEmpty else { return rect }
        if options.contains(.allowPartial), rect.intersects(screen) { return rect }
        var top = Int(rect.top), left = Int(rect.left), height = Int(rect.height), width = Int(rect.width)
        if options.contains(.mayResize) {
            width = min(width, Int(screen.width))
            height = min(height, Int(screen.height))
        }
        let fits = width <= Int(screen.width) && height <= Int(screen.height)
        guard fits || options.contains(.moveRegardlessOfFit) || options.contains(.moveMinimum) else { return rect }
        func moved(_ start: Int, _ length: Int, _ low: Int, _ high: Int, _ minimum: Int) -> Int {
            if options.contains(.moveMinimum) {
                let shown = max(1, min(minimum, length))
                if start + length < low + shown { return low + shown - length }
                if start > high - shown { return high - shown }
                return start
            }
            var position = start
            if position + length > high { position = high - length }
            if position < low { position = low }
            return position
        }
        left = moved(left, width, Int(screen.left), Int(screen.right), Int(minimumVisible.h))
        top = moved(top, height, Int(screen.top), Int(screen.bottom), Int(minimumVisible.v))
        return Rect(top: Int16(clamping: top), left: Int16(clamping: left),
                    bottom: Int16(clamping: top + height), right: Int16(clamping: left + width))
    }
}

/// The edges of a window a drawer opens from.
public struct WindowEdges: OptionSet, Hashable, Sendable {
    public let rawValue: UInt32
    public init(rawValue: UInt32) { self.rawValue = rawValue }

    public static let top = WindowEdges(rawValue: 1 << 0)
    public static let left = WindowEdges(rawValue: 1 << 1)
    public static let bottom = WindowEdges(rawValue: 1 << 2)
    public static let right = WindowEdges(rawValue: 1 << 3)
}

extension Window {

    /// The bounds of a region that constraining starts from: the
    /// structure, the content, or the bounds of any other region.
    private func constraintBounds(of region: WindowRegion) -> Rect {
        switch region {
        case .structure: return structureBounds
        case .content, .globalPort: return uncollapsedContentBounds
        default: return self.region(region).bounds
        }
    }

    /// ConstrainWindowToScreen: the window moved, and shrunk if the options
    /// allow, so that a region of it is within a screen rectangle. Answers
    /// the structure's new bounds; with `calculateOnly` the window stays.
    /// `specified` stands for the region's bounds with
    /// `useSpecifiedBounds`.
    @discardableResult
    public func constrain(_ region: WindowRegion, within screen: Rect, options: WindowConstraintOptions = .standard,
                          minimumVisible: Point = Point(v: 1, h: 1), specified: Rect? = nil) -> Rect {
        let current = constraintBounds(of: region)
        let start = options.contains(.useSpecifiedBounds) ? specified ?? current : current
        let fitted = WindowConstraint.fit(start, within: screen, options: options, minimumVisible: minimumVisible)
        let structure = structureBounds
        let dh = Int(fitted.left) - Int(current.left), dv = Int(fitted.top) - Int(current.top)
        let dwidth = Int(fitted.width) - Int(current.width), dheight = Int(fitted.height) - Int(current.height)
        let left = Int(structure.left) + dh, top = Int(structure.top) + dv
        let result = Rect(top: Int16(clamping: top), left: Int16(clamping: left),
                          bottom: Int16(clamping: top + Int(structure.height) + dheight),
                          right: Int16(clamping: left + Int(structure.width) + dwidth))
        if !options.contains(.calculateOnly), result != structure {
            try? setBounds(result, region: .structure)
        }
        return result
    }

    /// ShowSheetWindow's place for this window over a parent: centered on
    /// the parent's content, its structure's top at the content's top.
    /// Answers the structure's bounds.
    public func sheetBounds(over parent: Window) -> Rect {
        let structure = structureBounds, content = parent.uncollapsedContentBounds
        let left = (Int(content.left) + Int(content.right) - Int(structure.width)) / 2
        return Rect(top: content.top, left: Int16(clamping: left),
                    bottom: Int16(clamping: Int(content.top) + Int(structure.height)),
                    right: Int16(clamping: left + Int(structure.width)))
    }

    /// OpenDrawer's place for this window beside a parent: out of an edge
    /// of the parent's structure, as deep as this window already is, along
    /// the parent's content less the offsets from the edge's two ends. No
    /// edge chooses the left if the drawer fits there on the screen, else
    /// the right. nil when the offsets leave no room.
    public func drawerBounds(beside parent: Window, edge: WindowEdges = [], leading: Int16 = 0, trailing: Int16 = 0,
                             screen: Rect) -> (structure: Rect, edge: WindowEdges)? {
        let frame = parent.structureBounds, content = parent.uncollapsedContentBounds, own = structureBounds
        var chosen = edge.intersection([.top, .left, .bottom, .right])
        if chosen.isEmpty {
            chosen = Int(frame.left) - Int(own.width) >= Int(screen.left) ? .left : .right
        }
        let bounds: Rect
        if chosen.contains(.left) || chosen.contains(.right) {
            let left = chosen.contains(.left) ? Int(frame.left) - Int(own.width) : Int(frame.right)
            bounds = Rect(top: Int16(clamping: Int(content.top) + Int(leading)), left: Int16(clamping: left),
                          bottom: Int16(clamping: Int(content.bottom) - Int(trailing)),
                          right: Int16(clamping: left + Int(own.width)))
            chosen = chosen.contains(.left) ? .left : .right
        } else {
            let top = chosen.contains(.top) ? Int(frame.top) - Int(own.height) : Int(frame.bottom)
            bounds = Rect(top: Int16(clamping: top), left: Int16(clamping: Int(content.left) + Int(leading)),
                          bottom: Int16(clamping: top + Int(own.height)),
                          right: Int16(clamping: Int(content.right) - Int(trailing)))
            chosen = chosen.contains(.top) ? .top : .bottom
        }
        guard !bounds.isEmpty else { return nil }
        return (bounds, chosen)
    }

    /// ZoomWindowIdeal's standard state: the content at an ideal size
    /// (width in h, height in v), no larger than the screen the window is
    /// on allows with its frame, at the content's top left, moved as far
    /// as it takes for the structure to be on that screen.
    public func idealStandardState(contentSize ideal: Point) -> Rect {
        let content = uncollapsedContentBounds
        let structure = definition.structureBounds(around: content, of: kind, for: self)
        let screen = manager?.desktopBounds(of: self) ?? structure
        let frameWidth = Int(structure.width) - Int(content.width), frameHeight = Int(structure.height) - Int(content.height)
        let width = max(1, min(Int(ideal.h), Int(screen.width) - frameWidth))
        let height = max(1, min(Int(ideal.v), Int(screen.height) - frameHeight))
        let sized = Rect(top: content.top, left: content.left,
                         bottom: Int16(clamping: Int(content.top) + height), right: Int16(clamping: Int(content.left) + width))
        let around = definition.structureBounds(around: sized, of: kind, for: self)
        let fitted = WindowConstraint.fit(around, within: screen)
        return sized.offsetBy(dh: fitted.left &- around.left, dv: fitted.top &- around.top)
    }
}
