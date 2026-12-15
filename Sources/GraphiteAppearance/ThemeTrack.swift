// The theme's tracks: scroll bars, sliders and progress bars, where their
// parts are and the values their thumbs stand for, as Mac OS X 10.5.8
// answered (ReferenceTests/Carbon/Appearance-macos-10.5.8-ppc.txt).
//
// Not captured: how a scroll bar's thumb shrinks in a very short track, and
// a slider wider than its thumb.

import GraphiteCore
import Graphite2D

/// ThemeTrackKind, the ones 10.5.8 draws: it refuses the mini scroll bar and
/// the mini progress bars.
public enum ThemeTrackKind: UInt16, CaseIterable, Sendable {
    case scrollBar = 0, scrollBarSmall, slider, progressBar, indeterminateBar, relevanceBar
    case sliderSmall = 6, progressBarLarge, indeterminateBarLarge
    case sliderMini = 10
}

/// ThemeTrackAttributes.
public struct ThemeTrackAttributes: OptionSet, Hashable, Sendable {
    public var rawValue: UInt16
    public init(rawValue: UInt16) { self.rawValue = rawValue }

    public static let horizontal = ThemeTrackAttributes(rawValue: 1 << 0)
    public static let rightToLeft = ThemeTrackAttributes(rawValue: 1 << 1)
    public static let showThumb = ThemeTrackAttributes(rawValue: 1 << 2)
    /// The capture's 1 << 4: a bar whose arrows aren't its own, for which
    /// every rectangle is empty.
    public static let noScrollBarArrows = ThemeTrackAttributes(rawValue: 1 << 4)
}

/// ThemeThumbDirection: which side of a slider the thumb points at.
public enum ThemeThumbDirection: UInt8, Sendable {
    case plain, upward, downward
}

/// A part of a track, by its control part code.
public enum ThemeTrackPart: Int16, Sendable {
    case upArrow = 20, downArrow, pageUp, pageDown
    case thumb = 129
}

public struct ThemeTrack: Hashable, Sendable {

    public var kind: ThemeTrackKind
    public var bounds: Rect
    public var minimum: Int32
    public var maximum: Int32
    public var value: Int32
    public var attributes: ThemeTrackAttributes
    /// A scroll bar's: how much of the range shows at once.
    public var viewSize: Int32
    /// A slider's.
    public var thumbDirection: ThemeThumbDirection

    public init(kind: ThemeTrackKind, bounds: Rect, minimum: Int32 = 0, maximum: Int32 = 0, value: Int32 = 0,
                attributes: ThemeTrackAttributes = [], viewSize: Int32 = 0, thumbDirection: ThemeThumbDirection = .plain) {
        self.kind = kind
        self.bounds = bounds
        self.minimum = minimum
        self.maximum = maximum
        self.value = value
        self.attributes = attributes
        self.viewSize = viewSize
        self.thumbDirection = thumbDirection
    }

    public var isHorizontal: Bool { attributes.contains(.horizontal) }
    private var isReversed: Bool { attributes.contains(.rightToLeft) }
    private var isScrollBar: Bool { kind == .scrollBar || kind == .scrollBarSmall }

    /// Along a horizontal track is across the screen: boxes here run down,
    /// so a horizontal track's are turned on their sides.
    private var box: ThemeBox { isHorizontal ? ThemeBox(bounds).transposed : ThemeBox(bounds) }
    private func turned(_ box: ThemeBox) -> Rect { (isHorizontal ? box.transposed : box).rect }

    // MARK: Sliders

    /// A slider's measures, from its bounds' start, near side and far side.
    private struct Slider {
        /// What the slider covers, past its bounds; its far side is from the
        /// near one.
        var start: Int
        var near: Int
        var end: Int
        var far: Int
        /// The track the thumb slides in, across.
        var track: (near: Int, far: Int)
        /// The thumb: along, then across. It starts `lead` into its place.
        var thumbLength: Int
        var thumbNear: Int
        var thumbFar: Int
        var lead = 0
        var steps: [ThemeStep]
        /// How much of the thumb's ends don't answer the mouse.
        var dead: (start: Int, end: Int)
        /// Tick marks, across, and how far in from the ends they start.
        var ticks: (near: Int, far: Int, start: Int, end: Int)
    }

