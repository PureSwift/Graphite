// The theme's buttons: where each puts its contents, what its background
// covers and the region it fills, as Mac OS X 10.5.8 answered
// (ReferenceTests/Carbon/Appearance-macos-10.5.8-ppc.txt).
//
// The capture has three sizes: 80 by 20, 100 by 50 and 15 by 10. Where a
// button changes shape between them, the height it changes at is a guess.

import GraphiteCore
import Graphite2D

/// ThemeButtonKind.
public enum ThemeButtonKind: UInt16, CaseIterable, Sendable {
    case push = 0, checkBox, radio, bevel, arrow, popup, disclosureTriangle, incDec, bevelSmall, bevelLarge
    case listHeader = 10, round, roundLarge, checkBoxSmall, radioSmall, roundedBevel, comboBox, comboBoxSmall
    case comboBoxMini = 18, checkBoxMini, radioMini, incDecSmall, incDecMini, arrowSmall, arrowMini
    case pushNormal = 25, pushSmall, pushMini, popupNormal, popupSmall, popupMini, bevelInset
    case pushTextured = 32, pushTexturedSmall, roundHelp, rounded, roundedRecessed
}

/// ThemeButtonAdornment's bits that change a button's shape.
public struct ThemeButtonAdornment: OptionSet, Hashable, Sendable {
    public var rawValue: UInt16
    public init(rawValue: UInt16) { self.rawValue = rawValue }

    public static let `default` = ThemeButtonAdornment(rawValue: 1 << 0)
    public static let focus = ThemeButtonAdornment(rawValue: 1 << 2)
    public static let rightToLeft = ThemeButtonAdornment(rawValue: 1 << 4)
    public static let indicatorOnly = ThemeButtonAdornment(rawValue: 1 << 5)
    public static let headerLeftNeighborSelected = ThemeButtonAdornment(rawValue: 1 << 6)
    public static let headerMenuButton = ThemeButtonAdornment(rawValue: 1 << 9)
}

public struct ThemeButton: Hashable, Sendable {

    public var kind: ThemeButtonKind
    public var bounds: Rect
    public var adornment: ThemeButtonAdornment

    public init(kind: ThemeButtonKind, bounds: Rect, adornment: ThemeButtonAdornment = []) {
        self.kind = kind
        self.bounds = bounds
        self.adornment = adornment
    }

    private var box: ThemeBox { ThemeBox(bounds) }

    // MARK: Check boxes, radio buttons and triangles

    /// A mark at the left, centered down the bounds, and text after it.
    private struct Mark {
        /// Where the text starts.
        var content: Int
        /// The height that is centered, and which way a half goes.
        var height: Int
        var roundsUp = true
        /// The mark's shape: its place in that height, and its steps.
        var shape: ThemeBox
        var steps: [ThemeStep]
        /// How far focus reaches past the mark, and past the sides.
        var focus: (vertical: Int, left: Int, right: Int)
        var focusesBounds = false
    }

    private var mark: Mark? {
        switch kind {
        case .checkBox:
            Mark(content: 20, height: 18, shape: ThemeBox(1, 0, 18, 18),
                 steps: [.init(0, 3), .init(1, 2), .init(2, 1), .init(3, 0), .init(14, 1), .init(16, 3)], focus: (1, 1, 0))
        case .radio:
            Mark(content: 20, height: 18, shape: ThemeBox(0, 0, 18, 18),
                 steps: [.init(0, 7), .init(1, 4), .init(2, 3), .init(3, 2), .init(4, 1), .init(7, 0),
                         .init(11, 1), .init(14, 2), .init(15, 3), .init(16, 4), .init(17, 7)], focus: (2, 1, 1))
        case .checkBoxSmall:
            Mark(content: 19, height: 16, shape: ThemeBox(2, 0, 16, 14),
                 steps: [.init(0, 1), .init(1, 0), .init(13, 3)], focus: (1, 2, 0))
        case .radioSmall:
            Mark(content: 18, height: 15, shape: ThemeBox(0, 0, 14, 14),
                 steps: [.init(0, 3), .init(1, 2), .init(2, 1), .init(3, 0), .init(11, 1), .init(12, 2), .init(13, 3)], focus: (3, 2, 2))
        case .checkBoxMini:
            Mark(content: 13, height: 11, roundsUp: false, shape: ThemeBox(1, 0, 11, 10),
                 steps: [.init(0, 0)], focus: (3, 3, 3), focusesBounds: true)
        case .radioMini:
            Mark(content: 13, height: 11, roundsUp: false, shape: ThemeBox(0, 0, 11, 10),
                 steps: [.init(0, 1), .init(1, 0), .init(9, 1), .init(10, 2)], focus: (3, 3, 3))
        case .disclosureTriangle:
            Mark(content: 13, height: 13, shape: ThemeBox(1, 2, 12, 11),
                 steps: [.init(0, 0, 8), .init(1, 0, 6), .init(2, 0, 4), .init(3, 0, 2), .init(4, 0, 0),
                         .init(7, 0, 2), .init(8, 0, 4), .init(9, 0, 6), .init(10, 0, 8)], focus: (0, 1, 0))
        default: nil
        }
    }

