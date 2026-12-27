// A glyph's outline as coverage: how much of each pixel is inside it, 0 to
// 255. Every edge adds, to the pixels of the rows it crosses, the height it
// spans there and how far across the pixel it is; summed along a row, that is
// the area to the right of the edges so far.

struct OutlineCoverage {

    private(set) var width = 0
    private(set) var height = 0
    /// The left column and the row above the baseline of the first pixel.
    private(set) var left = 0
    private(set) var top = 0
    private var changes: [Float] = []

    /// The coverage of contours in font units, y up, at `scale` pixels to a
    /// unit: nothing for contours with no area.
    init(contours: [[SfntGlyphs.Point]], scale: Double) {
        let lines = contours.map { Self.flattened($0, scale: scale) }
        let points = lines.joined()
        guard let first = points.first else { return }
        var box = (minX: first.x, minY: first.y, maxX: first.x, maxY: first.y)
        for point in points {
            box = (min(box.minX, point.x), min(box.minY, point.y), max(box.maxX, point.x), max(box.maxY, point.y))
        }
        let limit = 16384.0
        guard box.minX > -limit, box.minY > -limit, box.maxX < limit, box.maxY < limit,
              box.maxX > box.minX, box.maxY > box.minY else { return }
        left = Int(box.minX.rounded(.down))
        top = Int(box.maxY.rounded(.up))
        width = Int(box.maxX.rounded(.up)) - left
        height = top - Int(box.minY.rounded(.down))
        // A column past the last takes what falls right of the glyph.
        changes = [Float](repeating: 0, count: (width + 1) * height)
        for line in lines {
            for (index, point) in line.enumerated() {
                let next = line[(index + 1) % line.count]
                add(from: (point.x - Double(left), Double(top) - point.y), to: (next.x - Double(left), Double(top) - next.y))
            }
        }
    }

    /// The pixels, row after row. A place inside two contours is inside.
    var pixels: [UInt8] {
        var result = [UInt8](repeating: 0, count: width * height)
        for row in 0 ..< height {
            var sum: Float = 0
            for column in 0 ..< width {
                sum += changes[row * (width + 1) + column]
                result[row * width + column] = UInt8((min(abs(sum), 1) * 255).rounded())
            }
        }
        return result
    }

    // MARK: Curves

    private typealias Place = (x: Double, y: Double)

    /// A contour's points in pixels, its curves cut into lines. Between two
    /// control points there is a point on the curve halfway.
    private static func flattened(_ contour: [SfntGlyphs.Point], scale: Double) -> [Place] {
        guard contour.count > 1 else { return [] }
        func place(_ index: Int) -> Place {
            let point = contour[index % contour.count]
            return (point.x * scale, point.y * scale)
        }
        func middle(_ one: Place, _ other: Place) -> Place { ((one.x + other.x) / 2, (one.y + other.y) / 2) }
        // It starts at a point on the curve, or between two that aren't.
        let start = contour.firstIndex(where: \.onCurve)
        let first = start.map(place) ?? middle(place(0), place(contour.count - 1))
        var line = [first], from = first
        var index = start.map { $0 + 1 } ?? 0
        let last = index + contour.count - (start == nil ? 0 : 1)
        while index < last {
            let point = place(index)
            if contour[index % contour.count].onCurve {
                line.append(point)
                from = point
            } else {
                let isLast = index + 1 == last
                let after = contour[(index + 1) % contour.count]
                let to = isLast ? first : after.onCurve ? place(index + 1) : middle(point, place(index + 1))
                addCurve(from: from, control: point, to: to, into: &line)
                from = to
                if !isLast && after.onCurve { index += 1 }
            }
            index += 1
        }
        return line
    }

    /// The points of a quadratic curve after its first, close enough together
    /// that no line is a fiftieth of a pixel from the curve.
    private static func addCurve(from: Place, control: Place, to: Place, into line: inout [Place]) {
        let bend = max(abs(from.x - 2 * control.x + to.x), abs(from.y - 2 * control.y + to.y))
        let steps = min(64, max(1, Int((bend / 0.08).squareRoot().rounded(.up))))
        for step in 1 ... steps {
            let t = Double(step) / Double(steps), u = 1 - t
            line.append((u * u * from.x + 2 * u * t * control.x + t * t * to.x,
                         u * u * from.y + 2 * u * t * control.y + t * t * to.y))
        }
    }

    // MARK: Edges

    /// Adds an edge, y down from the first row.
    private mutating func add(from: Place, to: Place) {
        guard from.y != to.y else { return }
        let sign: Double = from.y < to.y ? 1 : -1
        let (upper, lower) = from.y < to.y ? (from, to) : (to, from)
        let slope = (lower.x - upper.x) / (lower.y - upper.y)
        var y = upper.y
        for row in max(0, Int(upper.y)) ..< min(height, Int(lower.y.rounded(.up))) {
            let end = min(Double(row + 1), lower.y)
            guard end > y else { continue }
            addRow(row, from: upper.x + (y - upper.y) * slope, to: upper.x + (end - upper.y) * slope, height: (end - y) * sign)
            y = end
        }
    }

    /// Adds the part of an edge in one row, pixel by pixel across it.
    private mutating func addRow(_ row: Int, from: Double, to: Double, height: Double) {
        let low = min(max(min(from, to), 0), Double(width)), high = min(max(max(from, to), 0), Double(width))
        let start = row * (width + 1)
        func put(_ column: Int, _ share: Double, middle: Double) {
            // Right of the edge the whole share is inside; in its own pixel,
            // what is right of the edge's middle.
            let column = min(column, width)
            changes[start + column] += Float(share * (1 - middle))
            if column < width { changes[start + column + 1] += Float(share * middle) }
        }
        guard high > low else { return put(Int(low), height, middle: low - Double(Int(low))) }
        var x = low
        while x < high {
            let column = Int(x), end = min(Double(column + 1), high)
            put(column, height * (end - x) / (high - low), middle: (x + end) / 2 - Double(column))
            x = end
        }
    }
}
