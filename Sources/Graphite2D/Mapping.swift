// MapPt, MapRect, MapRgn, MapPoly and ScalePt: points carried from one
// rectangle to the same place in another, and sizes scaled by the two's
// proportions, rounded as Mac OS 9.2.2 rounded them
// (ReferenceTests/Retro68/Polygon-macos-9.2.2-ppc.txt). Mapping into an
// inverted rectangle is not reproduced.

import GraphiteCore

/// value × numerator ÷ denominator, rounded half away from zero. The product
/// can pass 32 bits; a result far outside a coordinate's range is held there,
/// for the caller to clamp.
private func proportion(_ value: Int, _ numerator: Int, _ denominator: Int) -> Int {
    let product = Int64(value) * Int64(numerator), divisor = abs(Int64(denominator))
    let magnitude = Int(min((2 * abs(product) + divisor) / (2 * divisor), 0x10_0000))
    return (product < 0) != (denominator < 0) ? -magnitude : magnitude
}

public extension Point {

    /// MapPt: as far across `destination` as the point is across `source`. A
    /// source with no width or height counts as 1 wide or high.
    func mapped(from source: Rect, to destination: Rect) -> Point {
        func map(_ value: Int16, _ from: Int16, _ length: Int, _ to: Int16, _ newLength: Int) -> Int16 {
            Int16(clamping: Int(to) + proportion(Int(value) - Int(from), newLength, length == 0 ? 1 : length))
        }
        return Point(v: map(v, source.top, Int(source.bottom) - Int(source.top),
                            destination.top, Int(destination.bottom) - Int(destination.top)),
                     h: map(h, source.left, Int(source.right) - Int(source.left),
                            destination.left, Int(destination.right) - Int(destination.left)))
    }

    /// ScalePt: the point as a size, scaled from `source`'s to
    /// `destination`'s: at least 1 where it was positive, 0 where it wasn't,
    /// and unchanged if `source` has no size that way.
    func scaled(from source: Rect, to destination: Rect) -> Point {
        func scale(_ value: Int16, _ length: Int, _ newLength: Int) -> Int16 {
            guard length > 0 else { return value }
            guard value > 0 else { return 0 }
            return Int16(clamping: max(1, proportion(Int(value), newLength, length)))
        }
        return Point(v: scale(v, Int(source.bottom) - Int(source.top), Int(destination.bottom) - Int(destination.top)),
                     h: scale(h, Int(source.right) - Int(source.left), Int(destination.right) - Int(destination.left)))
    }
}

public extension Rect {

    /// MapRect: both corners mapped.
    func mapped(from source: Rect, to destination: Rect) -> Rect {
        Rect(topLeft: topLeft.mapped(from: source, to: destination),
             bottomRight: bottomRight.mapped(from: source, to: destination))
    }
}

public extension Polygon {

    /// MapPoly: every point mapped; unchanged if either rectangle is empty.
    func mapped(from source: Rect, to destination: Rect) -> Polygon {
        guard !source.isEmpty, !destination.isEmpty else { return self }
        return Polygon(points: points.map { $0.mapped(from: source, to: destination) })
    }
}

public extension Region {

    /// MapRgn: each rectangle's corners mapped; unchanged if the destination
    /// is empty.
    func mapped(from source: Rect, to destination: Rect) -> Region {
        guard !destination.isEmpty else { return self }
        return Region(unionOf: rectangles.map { $0.mapped(from: source, to: destination) })
    }
}