    // A thumb's rows across the screen, for a horizontal slider or a
    // vertical one's plain thumb, and a vertical one's pointing to a side.
    private static let round = [0: 7, 1: 5, 2: 3, 3: 2, 4: 1, 7: 0, 14: 1, 17: 2, 18: 3, 19: 5, 20: 7].sorted { $0.key < $1.key }.map { ThemeStep($0.key, $0.value) }
    private static let roundSmall = [0: 5, 1: 3, 2: 2, 3: 1, 5: 0, 9: 1, 13: 2, 14: 5].sorted { $0.key < $1.key }.map { ThemeStep($0.key, $0.value) }
    private static let roundMini = [0: 2, 1: 1, 2: 0, 10: 1, 11: 2].sorted { $0.key < $1.key }.map { ThemeStep($0.key, $0.value) }

    /// Steps given as (row, left, right).
    private static func steps(_ rows: (Int, Int, Int)...) -> [ThemeStep] { rows.map { ThemeStep($0.0, $0.1, $0.2) } }

    private var slider: Slider? {
        let across = box.width
        switch (kind, thumbDirection, isHorizontal) {
        case (.slider, .plain, true):
            return Slider(start: -2, near: 0, end: 2, far: 21, track: (6, 13), thumbLength: 21, thumbNear: 0, thumbFar: 21,
                          steps: Self.round, dead: (3, 3), ticks: (across + 3, across + 7, 10, 10))
        case (.slider, .upward, true):
            return Slider(start: -2, near: -4, end: 2, far: 22, track: (10, 17), thumbLength: 19, thumbNear: 0, thumbFar: 22,
                          steps: Self.steps((0, 7, 7), (1, 6, 6), (2, 5, 5), (3, 4, 4), (4, 3, 3), (5, 2, 2), (6, 1, 1), (7, 0, 0), (21, 1, 1)),
                          dead: (2, 2), ticks: (-4, 0, 9, 9))
        case (.slider, .downward, true):
            return Slider(start: -2, near: 0, end: 2, far: 25, track: (4, 11), thumbLength: 19, thumbNear: 0, thumbFar: 22,
                          steps: Self.steps((0, 1, 1), (1, 0, 0), (15, 1, 1), (16, 2, 2), (17, 3, 3), (18, 4, 4), (19, 5, 5), (20, 6, 6), (21, 7, 7)),
                          dead: (2, 2), ticks: (across - 1, across + 3, 9, 9))
        case (.slider, .plain, false):
            return Slider(start: -2, near: -1, end: 3, far: 20, track: (6, 13), thumbLength: 21, thumbNear: -1, thumbFar: 20,
                          steps: Self.round, dead: (2, 3), ticks: (across + 1, across + 5, 10, 10))
        case (.slider, .upward, false):
            return Slider(start: -2, near: -5, end: 3, far: 21, track: (9, 16), thumbLength: 20, thumbNear: -1, thumbFar: 21,
                          steps: Self.steps((0, 9, 3), (1, 7, 1), (2, 6, 0), (3, 5, 0), (4, 4, 0), (5, 3, 0), (6, 2, 0), (7, 1, 0), (8, 0, 0),
                                            (13, 1, 0), (14, 2, 0), (15, 3, 0), (16, 4, 0), (17, 5, 0), (18, 6, 0), (19, 7, 1)),
                          dead: (2, 2), ticks: (-3, 1, 9, 10))
        case (.slider, .downward, false):
            return Slider(start: -2, near: -1, end: 3, far: 25, track: (4, 11), thumbLength: 20, thumbNear: -1, thumbFar: 21,
                          steps: Self.steps((0, 3, 9), (1, 1, 7), (2, 0, 6), (3, 0, 5), (4, 0, 4), (5, 0, 3), (6, 0, 2), (7, 0, 1), (8, 0, 0),
                                            (13, 0, 1), (14, 0, 2), (15, 0, 3), (16, 0, 4), (17, 0, 5), (18, 0, 6), (19, 1, 7)),
                          dead: (2, 2), ticks: (across - 1, across + 3, 9, 10))
        case (.sliderSmall, .plain, true):
            return Slider(start: -1, near: -2, end: 1, far: 14, track: (4, 9), thumbLength: 15, thumbNear: -1, thumbFar: 14,
                          steps: Self.roundSmall, dead: (2, 2), ticks: (across + 1, across + 4, 7, 7))
        case (.sliderSmall, .upward, true):
            return Slider(start: -1, near: -2, end: 1, far: 17, track: (8, 13), thumbLength: 13, thumbNear: 1, thumbFar: 16,
                          steps: Self.steps((0, 5, 5), (1, 4, 4), (2, 3, 3), (3, 2, 2), (4, 1, 1), (5, 0, 0)),
                          dead: (1, 1), ticks: (-2, 1, 6, 6))
        case (.sliderSmall, .downward, true):
            return Slider(start: -1, near: 0, end: 1, far: 17, track: (2, 7), thumbLength: 13, thumbNear: 0, thumbFar: 14,
                          steps: Self.steps((0, 0, 0), (10, 1, 1), (11, 2, 2), (12, 3, 3), (13, 4, 4)),
                          dead: (1, 1), ticks: (across - 1, across + 2, 6, 6))
        case (.sliderSmall, .plain, false):
            return Slider(start: -1, near: -1, end: 2, far: 14, track: (4, 9), thumbLength: 15, thumbNear: -1, thumbFar: 14,
                          steps: Self.roundSmall, dead: (1, 2), ticks: (across + 1, across + 4, 6, 8))
        case (.sliderSmall, .upward, false):
            return Slider(start: -1, near: -4, end: 2, far: 14, track: (6, 11), thumbLength: 14, thumbNear: -1, thumbFar: 14,
                          steps: Self.steps((0, 6, 0), (1, 4, 0), (2, 3, 0), (3, 2, 0), (4, 1, 0), (5, 0, 0), (8, 1, 0), (9, 2, 0), (10, 3, 0), (11, 4, 0), (12, 5, 0), (13, 7, 1)),
                          dead: (0, 2), ticks: (-2, 1, 5, 8))
        case (.sliderSmall, .downward, false):
            return Slider(start: -1, near: 0, end: 2, far: 19, track: (4, 9), thumbLength: 14, thumbNear: 0, thumbFar: 15,
                          steps: Self.steps((0, 0, 4), (1, 0, 3), (2, 0, 2), (3, 0, 1), (4, 0, 0), (9, 0, 1), (10, 0, 2), (11, 0, 3), (12, 0, 4), (13, 0, 14)),
                          dead: (0, 2), ticks: (across - 1, across + 2, 5, 8))
        case (.sliderMini, .plain, _):
            return Slider(start: 0, near: 0, end: 0, far: 12, track: (4, 8), thumbLength: 12, thumbNear: 0, thumbFar: 12,
                          steps: Self.roundMini, dead: (1, 1), ticks: (across + 1, across + 4, 6, 6))
        case (.sliderMini, .upward, _):
            return Slider(start: 0, near: -5, end: 0, far: 12, track: (6, 10), thumbLength: 11, thumbNear: 1, thumbFar: 12,
                          steps: Self.steps((0, 4, 4), (1, 3, 3), (2, 2, 2), (3, 1, 1), (4, 0, 0), (10, 1, 1)),
                          dead: (1, 1), ticks: (-3, 0, 5, 5))
        case (.sliderMini, .downward, _):
            return Slider(start: -1, near: 0, end: 1, far: 17, track: (2, 6), thumbLength: 11, thumbNear: 0, thumbFar: 11, lead: 1,
                          steps: Self.steps((0, 0, 0), (8, 2, 2), (9, 3, 3), (10, 4, 4)),
                          dead: (1, 1), ticks: (across, across + 3, 5, 5))
        default: return nil
        }
    }