    /// Where something so high starts, centered down the bounds.
    private func centered(_ height: Int, roundsUp: Bool = true) -> Int {
        box.top + (box.height - height + (roundsUp ? 1 : 0)) >> 1
    }

    private func place(_ mark: Mark) -> ThemeBox {
        let top = centered(mark.height, roundsUp: mark.roundsUp)
        return ThemeBox(top, box.left, top + mark.height, box.left)
    }

    // MARK: Round buttons

    /// A round button's circle alone; nil for the other kinds.
    public var circleRegion: Region? {
        circle.map { Region(box: $0.shape, steps: $0.steps) }
    }

    /// A circle in the middle, its box and its shadow's.
    private var circle: (shape: ThemeBox, steps: [ThemeStep], shadow: ThemeBox)? {
        func middle(_ length: Int, _ size: Int, _ nudge: Int) -> Int { (length - size) >> 1 + nudge }
        switch kind {
        case .round:
            let top = box.top + middle(box.height, 26, 1), left = box.left + middle(box.width, 26, 0)
            let shape = ThemeBox(top, left, top + 26, left + 26)
            return (shape, [.init(0, 9), .init(1, 6), .init(2, 5), .init(3, 4), .init(4, 3), .init(5, 2), .init(6, 1), .init(9, 0),
                            .init(17, 1), .init(20, 2), .init(21, 3), .init(22, 4), .init(23, 5), .init(24, 6), .init(25, 9)],
                    shape.moved(-2, -3, 3, 3))
        case .roundLarge:
            let top = box.top + middle(box.height, 31, 3), left = box.left + middle(box.width, 32, 0)
            let shape = ThemeBox(top, left, top + 31, left + 32)
            return (shape, [.init(0, 9), .init(2, 7), .init(3, 5), .init(4, 4), .init(5, 3), .init(6, 2), .init(8, 1), .init(9, 1, 0), .init(10, 0),
                            .init(20, 1), .init(22, 2), .init(23, 3), .init(25, 4), .init(26, 5), .init(27, 6), .init(28, 7), .init(29, 8), .init(30, 11)],
                    shape.moved(-3, -3, 4, 4))
        case .roundHelp:
            let top = box.top + middle(box.height, 22, 0), left = box.left + middle(box.width + 1, 21, 0)
            let shape = ThemeBox(top, left, top + 22, left + 21)
            return (shape, [.init(0, 6), .init(1, 4), .init(2, 3), .init(3, 2), .init(4, 1), .init(6, 0),
                            .init(16, 1), .init(18, 2), .init(19, 3), .init(20, 4), .init(21, 6)],
                    shape.moved(-1, -2, 2, 2))
        default: return nil
        }
    }

    // MARK: The button's size

    /// The kind it is drawn as: a push button or pop-up too short for its
    /// own height is the small one.
    private var sizedKind: ThemeButtonKind {
        switch kind {
        case .push, .pushTexturedSmall: box.height < 20 ? .pushSmall : .push
        case .popup: box.height < 20 ? .popupSmall : .popupNormal
        default: kind
        }
    }

    /// Too tall for a push button's round ends: a square one.
    private var isSquare: Bool { sizedKind == .push && box.height > 25 }

    // MARK: Content

