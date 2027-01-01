// A glyph's outline as the segments ATSUI tells a program of: lines and
// quadratic curves, or cubic ones, in points with y down.

import GraphiteCore

public extension SfntGlyphs {

    /// A contour starting on the curve, and its segments in order back to it.
    struct Outline: Sendable {

        public struct Position: Hashable, Sendable {
            public var x: Double
            public var y: Double

            public init(x: Double, y: Double) {
                self.x = x
                self.y = y
            }

            fileprivate func mid(_ other: Position) -> Position { Position(x: (x + other.x) / 2, y: (y + other.y) / 2) }
            fileprivate func toward(_ other: Position, thirds: Double) -> Position {
                Position(x: x + (other.x - x) * thirds / 3, y: y + (other.y - y) * thirds / 3)
            }
        }

        /// A line from `start` to `end`, or the quadratic curve through `control`.
        public struct Segment: Hashable, Sendable {
            public var start: Position
            public var control: Position?
            public var end: Position

            /// The control points of the cubic curve that is the same; nil
            /// for a line.
            public var cubicControls: (Position, Position)? {
                control.map { (start.toward($0, thirds: 2), end.toward($0, thirds: 2)) }
            }
        }

        public var start: Position
        public var segments: [Segment]
    }

    /// A glyph's outline at a size in points; nil for a font without
    /// quadratic outlines, or a glyph it hasn't.
    func outlines(_ glyph: UInt16, size: Double) -> [Outline]? {
        let scale = size / Double(unitsPerEm)
        return contours(glyph)?.compactMap { contour in
            guard !contour.isEmpty else { return nil }
            let points = contour.map { (at: Outline.Position(x: $0.x * scale, y: -$0.y * scale), isOn: $0.onCurve) }
            // From a point on the curve; with none, from between the last two.
            let first = points.firstIndex(where: \.isOn)
            let start = first.map { points[$0].at } ?? points[points.count - 1].at.mid(points[0].at)
            let rest = first.map { points[($0 + 1)...] + points[..<$0] } ?? points[...]
            var outline = Outline(start: start, segments: [])
            var from = start, control: Outline.Position?
            func add(to end: Outline.Position) {
                if control != nil || end != from { outline.segments.append(.init(start: from, control: control, end: end)) }
                (from, control) = (end, nil)
            }
            for point in rest {
                if point.isOn {
                    add(to: point.at)
                } else {
                    // Two control points have a point on the curve between them.
                    if let control { add(to: control.mid(point.at)) }
                    control = point.at
                }
            }
            add(to: start)
            return outline
        }
    }
}
