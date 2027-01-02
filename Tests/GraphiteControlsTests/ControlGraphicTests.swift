import Testing
import GraphiteCore
import Graphite2D
import GraphiteAppearance
import GraphiteText
@testable import GraphiteControls

// Where a button's graphic and title go, as the Control Manager reference
// describes a bevel button's alignments, offsets and placements.

@Suite struct ControlGraphicLayoutTests {

    private let area = Rect(top: 10, left: 20, bottom: 70, right: 120)
    private let none = Point(v: 0, h: 0), title = Point(v: 16, h: 30)

    private func graphic(_ alignment: ControlGraphicLayout.Alignment, offset: Point = Point(v: 0, h: 0)) -> Rect? {
        var layout = ControlGraphicLayout()
        layout.alignment = alignment
        layout.offset = offset
        return layout.places(in: area, title: none) { _ in Point(v: 20, h: 10) }.graphic
    }

    @Test func aGraphicIsAlignedInTheButton() {
        func at(_ top: Int16, _ left: Int16) -> Rect { Rect(top: top, left: left, bottom: top + 20, right: left + 10) }
        #expect(graphic(.center) == at(30, 65))
        #expect(graphic(.left) == at(30, 20))
        #expect(graphic(.systemDirection) == at(30, 20))
        #expect(graphic(.right) == at(30, 110))
        #expect(graphic(.top) == at(10, 65))
        #expect(graphic(.bottom) == at(50, 65))
        #expect(graphic(.topLeft) == at(10, 20))
        #expect(graphic(.bottomLeft) == at(50, 20))
        #expect(graphic(.topRight) == at(10, 110))
        #expect(graphic(.bottomRight) == at(50, 110))
    }

    /// An offset is from the edges, and a centered graphic ignores it.
    @Test func anOffsetIsFromTheEdges() {
        let offset = Point(v: 3, h: 5)
        #expect(graphic(.topLeft, offset: offset) == Rect(top: 13, left: 25, bottom: 33, right: 35))
        #expect(graphic(.bottomRight, offset: offset) == Rect(top: 47, left: 105, bottom: 67, right: 115))
        #expect(graphic(.center, offset: offset) == graphic(.center))
    }

    private func places(_ placement: ControlGraphicLayout.TitlePlacement,
                        _ alignment: ControlGraphicLayout.Alignment = .center) -> (graphic: Rect?, title: Rect) {
        var layout = ControlGraphicLayout()
        layout.titlePlacement = placement
        layout.alignment = alignment
        return layout.places(in: area, title: title) { _ in Point(v: 20, h: 10) }
    }

    @Test func aTitleIsPlacedByTheGraphic() throws {
        for alignment in [ControlGraphicLayout.Alignment.center, .left, .right, .top, .bottomRight] {
            let right = places(.rightOfGraphic, alignment), left = places(.leftOfGraphic, alignment)
            let below = places(.belowGraphic, alignment), above = places(.aboveGraphic, alignment)
            #expect(try right.title.left > #require(right.graphic).right)
            #expect(try left.title.right < #require(left.graphic).left)
            #expect(try below.title.top > #require(below.graphic).bottom)
            #expect(try above.title.bottom < #require(above.graphic).top)
            for each in [right, left, below, above] {
                #expect(each.title.intersection(area) == each.title)
                #expect(each.graphic?.intersection(area) == each.graphic)
            }
        }
    }

    /// The pair together is in the middle.
    @Test func theTwoAreAlignedTogether() throws {
        let beside = places(.rightOfGraphic)
        #expect(try #require(beside.graphic).left - area.left == area.right - beside.title.right)
        let below = places(.belowGraphic)
        #expect(try #require(below.graphic).top - area.top == area.bottom - below.title.bottom)
    }

    /// kControlBevelButtonPlaceSysDirection: left of a graphic that is on
    /// the right, and right of any other.
    @Test func theSystemsDirectionDependsOnTheGraphicsSide() {
        #expect(places(.systemDirection, .right) == places(.leftOfGraphic, .right))
        #expect(places(.systemDirection, .left) == places(.rightOfGraphic, .left))
    }

    @Test func aTitleIsAlignedWithItsOffset() {
        func left(_ alignment: ControlGraphicLayout.TitleAlignment, width: Int16 = 30) -> Int16 {
            var layout = ControlGraphicLayout()
            layout.titleAlignment = alignment
            layout.titleOffset = 6
            return layout.places(in: area, title: Point(v: 16, h: width)) { _ in Point(v: 0, h: 0) }.title.left
        }
        #expect(left(.center) == 55)
        #expect(left(.left) == 26)
        #expect(left(.systemDirection) == 26)
        #expect(left(.right) == 84)
        #expect(left(.center, width: 200) == area.left)
        #expect(left(.right, width: 200) == area.left)
    }