    /// GetThemeButtonContentBounds: where the title or icon goes. Arrows and
    /// combo boxes have none, and give an empty rectangle at zero.
    public var contentBounds: Rect {
        if let mark { return box.moved(0, min(mark.content, box.width), 0, 0).rect }
        /// At a height from the top, after `left`, before `right`.
        func title(_ top: Int, _ height: Int, _ left: Int, _ right: Int) -> Rect {
            ThemeBox(box.top + top, box.left + left, box.top + top + height, box.left + max(left, box.width - right)).rect
        }
        switch sizedKind {
        case .push:
            return box.moved(0, isSquare ? 14 : 12, 0, isSquare ? -14 : -12).rect
        case .pushNormal:
            return box.moved(0, min(12, box.width - 12), 0, -12).rect
        case .pushSmall:
            let side = min(12, box.width / 2)
            return title(1, 17, side, min(12, box.width - side))
        case .pushMini: return title(1, 13, 12, 12)
        case .pushTextured:
            return isStretched ? box.moved(4, 4, -5, -4).rect : title(-1, 11, 2, 2)
        case .popup, .popupNormal: return title(2, box.height - 4, 9, 30)
        case .popupSmall: return title(2, box.height - 4, 7, 25)
        case .popupMini: return title(1, 13, 7, 21)
        case .bevel, .roundedBevel: return box.outset(-3).rect
        case .bevelSmall: return box.outset(-2).rect
        case .bevelLarge: return box.outset(-4).rect
        case .bevelInset: return box.moved(-1, 0, 0, 0).rect
        case .listHeader:
            guard !adornment.contains(.headerMenuButton) else { return .zero }
            return ThemeBox(box.top, box.left + 12, box.top + 16, box.left + max(24, box.width)).rect
        case .round, .roundLarge, .roundHelp: return bounds
        case .rounded: return title(0, 18, 0, 0)
        case .roundedRecessed: return title(0, 17, 0, 0)
        default: return .zero
        }
    }

    /// A textured push button tall enough to fill its bounds.
    private var isStretched: Bool { kind == .pushTextured && box.height > 25 }

    // MARK: Background

    /// GetThemeButtonBackgroundBounds: everything the button draws in, its
    /// shadow and any focus ring too.
    public var backgroundBounds: Rect {
        let focus = adornment.contains(.focus)
        func fixed(_ top: Int, _ left: Int, _ bottom: Int, _ right: Int) -> ThemeBox {
            ThemeBox(box.top + top, box.left + left, box.top + bottom, box.left + right)
        }
        if let mark {
            let place = place(mark)
            if adornment.contains(.indicatorOnly) { return place.moved(0, 0, 0, mark.shape.right).rect }
            guard focus else { return box.union(place).rect }
            let (vertical, left, right) = mark.focus
            if mark.focusesBounds { return box.union(place).outset(vertical).rect }
            return box.moved(0, -left, 0, right).union(place.moved(-vertical, -left, vertical, 0)).rect
        }
        if let circle { return box.union(circle.shadow).rect }
        switch sizedKind {
        case .push: return box.moved(-4, -6, 8, 6).rect
        case .pushNormal:
            return ThemeBox(box.top - 4, box.left - 6, box.top + max(28, box.height), box.right + 6).rect
        case .pushSmall: return box.moved(-3, -6, box.height < 20 ? 8 : 7, 6).rect
        case .pushMini: return focus ? fixed(-3, -2, 18, box.width + 2).rect : fixed(0, 0, 16, box.width).rect
        case .pushTextured: return isStretched ? bounds : fixed(-4, 0, 14, box.width).rect
        case .popup, .popupNormal: return box.moved(focus ? -3 : -2, -2, 4, focus ? 4 : 3).rect
        case .popupSmall:
            let focuses = focus && kind == .popup
            return box.moved(focuses ? -2 : -1, -3, 4, focuses ? 4 : 3).rect
        case .popupMini: return fixed(0, 0, 15, box.width).rect
        case .bevel, .bevelSmall, .bevelLarge: return adornment.contains(.indicatorOnly) ? .zero : bounds
        case .bevelInset: return box.moved(-4, -3, 3, 3).rect
        case .roundedBevel: return box.moved(focus ? -3 : -2, -2, 3, 2).rect
        case .listHeader:
            guard !adornment.contains(.indicatorOnly) else { return .zero }
            return fixed(0, adornment.contains(.headerLeftNeighborSelected) ? 1 : 0, 17, max(24, box.width)).rect
        case .comboBox: return fixed(0, 0, 23, box.width + 2).rect
        case .comboBoxSmall: return fixed(0, 0, 19, box.width + 2).rect
        case .comboBoxMini: return fixed(0, 0, 15, box.width).rect
        case .arrow: return fixed(focus ? -3 : -2, -3, 24, 24).rect
        case .arrowSmall: return fixed(0, -2, 20, 21).rect
        case .arrowMini: return fixed(0, 0, 15, 19).rect
        case .incDec:
            let top = centered(27)
            let around = ThemeBox(min(box.top, top), box.left - 3, max(box.bottom, top + 27), box.left + max(16, box.width - 2))
            return around.moved(focus ? -2 : 0, 0, 0, 0).rect
        case .incDecSmall:
            let top = centered(22)
            return ThemeBox(top, box.left, top + (focus ? 23 : 22), box.left + (focus ? 17 : 15)).rect
        case .incDecMini:
            let top = centered(15)
            return ThemeBox(top, box.left, top + 15, box.left + 13).rect
        case .rounded: return fixed(-3, -3, 21, box.width + 3).rect
        case .roundedRecessed: return fixed(-3, -3, 20, box.width + 3).rect
        default: return bounds
        }
    }

