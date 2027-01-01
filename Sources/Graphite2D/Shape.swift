// The shapes HIView programs use in place of QuickDraw's regions (HIShape):
// areas of whole pixels, in coordinates past QuickDraw's 16 bits. One made
// from a rectangle keeps the rectangle as it was given, fractions and all,
// until it is changed or combined with another, which goes by the whole pixels
// the rectangle touches.
//
// What the documentation leaves open is as macOS 27.0.1's HIShape does it
// (ShapeTests).

/// A rectangle of a shape's, in a view's coordinates, y down.
public struct ShapeRectangle: Hashable, Sendable {

    public var x: Double
    public var y: Double
    public var width: Double
    public var height: Double

    public init(x: Double, y: Double, width: Double, height: Double) {
        self.x = x
        self.y = y
        self.width = width
        self.height = height
    }
}

public struct Shape: Sendable {

    private enum Form {
        /// A rectangle, maybe an empty one.
        case rectangle(ShapeRectangle)
        /// Any other area.
        case region(Region)
    }

    /// The edges of a rectangle of whole pixels.
    private struct Edges: Equatable {
        var left = 0, top = 0, right = 0, bottom = 0

        var isEmpty: Bool { left >= right || top >= bottom }

        var rectangle: ShapeRectangle {
            ShapeRectangle(x: Double(left), y: Double(top), width: Double(right - left), height: Double(bottom - top))
        }

        var region: Region {
            Region(bands: [Region.Band(top: top, bottom: bottom, spans: [Region.Span(left: left, right: right)])])
        }
    }

    /// The coordinates of whole pixels reach this far, so that no sum of two overflows where an Int is 32 bits.
    private static var limit: Int { 1 << 29 }

    private var form: Form

    /// Whether an empty shape's place is given among its rectangles: not one that came of areas with nothing left.
    private var givesEmptyPlace = true

    /// HIShapeCreateEmpty.
    public init() { form = .rectangle(ShapeRectangle(x: 0, y: 0, width: 0, height: 0)) }

    /// HIShapeCreateWithRect.
    public init(_ rectangle: ShapeRectangle) { form = .rectangle(rectangle) }

    /// HIShapeCreateWithQDRgn.
    public init(_ region: Region) { self.init(result: region, givesEmptyPlace: true) }

    private init(result region: Region, givesEmptyPlace: Bool) {
        self.init()
        self.givesEmptyPlace = givesEmptyPlace
        if let band = region.bands.first {
            form = region.isRectangular
                ? .rectangle(Edges(left: band.spans[0].left, top: band.top, right: band.spans[0].right, bottom: band.bottom).rectangle)
                : .region(region)
        }
    }

    // MARK: Asking

    /// The whole pixels a rectangle touches. Nothing for one past the limit, or whose edges aren't numbers.
    private static func edges(_ rectangle: ShapeRectangle) -> Edges {
        func whole(_ value: Double) -> Int? { abs(value) <= Double(limit) ? Int(value) : nil }
        guard let left = whole(min(rectangle.x, rectangle.x + rectangle.width).rounded(.down)),
              let right = whole(max(rectangle.x, rectangle.x + rectangle.width).rounded(.up)),
              let top = whole(min(rectangle.y, rectangle.y + rectangle.height).rounded(.down)),
              let bottom = whole(max(rectangle.y, rectangle.y + rectangle.height).rounded(.up)) else { return Edges() }
        return Edges(left: left, top: top, right: right, bottom: bottom)
    }

    /// The area in whole pixels, HIShapeGetAsQDRgn's.
    public var region: Region {
        switch form {
        case .rectangle(let rectangle): Self.edges(rectangle).region
        case .region(let region): region
        }
    }

    /// HIShapeIsEmpty.
    public var isEmpty: Bool {
        // No area, and no regions are empty.
        if case .rectangle(let rectangle) = form { return rectangle.width == 0 || rectangle.height == 0 }
        return false
    }

    /// HIShapeIsRectangular: an empty shape is as well.
    public var isRectangular: Bool {
        if case .rectangle = form { return true }
        return false
    }

    /// HIShapeGetBounds: a rectangle's own, even if it runs backwards.
    public var bounds: ShapeRectangle {
        switch form {
        case .rectangle(let rectangle): rectangle
        case .region(let region): Self.box(region).rectangle
        }
    }

    private static func box(_ region: Region) -> Edges {
        guard let first = region.bands.first, let last = region.bands.last else { return Edges() }
        return Edges(left: region.bands.map { $0.spans.first!.left }.min()!, top: first.top,
                     right: region.bands.map { $0.spans.last!.right }.max()!, bottom: last.bottom)
    }

    /// The rectangles it is made of, as HIShapeEnumerate gives them: from the top or the bottom, and across from the left
    /// or the right.
    public func rectangles(fromBottom: Bool = false, fromRight: Bool = false) -> [ShapeRectangle] {
        switch form {
        case .rectangle(let rectangle): return isEmpty && !givesEmptyPlace ? [] : [rectangle]
        case .region(let region):
            return (fromBottom ? region.bands.reversed() : region.bands).flatMap { band in
                (fromRight ? band.spans.reversed() : band.spans).map {
                    Edges(left: $0.left, top: band.top, right: $0.right, bottom: band.bottom).rectangle
                }
            }
        }
    }

