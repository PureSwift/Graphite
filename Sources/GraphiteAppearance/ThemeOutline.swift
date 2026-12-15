// A shape described by the rows where its sides move, from a box's edges.

import GraphiteCore
import Graphite2D

/// Whole-pixel edges, wide enough that nothing overflows on the way.
struct ThemeBox: Hashable {
    var top: Int
    var left: Int
    var bottom: Int
    var right: Int

    init(_ top: Int, _ left: Int, _ bottom: Int, _ right: Int) {
        self.top = top
        self.left = left
        self.bottom = bottom
        self.right = right
    }

    init(_ rect: Rect) {
        self.init(Int(rect.top), Int(rect.left), Int(rect.bottom), Int(rect.right))
    }

    var height: Int { bottom - top }
    var width: Int { right - left }

    var rect: Rect {
        func clamp(_ value: Int) -> Int16 { Int16(clamping: value) }
        return Rect(top: clamp(top), left: clamp(left), bottom: clamp(bottom), right: clamp(right))
    }

    /// Each edge moved by so much, down and to the right for positive ones.
    func moved(_ top: Int, _ left: Int, _ bottom: Int, _ right: Int) -> ThemeBox {
        ThemeBox(self.top + top, self.left + left, self.bottom + bottom, self.right + right)
    }

    func outset(_ distance: Int) -> ThemeBox { moved(-distance, -distance, distance, distance) }

    func union(_ other: ThemeBox) -> ThemeBox {
        ThemeBox(min(top, other.top), min(left, other.left), max(bottom, other.bottom), max(right, other.right))
    }

    /// Across its diagonal, to lay a horizontal bar's shape down a vertical
    /// one.
    var transposed: ThemeBox { ThemeBox(left, top, right, bottom) }
}

/// Where a shape's sides are from a row down to the next one's: `row` rows
/// below the box's top, or above its bottom if it is negative, and that far
/// in from each side.
struct ThemeStep {
    var row: Int
    var left: Int
    var right: Int

    init(_ row: Int, _ left: Int, _ right: Int) {
        self.row = row
        self.left = left
        self.right = right
    }

    init(_ row: Int, _ inset: Int) { self.init(row, inset, inset) }
}

extension Region {

    /// The shape in a box. Rows before the first step are outside it.
    init(box: ThemeBox, steps: [ThemeStep]) {
        func row(_ step: ThemeStep) -> Int { step.row < 0 ? box.bottom + step.row : box.top + step.row }
        self.init()
        for (index, step) in steps.enumerated() {
            let next = index + 1 < steps.count ? row(steps[index + 1]) : box.bottom
            self = union(Region(rect: ThemeBox(row(step), box.left + step.left, next, box.right - step.right).rect))
        }
    }

    /// The shape with rows for columns.
    var transposed: Region {
        rectangles.reduce(into: Region()) { $0 = $0.union(Region(rect: ThemeBox($1).transposed.rect)) }
    }
}
