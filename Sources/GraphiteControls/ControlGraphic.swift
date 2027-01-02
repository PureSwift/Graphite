// What a button, an image well or an icon control shows besides its title:
// a picture, or whatever its host draws (an icon). Graphite decides where
// it and the title go: the graphic's alignment and offset, and the title's
// place by it, are a bevel button's (SetBevelButtonGraphicAlignment,
// SetBevelButtonTextAlignment, SetBevelButtonTextPlacement). The gaps
// between the two are our own choice, as no capture shows the Mac's.

import GraphiteCore
import Graphite2D
import GraphiteAppearance
import GraphiteText

/// Something a control shows that its host draws.
public struct ControlGraphic {

    /// The size it has in this much room. What is larger is cut at the
    /// room's edges.
    public var size: (Rect) -> Point

    /// Draws it in a port at a place, within the port's clip region, as the
    /// control's state wants it.
    public var draw: (Port, Rect, ThemeDrawState) -> Void

    public init(size: @escaping (Rect) -> Point, draw: @escaping (Port, Rect, ThemeDrawState) -> Void) {
        self.size = size
        self.draw = draw
    }
}

/// How a control puts its graphic and its title together.
public struct ControlGraphicLayout: Equatable, Sendable {

    /// ControlButtonGraphicAlignment.
    public enum Alignment: Int16, Sendable {
        case systemDirection = -1, center, left, right, top, bottom, topLeft, bottomLeft, topRight, bottomRight

        /// -1 for the left or top edge, 1 for the right or bottom one, 0
        /// for the middle. The system reads from the left.
        var horizontal: Int {
            switch self {
            case .systemDirection, .left, .topLeft, .bottomLeft: return -1
            case .right, .topRight, .bottomRight: return 1
            case .center, .top, .bottom: return 0
            }
        }

        var vertical: Int {
            switch self {
            case .top, .topLeft, .topRight: return -1
            case .bottom, .bottomLeft, .bottomRight: return 1
            case .systemDirection, .center, .left, .right: return 0
            }
        }
    }

    /// ControlButtonTextPlacement: where the title goes by the graphic.
    public enum TitlePlacement: Int16, Sendable {
        /// Left of a graphic at the right edge, right of any other.
        case systemDirection = -1
        /// Wherever its own alignment puts it, over the graphic.
        case normal, rightOfGraphic, leftOfGraphic, belowGraphic, aboveGraphic
    }

    /// ControlButtonTextAlignment, which is TextEdit's.
    public enum TitleAlignment: Int16, Sendable {
        case left = -2, right, systemDirection, center
    }

    public var alignment: Alignment = .center
    /// How far in from the edges it is aligned to; nothing for the middle.
    public var offset = Point(v: 0, h: 0)
    public var titlePlacement: TitlePlacement = .normal
    public var titleAlignment: TitleAlignment = .center
    /// How far the title is from the edge it is aligned to.
    public var titleOffset: Int16 = 0

    public init() {}

    static let gapBeside = 4, gapBetween = 2

    /// Where the graphic goes, nil if it has no room, and the title.
    func places(in area: Rect, title: Point, graphicSize: (Rect) -> Point) -> (graphic: Rect?, title: Rect) {
        func position(_ edge: Int, _ low: Int, _ high: Int, _ length: Int, _ offset: Int) -> Int {
            switch edge {
            case 0: return low + (high - low - length) / 2
            case 1: return high - length - offset
            default: return low + offset
            }
        }
        func rect(_ top: Int, _ left: Int, _ size: Point) -> Rect {
            Rect(top: Int16(clamping: top), left: Int16(clamping: left),
                 bottom: Int16(clamping: top + Int(size.v)), right: Int16(clamping: left + Int(size.h)))
        }
        let top = Int(area.top), left = Int(area.left), bottom = Int(area.bottom), right = Int(area.right)
        func across(_ size: Point) -> Int { position(alignment.horizontal, left, right, Int(size.h), Int(offset.h)) }
        func down(_ size: Point) -> Int { position(alignment.vertical, top, bottom, Int(size.v), Int(offset.v)) }
        let titleEdge: Int = switch titleAlignment {
        case .center: 0
        case .right: 1
        case .left, .systemDirection: -1
        }
        // A title wider than its room starts at the room's left.
        let titleLeft = max(left, position(titleEdge, left, right, Int(title.h), Int(titleOffset)))
        let titleTop = position(0, top, bottom, Int(title.v), 0)

        var placement = titlePlacement
        if placement == .systemDirection { placement = alignment.horizontal == 1 ? .leftOfGraphic : .rightOfGraphic }
        if title.h <= 0 { placement = .normal }
        var room = area
        switch placement {
        case .normal, .systemDirection: break
        case .rightOfGraphic, .leftOfGraphic: room.right = Int16(clamping: max(left, right - Int(title.h) - Self.gapBeside))
        case .belowGraphic, .aboveGraphic: room.bottom = Int16(clamping: max(top, bottom - Int(title.v) - Self.gapBetween))
        }
        let size = room.isEmpty ? Point(v: 0, h: 0) : graphicSize(room)
        guard size.h > 0, size.v > 0 else { return (nil, rect(titleTop, titleLeft, title)) }

        switch placement {
        case .normal, .systemDirection:
            return (rect(down(size), across(size), size), rect(titleTop, titleLeft, title))
        case .rightOfGraphic, .leftOfGraphic:
            let width = Int(size.h) + Self.gapBeside + Int(title.h)
            let start = max(left, across(Point(v: 0, h: Int16(clamping: width))))
            return placement == .rightOfGraphic
                ? (rect(down(size), start, size), rect(titleTop, start + Int(size.h) + Self.gapBeside, title))
                : (rect(down(size), start + Int(title.h) + Self.gapBeside, size), rect(titleTop, start, title))
        case .belowGraphic, .aboveGraphic:
            let height = Int(size.v) + Self.gapBetween + Int(title.v)
            let start = max(top, down(Point(v: Int16(clamping: height), h: 0)))
            return placement == .belowGraphic
                ? (rect(start, across(size), size), rect(start + Int(size.v) + Self.gapBetween, titleLeft, title))
                : (rect(start + Int(title.v) + Self.gapBetween, across(size), size), rect(start, titleLeft, title))
        }
    }
}

