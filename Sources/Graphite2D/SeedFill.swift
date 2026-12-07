// The fills behind SeedFill and CalcMask, and their color forms: which pixels
// paint poured at a point reaches, and which it can't reach from outside.
// Paint moves up, down, left and right, never diagonally.

/// A rectangle of pixels, each filled or not, row after row.
public struct FillMask: Hashable, Sendable {

    public let width: Int
    public let height: Int
    public private(set) var bits: [Bool]

    private init(width: Int, height: Int) {
        self.width = max(0, width)
        self.height = max(0, height)
        bits = [Bool](repeating: false, count: self.width * self.height)
    }

    public subscript(column: Int, row: Int) -> Bool {
        guard column >= 0, row >= 0, column < width, row < height else { return false }
        return bits[row * width + column]
    }

    /// SeedFill: the pixels paint reaches from `column`, `row` without
    /// crossing the boundary. A seed outside the rectangle reaches nothing.
    /// One on the boundary does as Mac OS 9.2.2 did: in the first row it is
    /// painted and the paint spreads from it, and below that the paint starts
    /// at the pixel to its right.
    public static func seeded(width: Int, height: Int, column: Int, row: Int,
                              isBoundary: (_ column: Int, _ row: Int) -> Bool) -> FillMask {
        var mask = FillMask(width: width, height: height)
        guard column >= 0, row >= 0, column < mask.width, row < mask.height else { return mask }
        if !isBoundary(column, row) {
            mask.pour(from: [(column, row)], isBoundary: isBoundary)
        } else if row == 0 {
            mask.pour(from: [(column, row)]) { $0 == column && $1 == row ? false : isBoundary($0, $1) }
        } else {
            mask.pour(from: [(column + 1, row)], isBoundary: isBoundary)
        }
        return mask
    }

    /// CalcMask: the boundary, and the pixels paint poured around the
    /// rectangle's edges can't reach.
    public static func enclosed(width: Int, height: Int,
                                isBoundary: (_ column: Int, _ row: Int) -> Bool) -> FillMask {
        var outside = FillMask(width: width, height: height)
        var edges: [(Int, Int)] = []
        for column in 0 ..< outside.width where outside.height > 0 {
            edges.append((column, 0))
            edges.append((column, outside.height - 1))
        }
        for row in 0 ..< outside.height where outside.width > 0 {
            edges.append((0, row))
            edges.append((outside.width - 1, row))
        }
        outside.pour(from: edges, isBoundary: isBoundary)
        for index in outside.bits.indices { outside.bits[index].toggle() }
        return outside
    }

    private mutating func pour(from seeds: [(Int, Int)], isBoundary: (Int, Int) -> Bool) {
        var pending = seeds
        while let (column, row) = pending.popLast() {
            guard column >= 0, row >= 0, column < width, row < height,
                  !bits[row * width + column], !isBoundary(column, row) else { continue }
            bits[row * width + column] = true
            pending.append((column - 1, row))
            pending.append((column + 1, row))
            pending.append((column, row - 1))
            pending.append((column, row + 1))
        }
    }
}