    // MARK: Scroll bars

    /// A scroll bar's measures: both arrows at its end, and the thumb.
    private struct ScrollBar {
        /// Where each arrow starts, from the end.
        var upArrow: Int
        var downArrow: Int
        /// How far the thumb stays from the start and the end.
        var lead: Int
        var tail: Int
        var minimumThumb: Int
        /// How much of the thumb's ends don't answer the mouse.
        var dead: Int
    }

    private var scrollBar: ScrollBar {
        kind == .scrollBarSmall
            ? ScrollBar(upArrow: 34, downArrow: 13, lead: 4, tail: isHorizontal ? 24 : 23, minimumThumb: 20, dead: 2)
            : ScrollBar(upArrow: 44, downArrow: isHorizontal ? 17 : 16, lead: 4, tail: 30, minimumThumb: 26, dead: 3)
    }

    /// A scroll bar's thumb in its box: round at the ends.
    private func scrollThumb(_ place: ThemeBox) -> Region {
        // Rows along the bar and how far in the sides are; from the end they
        // are the same or one row longer.
        let steps: [ThemeStep] = kind == .scrollBarSmall
            ? [.init(0, 4), .init(1, 2, 1), .init(2, 1, 0), .init(3, 0), .init(-3, 1, 0), .init(-2, 2, 1), .init(-1, 4)]
            : [.init(0, 5, 4), .init(1, 3, 2), .init(2, 1, 0), .init(4, 0), .init(-4, 1, 0), .init(-2, 3, 2), .init(-1, 5, 4)]
        return Region(box: place, steps: steps)
    }

    // MARK: Bounds