    /// HIShapeContainsPoint: the left and top edges are in, the right and bottom ones out.
    public func contains(x: Double, y: Double) -> Bool {
        switch form {
        case .rectangle(let r):
            return min(r.x, r.x + r.width) <= x && x < max(r.x, r.x + r.width) && min(r.y, r.y + r.height) <= y && y < max(r.y, r.y + r.height)
        case .region(let region):
            guard let column = Int32(exactly: x.rounded(.towardZero)), let row = Int32(exactly: y.rounded(.towardZero)),
                  let band = region.bands.first(where: { $0.top <= Int(row) && Int(row) < $0.bottom }) else { return false }
            return band.spans.contains { $0.left <= Int(column) && Int(column) < $0.right }
        }
    }

    /// HIShapeIntersectsRect.
    ///
    /// QUIRK: a rectangle with no area intersects any shape, and an empty shape a rectangle around its place.
    public func intersects(_ rectangle: ShapeRectangle) -> Bool {
        guard rectangle.width != 0, rectangle.height != 0 else { return true }
        switch form {
        case .rectangle(let own):
            func meet(_ start: Double, _ length: Double, _ otherStart: Double, _ otherLength: Double) -> Bool {
                let low = min(start, start + length), high = max(start, start + length)
                let otherLow = min(otherStart, otherStart + otherLength), otherHigh = max(otherStart, otherStart + otherLength)
                return length == 0 ? otherLow <= low && low < otherHigh : max(low, otherLow) < min(high, otherHigh)
            }
            return meet(own.x, own.width, rectangle.x, rectangle.width) && meet(own.y, own.height, rectangle.y, rectangle.height)
        case .region(let region):
            return !region.intersection(Self.edges(rectangle).region).isEmpty
        }
    }

    // MARK: Combining

    private func combined(_ other: Shape, _ combine: (Region, Region) -> Region) -> Shape {
        let own = region, others = other.region
        return Shape(result: combine(own, others), givesEmptyPlace: own.isEmpty || others.isEmpty)
    }

    /// HIShapeUnion.
    public func union(_ other: Shape) -> Shape { combined(other) { $0.union($1) } }

    /// HIShapeIntersect.
    public func intersection(_ other: Shape) -> Shape { combined(other) { $0.intersection($1) } }

    /// HIShapeDifference: this shape less the other.
    public func subtracting(_ other: Shape) -> Shape { combined(other) { $0.subtracting($1) } }

    /// HIShapeXor.
    public func symmetricDifference(_ other: Shape) -> Shape { combined(other) { $0.symmetricDifference($1) } }

    /// HIShapeSetWithShape's: the same area in whole pixels.
    public var wholePixels: Shape {
        guard case .rectangle(let rectangle) = form else { return self }
        var copy = self
        copy.form = .rectangle(Self.edges(rectangle).rectangle)
        return copy
    }

    // MARK: Moving

    /// The whole part of a distance, kept to the range.
    private static func whole(_ value: Double, in range: ClosedRange<Int>) -> Int {
        value.isNaN ? 0 : Int(max(Double(range.lowerBound), min(Double(range.upperBound), value.rounded(.towardZero))))
    }

    private var wholeBox: Edges {
        switch form {
        case .rectangle(let rectangle): Self.edges(rectangle)
        case .region(let region): Self.box(region)
        }
    }

    /// HIShapeOffset, by the whole part of each distance.
    public func offsetBy(dx: Double, dy: Double) -> Shape {
        let box = wholeBox, limit = Self.limit
        let h = Self.whole(dx, in: -limit - box.left ... limit - box.right), v = Self.whole(dy, in: -limit - box.top ... limit - box.bottom)
        var copy = wholePixels
        switch copy.form {
        case .rectangle(var rectangle):
            rectangle.x += Double(h)
            rectangle.y += Double(v)
            copy.form = .rectangle(rectangle)
        case .region(let region): copy.form = .region(region.movedBy(h: h, v: v))
        }
        return copy
    }

    /// HIShapeInset, by the whole part of each distance, out for negative ones. What closes up is a point in the middle of where
    /// the shape was; an empty shape grows from its place.
    public func insetBy(dx: Double, dy: Double) -> Shape {
        let box = wholeBox, limit = Self.limit
        let h = Self.whole(dx, in: max(-limit - box.left, box.right - limit) ... limit)
        let v = Self.whole(dy, in: max(-limit - box.top, box.bottom - limit) ... limit)
        switch form {
        case .rectangle:
            let moved = Edges(left: box.left + h, top: box.top + v, right: box.right - h, bottom: box.bottom - v)
            if moved.left <= moved.right, moved.top <= moved.bottom { return Shape(moved.rectangle) }
        case .region(let region):
            let shrunk = region.shrunkBy(h: h, v: v)
            if !shrunk.isEmpty { return Shape(shrunk) }
        }
        var closed = Shape(Edges(left: (box.left + box.right) / 2, top: (box.top + box.bottom) / 2,
                                 right: (box.left + box.right) / 2, bottom: (box.top + box.bottom) / 2).rectangle)
        closed.givesEmptyPlace = false
        return closed
    }
}

extension Shape: Equatable {

    /// Whether two shapes are the same whole pixels, or, with none, in the same place.
    public static func == (first: Shape, second: Shape) -> Bool {
        switch (first.form, second.form) {
        case (.rectangle(let one), .rectangle(let other)): edges(one) == edges(other)
        case (.region(let one), .region(let other)): one == other
        default: false
        }
    }
}
