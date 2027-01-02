// The icon at the upper left of a stop, note or caution alert. The pictures
// are our own: a red octagon with a bar, a blue disc with an "i" and a
// yellow triangle with an exclamation mark. A host that has the program's
// own 'ICON' of the same ID draws that in their place.

import GraphiteCore
import Graphite2D

public extension AlertKind {

    /// stopIcon, noteIcon and cautionIcon: the ID of the 'ICON' a program
    /// can give in place of the standard one. Nil for a plain alert.
    var iconID: Int16? {
        switch self {
        case .stop: return 0
        case .note: return 1
        case .caution: return 2
        case .plain: return nil
        }
    }

    /// Where an alert's icon goes in its window.
    static let iconBounds = Rect(top: 10, left: 20, bottom: 42, right: 52)

    /// Draws the standard icon in a rectangle; nothing for a plain alert.
    func drawIcon(in port: Port, bounds: Rect = AlertKind.iconBounds) {
        guard self != .plain, !bounds.isEmpty else { return }
        let saved = (port.pen, port.foreColor)
        defer { (port.pen, port.foreColor) = saved }
        port.pen = PenState()
        // The pictures are on a square 32 wide.
        func at(_ v: Int, _ h: Int) -> Point {
            Point(v: Int16(clamping: Int(bounds.top) + v * Int(bounds.height) / 32),
                  h: Int16(clamping: Int(bounds.left) + h * Int(bounds.width) / 32))
        }
        func rect(_ top: Int, _ left: Int, _ bottom: Int, _ right: Int) -> Rect {
            let first = at(top, left), last = at(bottom, right)
            return Rect(top: first.v, left: first.h, bottom: last.v, right: last.h)
        }
        func fill(_ color: RGBColor, _ corners: [(Int, Int)]) {
            port.foreColor = color
            port.perform(.paint, polygon: Polygon(points: (corners + corners.prefix(1)).map { at($0.0, $0.1) }))
        }
        func paint(_ color: RGBColor, _ parts: [Rect]) {
            port.foreColor = color
            for part in parts { port.perform(.paint, rect: part) }
        }
        switch self {
        case .stop:
            fill(.black, [(1, 10), (1, 22), (10, 31), (22, 31), (31, 22), (31, 10), (22, 1), (10, 1)])
            fill(RGBColor(red: 0xCCCC, green: 0x1111, blue: 0x1111),
                 [(2, 10), (2, 22), (10, 30), (22, 30), (30, 22), (30, 10), (22, 2), (10, 2)])
            paint(.white, [rect(13, 7, 19, 25)])
        case .note:
            port.foreColor = .black
            port.perform(.paint, oval: rect(1, 1, 31, 31))
            port.foreColor = RGBColor(red: 0x2222, green: 0x5555, blue: 0xCCCC)
            port.perform(.paint, oval: rect(2, 2, 30, 30))
            paint(.white, [rect(7, 14, 11, 18), rect(13, 12, 16, 18), rect(16, 14, 23, 18), rect(23, 12, 26, 20)])
        case .caution:
            fill(.black, [(1, 15), (1, 17), (29, 31), (31, 31), (31, 1), (29, 1)])
            fill(RGBColor(red: 0xFFFF, green: 0xCCCC, blue: 0x1111), [(4, 16), (30, 29), (30, 3)])
            paint(.black, [rect(12, 14, 22, 18), rect(24, 14, 28, 18)])
        case .plain: break
        }
    }
}