    /// GetThemeTrackBounds: what the track covers, its thumb included.
    public var trackBounds: Rect {
        if let slider {
            return turned(ThemeBox(box.top + slider.start, box.left + slider.near, box.bottom + slider.end, box.left + slider.far))
        }
        if isScrollBar {
            guard !attributes.contains(.noScrollBarArrows) else { return .zero }
            return turned(ThemeBox(min(box.top, box.bottom - scrollBar.upArrow), box.left, box.bottom, box.right))
        }
        let bounds = ThemeBox(bounds)
        switch kind {
        case .progressBar, .indeterminateBar: return (isHorizontal ? bounds.moved(1, 0, 1, 0) : bounds.moved(0, 1, 0, 1)).rect
        case .progressBarLarge, .indeterminateBarLarge:
            return (isHorizontal ? bounds.moved(1, -1, 5, 1) : bounds.moved(-1, 1, 1, 5)).rect
        default: return self.bounds
        }
    }

    /// GetThemeTrackDragRect: what the thumb moves in.
    public var dragRect: Rect { track.map(turned) ?? .zero }

    /// The drag rectangle, running down.
    private var track: ThemeBox? {
        if let slider {
            return ThemeBox(box.top + slider.start, box.left + slider.track.near, box.bottom + slider.end, box.left + slider.track.far)
        }
        if isScrollBar {
            guard !attributes.contains(.noScrollBarArrows) else { return nil }
            return ThemeBox(box.top + scrollBar.lead, box.left, box.bottom - scrollBar.tail, box.right)
        }
        switch kind {
        case .progressBar: return ThemeBox(box.top + 1, box.left + 1, box.bottom - 1, box.right - 1)
        case .progressBarLarge: return ThemeBox(box.top + 1, box.left + 1, box.bottom - 1, box.right + 1)
        case .relevanceBar: return box
        default: return nil
        }
    }

    // MARK: The thumb

    private var range: Int64 { max(Int64(maximum) - Int64(minimum), 0) }

    /// How long the thumb is, along the track: a scroll bar's in proportion
    /// to what shows, and zero for a progress bar.
    private var thumbLength: Int {
        if let slider { return slider.thumbLength }
        guard isScrollBar, let track else { return 0 }
        let whole = range + Int64(max(viewSize, 0))
        guard viewSize > 0, whole > 0 else { return scrollBar.minimumThumb }
        // Rounded up.
        let length = (Int64(track.height) * Int64(viewSize) + whole - 1) / whole
        return max(Int(length), scrollBar.minimumThumb)
    }

    /// How far the thumb can move.
    private var travel: Int { max((track?.height ?? 0) - thumbLength, 0) }

    /// How far the thumb is along its track, halves rounded up.
    private var thumbPosition: Int {
        guard range > 0 else { return 0 }
        let place = min(max(Int64(value) - Int64(minimum), 0), range)
        let distance = isReversed ? range - place : place
        return Int((Int64(travel) * distance * 2 + range) / (range * 2))
    }

    /// The thumb's box, running down; nil without one.
    private var thumb: ThemeBox? {
        guard attributes.contains(.showThumb), let track, track.height >= thumbLength else { return nil }
        if let slider {
            let top = track.top + thumbPosition + slider.lead
            return ThemeBox(top, box.left + slider.thumbNear, top + slider.thumbLength, box.left + slider.thumbFar)
        }
        guard isScrollBar, range > 0 else { return nil }
        let top = track.top + thumbPosition
        return ThemeBox(top, box.left, top + thumbLength, box.right)
    }

    /// GetThemeTrackThumbRgn: empty without a thumb.
    public var thumbRegion: Region {
        guard let thumb else { return Region() }
        guard let slider else {
            let region = scrollThumb(thumb)
            return isHorizontal ? region.transposed : region
        }
        // A slider's rows are the screen's whichever way it lies.
        return Region(box: ThemeBox(turned(thumb)), steps: slider.steps)
    }

    /// GetThemeTrackThumbPositionFromOffset: where the thumb would be, moved
    /// so far down, or across for a horizontal track.
    public func thumbPosition(offsetBy offset: Point) -> Int32 {
        let moved = thumbPosition + Int(isHorizontal ? offset.h : offset.v)
        return Int32(min(max(moved, 0), travel))
    }

    /// GetThemeTrackThumbPositionFromRegion: where a thumb that has been
    /// dragged is.
    public func thumbPosition(of region: Region) -> Int32 {
        guard let track else { return 0 }
        let bounds = ThemeBox(region.bounds)
        return Int32(min(max((isHorizontal ? bounds.left : bounds.top) - track.top, 0), max(track.height, 0)))
    }