    @Test func theGraphicIsAskedForItsSizeInTheRoomLeft() {
        var asked: Rect?
        var layout = ControlGraphicLayout()
        layout.titlePlacement = .belowGraphic
        _ = layout.places(in: area, title: title) { asked = $0; return Point(v: 16, h: 16) }
        #expect(asked == Rect(top: 10, left: 20, bottom: 52, right: 120))
    }
}

@Suite struct ControlGraphicDrawingTests {

    private let bounds = Rect(top: 10, left: 10, bottom: 60, right: 90)

    private final class Seen {
        var places: [Rect] = [], clips: [Rect] = [], states: [ThemeDrawState] = []
    }

    private func draw(_ kind: ControlKind, title: PascalString = "", size: Point = Point(v: 16, h: 16),
                      _ change: (Control) -> Void = { _ in }) -> Seen {
        let area = Rect(top: 0, left: 0, bottom: 100, right: 120)
        let port = Port(pixels: PixelBuffer(bounds: area, format: .argb32))
        let seen = Seen(), control = Control(kind: kind, bounds: bounds, title: title)
        control.graphic = ControlGraphic(size: { _ in size }) { port, place, state in
            seen.places.append(place)
            seen.clips.append(port.clipRegion.bounds)
            seen.states.append(state)
        }
        change(control)
        let clip = port.clipRegion
        control.draw(in: port)
        #expect(port.clipRegion == clip)
        return seen
    }

    @Test(arguments: [ControlKind.button, .bevelButton(bevel: 1), .roundButton(isLarge: false), .imageWell, .icon(tracks: true)])
    func theHostDrawsItOnceWithinTheControl(_ kind: ControlKind) throws {
        let seen = draw(kind)
        #expect(seen.places.count == 1 && seen.states == [.active])
        let place = try #require(seen.places.first), clip = try #require(seen.clips.first)
        #expect(place.intersection(bounds) == place)
        #expect(clip.intersection(bounds) == clip)
    }

    /// One too large is cut at the edges, and isn't shrunk.
    @Test func aLargeOneIsCut() throws {
        let seen = draw(.bevelButton(bevel: 1), size: Point(v: 128, h: 128))
        let button = ThemeButton(kind: .bevel, bounds: bounds)
        #expect(seen.places.first?.width == 128)
        #expect(seen.clips == [button.contentBounds])
    }

    @Test func itIsToldTheControlsState() {
        #expect(draw(.bevelButton(bevel: 1)) { $0.isEnabled = false }.states == [.unavailable])
        #expect(draw(.icon(tracks: true)) { $0.hilitedPart = .icon }.states == [.pressed])
    }

    /// Each segment or tab has its own, which goes with it.
    @Test(arguments: [ControlKind.segmented, .tabs(direction: 0, isSmall: false), .tabs(direction: 2, isSmall: true)])
    func partsHaveTheirOwn(_ kind: ControlKind) throws {
        let seen = Seen(), control = Control(kind: kind, bounds: Rect(top: 0, left: 0, bottom: 90, right: 200))
        control.segments.count = 2
        if kind != .segmented { control.tabs = [Control.Tab(title: Array("A".utf8)), Control.Tab(title: [], isEnabled: false)] }
        let empty = control.segmentContentWidth(2)
        for part in 1 ... 2 {
            control.partGraphics[part] = ControlGraphic(size: { _ in Point(v: 16, h: 16) }) { _, place, state in
                seen.places.append(place)
                seen.states.append(state)
            }
        }
        control.draw(in: Port(pixels: PixelBuffer(bounds: Rect(top: 0, left: 0, bottom: 100, right: 200), format: .argb32)))
        let rects = kind == .segmented ? control.segmentRects : control.tabRects
        #expect(seen.places.count == 2)
        for (place, rect) in zip(seen.places, rects) { #expect(place.width == 16 && place.intersection(rect) == place) }
        if kind == .segmented {
            #expect(empty == 0 && control.segmentContentWidth(2) == 16)
            control.segments.count = 1
        } else {
            #expect(seen.states == [.active, .unavailable])
            control.tabs.removeLast()
        }
        #expect(Array(control.partGraphics.keys) == [1])
    }
}