extension Control {

    /// The picture or the host's graphic the control shows.
    private var shownGraphic: ControlGraphic? {
        if let graphic { return graphic }
        guard let picture else { return nil }
        // A picture larger than its room is shrunk to it.
        return ControlGraphic(size: { Point(v: Int16(clamping: min(picture.frame.height, $0.height)), h: Int16(clamping: min(picture.frame.width, $0.width))) },
                              draw: { port, place, _ in picture.draw(in: port, destination: place) })
    }

    func draw(_ graphic: ControlGraphic, at place: Rect, within area: Rect, state: ThemeDrawState? = nil, in port: Port) {
        guard !place.isEmpty else { return }
        let whole = port.clipRegion
        defer { port.clipRegion = whole }
        port.clipRegion = whole.intersection(Region(rect: area))
        graphic.draw(port, place, state ?? drawState)
    }

    /// The graphic alone, in the middle of an area.
    func drawGraphic(in port: Port, area: Rect) {
        guard let shown = shownGraphic, !area.isEmpty else { return }
        let places = ControlGraphicLayout().places(in: area, title: Point(v: 0, h: 0), graphicSize: shown.size)
        if let place = places.graphic { draw(shown, at: place, within: area, in: port) }
    }

    /// A tab's title, level in its middle where it fits, after its graphic.
    func drawTab(_ number: Int, in port: Port, rect: Rect, state: ThemeDrawState, fonts: FontRegistry) {
        withFont(port, state) {
            let title = tabs[number - 1].title, metrics = port.fontInfo(fonts: fonts), area = rect.insetBy(dh: 2, dv: 1)
            let graphic = partGraphics[number]
            var size = Point(v: metrics.ascent &+ metrics.descent,
                             h: title.isEmpty ? 0 : Int16(clamping: port.textWidth(macRoman: title, fonts: fonts)))
            let taken = Int(graphic?.size(area).h ?? 0)
            let isShown = size.h > 0 && Int(size.h) + (taken > 0 ? taken + ControlGraphicLayout.gapBeside : 0) <= Int(area.width)
            if !isShown { size.h = 0 }
            var layout = ControlGraphicLayout()
            layout.titlePlacement = .rightOfGraphic
            let places = layout.places(in: area, title: size) { graphic?.size($0) ?? Point(v: 0, h: 0) }
            if let graphic, let place = places.graphic { draw(graphic, at: place, within: area, state: state, in: port) }
            guard isShown else { return }
            port.move(to: Point(v: places.title.top &+ metrics.ascent, h: places.title.left))
            port.drawText(macRoman: title, fonts: fonts)
        }
    }

    /// The graphic and the title of a button, each in its place. The title
    /// is over the graphic where they meet.
    func drawGraphicAndTitle(in port: Port, area: Rect, fonts: FontRegistry) {
        guard !area.isEmpty else { return }
        withFont(port, drawState) {
            let metrics = port.fontInfo(fonts: fonts), bytes = title.bytes
            let size = Point(v: metrics.ascent &+ metrics.descent,
                             h: bytes.isEmpty ? 0 : Int16(clamping: port.textWidth(macRoman: bytes, fonts: fonts)))
            let shown = shownGraphic
            let places = graphicLayout.places(in: area, title: size) { shown?.size($0) ?? Point(v: 0, h: 0) }
            if let shown, let place = places.graphic { draw(shown, at: place, within: area, in: port) }
            guard !bytes.isEmpty else { return }
            port.move(to: Point(v: places.title.top &+ metrics.ascent, h: places.title.left))
            port.drawText(macRoman: bytes, fonts: fonts)
        }
    }
}