    /// GetThemeTrackLiveValue: the value for a thumb's position. The Mac
    /// divides by one less than the thumb's travel, so the last two
    /// positions are both the end.
    public func liveValue(at position: Int32) -> Int32 {
        guard travel > 1 else { return value }
        let place = Double(min(max(Int(position), 0), travel - 1)) / Double(travel - 1) * Double(range)
        let distance = isReversed ? Double(range) - place : place
        return Int32(clamping: Int64(minimum) + Int64((distance + 0.5).rounded(.down)))
    }

    // MARK: Parts

    /// HIThemeGetTrackParts: a scroll bar's five. The others have none, and
    /// the call answers paramErr.
    public var parts: [ThemeTrackPart]? { isScrollBar ? [.pageUp, .thumb, .pageDown, .upArrow, .downArrow] : nil }

    /// HIThemeGetTrackPartBounds. The pages are before and after the thumb
    /// on the screen, whichever way the track runs.
    public func bounds(of part: ThemeTrackPart) -> Rect {
        guard isScrollBar, !attributes.contains(.noScrollBarArrows) else { return .zero }
        let up = box.bottom - scrollBar.upArrow, down = box.bottom - scrollBar.downArrow
        switch part {
        case .upArrow: return turned(ThemeBox(up, box.left, down, box.right))
        case .downArrow: return turned(ThemeBox(down, box.left, box.bottom, box.right))
        default: break
        }
        guard let track, let thumb else { return .zero }
        switch part {
        case .pageUp: return turned(ThemeBox(track.top, box.left, thumb.top, box.right))
        case .pageDown: return turned(ThemeBox(thumb.bottom, box.left, track.bottom, box.right))
        default: return turned(thumb)
        }
    }

    /// HitTestThemeTrack: the part under a point, never an arrow. The thumb
    /// answers a little in from its ends, and nothing answers there.
    public func part(at point: Point) -> ThemeTrackPart? {
        guard let thumb, let track else { return nil }
        let along = Int(isHorizontal ? point.h : point.v), across = Int(isHorizontal ? point.v : point.h)
        let dead = slider?.dead ?? (scrollBar.dead, scrollBar.dead)
        if along >= thumb.top, along < thumb.bottom {
            let answers = along >= thumb.top + dead.0 && along < thumb.bottom - dead.1 && across >= thumb.left && across < thumb.right
            return answers ? .thumb : nil
        }
        // A slider's page parts end with its own bounds.
        let start = slider == nil ? track.top : box.top, end = slider == nil ? track.bottom : box.bottom
        guard along >= start, along < end, across >= track.left, across < track.right else { return nil }
        return (along < thumb.top) != isReversed ? .pageUp : .pageDown
    }

    // MARK: Tick marks

    /// Where DrawThemeTrackTickMarks puts so many marks, one pixel wide: from
    /// the thumb's middle at one end to its middle at the other.
    public func tickMarks(_ count: Int) -> [Rect] {
        guard let slider, count > 1 else { return [] }
        let first = box.top + slider.ticks.start, last = box.bottom - slider.ticks.end - 1
        return (0 ..< count).map { index in
            let place = first + (last - first) * index / (count - 1)
            return turned(ThemeBox(place, box.left + slider.ticks.near, place + 1, box.left + slider.ticks.far))
        }
    }
}

/// A scroll bar's arrows on their own.
public enum ThemeScrollBarArrows {

    /// GetThemeScrollBarTrackRect: the whole bar, its arrows being part of
    /// its track.
    public static func trackRect(bounds: Rect) -> Rect { bounds }

    /// HitTestThemeScrollBarArrows: the arrow under a point, the nearer one
    /// starting lower than it is drawn. With nothing to scroll, neither.
    public static func part(at point: Point, bounds: Rect, isHorizontal: Bool, hasNothingToScroll: Bool = false) -> ThemeTrackPart? {
        guard !hasNothingToScroll, ThemeBox(bounds).height > 0, ThemeBox(bounds).width > 0 else { return nil }
        let box = isHorizontal ? ThemeBox(bounds).transposed : ThemeBox(bounds)
        let along = Int(isHorizontal ? point.h : point.v), across = Int(isHorizontal ? point.v : point.h)
        guard along >= box.top, along < box.bottom, across >= box.left, across < box.right else { return nil }
        let isSmall = box.width < 15
        let up = box.bottom - (isSmall ? 26 : 33), down = box.bottom - (isSmall ? 13 : isHorizontal ? 17 : 16)
        return along >= down ? .downArrow : along >= up ? .upArrow : nil
    }
}