    // MARK: Region

    /// GetThemeButtonRegion: what the button fills. The Mac's has a stray
    /// pixel or gap in some buttons' first row, which is filled here.
    public func region() throws(MacError) -> Region {
        if let mark {
            let place = place(mark)
            let shape = Region(box: ThemeBox(place.top + mark.shape.top, place.left + mark.shape.left,
                                             place.top + mark.shape.bottom, place.left + mark.shape.right), steps: mark.steps)
            let shown = Region(rect: ThemeBox(place.top - 1, box.left, place.bottom + 1, box.right).rect)
            return shape.intersection(shown).union(Region(rect: contentBounds))
        }
        if let circle { return Region(box: circle.shape, steps: circle.steps).union(Region(rect: bounds)) }
        func shape(_ top: Int, _ left: Int, _ bottom: Int, _ right: Int, _ steps: [ThemeStep]) -> Region {
            Region(box: ThemeBox(box.top + top, box.left + left, box.top + bottom, box.left + right), steps: steps)
        }
        let width = box.width
        let pushSteps: [ThemeStep] = [.init(0, 9, 8), .init(1, 7, 6), .init(2, 5), .init(3, 3), .init(5, 2), .init(6, 1), .init(9, 0),
                                      .init(16, 1), .init(19, 2), .init(20, 3), .init(22, 5), .init(23, 6), .init(24, 8)]
        switch sizedKind {
        case .push where !isSquare: return shape(-1, -2, 24, width + 2, pushSteps)
        case .pushNormal:
            return shape(-1, -2, 24, width + 2, pushSteps)
        case .pushSmall:
            return shape(0, -2, 22, width + 2, [.init(0, 5), .init(1, 3), .init(3, 2), .init(5, 1), .init(6, 0),
                                                .init(15, 1), .init(18, 2), .init(19, 3), .init(20, 4), .init(21, 8)])
        case .pushMini:
            return shape(0, 0, 16, width, [.init(0, 4), .init(1, 3), .init(2, 2), .init(3, 1), .init(4, 0), .init(13, 2), .init(14, 3), .init(15, 5)])
        case .pushTextured:
            return isStretched
                ? Region(box: box, steps: [.init(0, 3), .init(1, 2), .init(2, 1), .init(4, 0), .init(-1, 1)])
                : shape(-4, 0, 14, width, [.init(0, 1), .init(1, 0), .init(-1, 1)])
        case .popupMini:
            return shape(0, 0, 15, width - 1, [.init(0, 2), .init(1, 1), .init(2, 0), .init(14, 1)])
        case .roundedBevel:
            return Region(box: box.moved(-2, -2, 3, 2), steps: [.init(0, 4), .init(1, 2), .init(2, 1), .init(4, 0), .init(-4, 1), .init(-2, 2), .init(-1, 4)])
        case .comboBox:
            return shape(0, 0, 22, width + 2, [.init(0, 0, 3), .init(1, 0, 2), .init(2, 0, 1), .init(4, 0), .init(18, 0, 1), .init(20, 0, 2), .init(21, width - 17, 3)])
        case .comboBoxSmall:
            return shape(0, 0, 19, width + 2, [.init(0, 0, 2), .init(1, 0, 1), .init(2, 0), .init(17, 0, 1), .init(18, 0, 2)])
        case .comboBoxMini:
            return shape(0, 0, 15, width - 1, [.init(0, 0, 2), .init(1, 0, 1), .init(2, 0), .init(14, 0, 1)])
        case .incDec:
            let top = centered(27) - box.top + 1
            return shape(top, -2, top + 25, 15, [.init(0, 5), .init(1, 3), .init(2, 2), .init(3, 1), .init(5, 0), .init(20, 1), .init(22, 2), .init(23, 3), .init(24, 5)])
        case .incDecSmall:
            let top = centered(22) - box.top
            return shape(top, 0, top + 22, 15, [.init(0, 3), .init(1, 1), .init(4, 0), .init(17, 1), .init(18, 0), .init(19, 1), .init(21, 4)])
        case .bevelInset, .rounded, .roundedRecessed: throw .themeNoShape
        default:
            var plain = self
            plain.adornment = []
            return Region(rect: plain.backgroundBounds)
        }
    }
}
