import Testing
import GraphiteCore
import Graphite2D

/// What HIShape does on macOS 27.0.1, called through its public functions with the same shapes.
@Suite struct ShapeTests {

    let a = Shape(ShapeRectangle(x: 0, y: 0, width: 10, height: 10))
    let b = Shape(ShapeRectangle(x: 5, y: 5, width: 10, height: 10))
    /// A rectangle with fractions: its whole pixels are 0, 0 to 11, 5.
    let f = Shape(ShapeRectangle(x: 0.25, y: 0.5, width: 10.5, height: 3.75))

    private func list(_ shape: Shape) -> [[Double]] { shape.rectangles().map { [$0.x, $0.y, $0.width, $0.height] } }

    private func bounds(_ shape: Shape) -> [Double] { [shape.bounds.x, shape.bounds.y, shape.bounds.width, shape.bounds.height] }

    private func rectangle(_ x: Double, _ y: Double, _ width: Double, _ height: Double) -> Shape {
        Shape(ShapeRectangle(x: x, y: y, width: width, height: height))
    }

    @Test func rectanglesAsGiven() {
        #expect(list(f) == [[0.25, 0.5, 10.5, 3.75]])
        #expect(!f.isEmpty && f.isRectangular)
        let backwards = rectangle(10, 10, -5, -6)
        #expect(bounds(backwards) == [10, 10, -5, -6] && !backwards.isEmpty)
        #expect(backwards.contains(x: 5.5, y: 4.5) && !backwards.contains(x: 5, y: 3.9) && !backwards.contains(x: 10, y: 10))
        let line = rectangle(10, 10, 0, 6)
        #expect(line.isEmpty && line.isRectangular && list(line) == [[10, 10, 0, 6]])
        #expect(Shape().isEmpty && Shape().isRectangular && list(Shape()) == [[0, 0, 0, 0]])
        #expect(list(f.wholePixels) == [[0, 0, 11, 5]])
    }

    @Test func combining() {
        #expect(list(a.union(b)) == [[0, 0, 10, 5], [0, 5, 15, 5], [5, 10, 10, 5]])
        #expect(list(a.intersection(b)) == [[5, 5, 5, 5]])
        #expect(list(a.subtracting(b)) == [[0, 0, 10, 5], [0, 5, 5, 5]])
        let x = a.symmetricDifference(b)
        #expect(list(x) == [[0, 0, 10, 5], [0, 5, 5, 5], [10, 5, 5, 5], [5, 10, 10, 5]])
        #expect(!x.isRectangular && !x.isEmpty && bounds(x) == [0, 0, 15, 15])
        #expect(x.rectangles(fromBottom: true).map(\.y) == [10, 5, 5, 0] && x.rectangles(fromBottom: true).map(\.x) == [5, 0, 10, 0])
        #expect(x.rectangles(fromRight: true).map(\.x) == [0, 10, 0, 5])
        #expect(list(x.union(rectangle(0, 0, 15, 15))) == [[0, 0, 15, 15]])
    }

    @Test func wholePixels() {
        let g = rectangle(5.5, 1.25, 10.5, 10.5)
        #expect(list(f.union(g)) == [[0, 0, 11, 1], [0, 1, 16, 4], [5, 5, 11, 7]])
        #expect(list(f.intersection(g)) == [[5, 1, 6, 4]])
        #expect(list(f.symmetricDifference(g)) == [[0, 0, 11, 1], [0, 1, 5, 4], [11, 1, 5, 4], [5, 5, 11, 7]])
        #expect(list(rectangle(0.5, 0, 1, 1).union(rectangle(1.5, 0, 1, 1))) == [[0, 0, 3, 1]])
        #expect(list(rectangle(10, 10, -5, -6).union(rectangle(0, 0, 7, 7))) == [[0, 0, 7, 4], [0, 4, 10, 3], [5, 7, 5, 3]])
        #expect(list(rectangle(-1e6, -1e6, 10, 10).union(rectangle(1e6, 1e6, 10, 10))) == [[-1e6, -1e6, 10, 10], [1e6, 1e6, 10, 10]])
        let endless = rectangle(-.greatestFiniteMagnitude / 2, -.greatestFiniteMagnitude / 2, .greatestFiniteMagnitude, .greatestFiniteMagnitude)
        #expect(list(endless.intersection(f)) == [[0, 0, 0, 0]])
        #expect(list(rectangle(.infinity, .infinity, 0, 0).union(f)) == [[0, 0, 11, 5]])
    }

    @Test func nothingLeft() {
        #expect(list(f.union(Shape())) == [[0, 0, 11, 5]] && list(Shape().symmetricDifference(f)) == [[0, 0, 11, 5]])
        #expect(list(f.intersection(Shape())) == [[0, 0, 0, 0]] && list(Shape().subtracting(f)) == [[0, 0, 0, 0]])
        for empty in [f.subtracting(f), f.symmetricDifference(f), f.intersection(rectangle(100, 100, 5, 5))] {
            #expect(empty.isEmpty && empty.isRectangular && list(empty) == [] && bounds(empty) == [0, 0, 0, 0])
        }
    }

    @Test func points() {
        #expect(a.contains(x: 0, y: 0) && a.contains(x: 9.99, y: 0) && !a.contains(x: 0, y: 10) && !a.contains(x: -0.5, y: 0))
        #expect(f.contains(x: 0.3, y: 0.6) && !f.contains(x: 0.1, y: 0.6) && !f.contains(x: 10.8, y: 1))
        let x = a.symmetricDifference(b)
        let points = [(9.9, 4.9), (9.9, 5.1), (5, 5), (4.99, 5), (-0.5, 0), (14.9, 14.9), (15, 15), (10.5, 5.5), (1, 5)]
        #expect(points.map { x.contains(x: $0.0, y: $0.1) } == [true, false, false, true, true, true, false, true, true])
    }

    @Test func intersecting() {
        func meets(_ shape: Shape, _ x: Double, _ y: Double, _ width: Double, _ height: Double) -> Bool {
            shape.intersects(ShapeRectangle(x: x, y: y, width: width, height: height))
        }
        #expect(!meets(a, 10, 0, 5, 5) && meets(a, 9.5, 0, 5, 5) && meets(a, 5, 5, 0, 0) && meets(a, 11, 5, 0, 2))
        #expect(!meets(f, 10.8, 1, 5, 5) && !meets(f, 0, 0, 0.2, 0.4))
        let x = a.symmetricDifference(b), nothing = Shape(), line = rectangle(10, 10, 0, 6)
        #expect(!meets(x, 5, 5, 5, 5) && meets(x, 4.9, 5, 5, 5) && !meets(x, 6, 6, 2, 2))
        #expect(meets(nothing, 0, 0, 5, 5) && !meets(nothing, -2, -2, 2, 2) && !meets(nothing, 1, 1, 2, 2))
        #expect(meets(line, 5, 5, 10, 10) && meets(line, 10, 0, 10, 20))
    }

    @Test func moving() {
        let x = a.symmetricDifference(b)
        #expect(list(x.offsetBy(dx: 1.5, dy: -2)) == [[1, -2, 10, 5], [1, 3, 5, 5], [11, 3, 5, 5], [6, 8, 10, 5]])
        #expect(bounds(x.offsetBy(dx: -1.5, dy: -1.9)) == [-1, -1, 15, 15])
        #expect(list(f.offsetBy(dx: 0.5, dy: -1.25)) == [[0, -1, 11, 5]])
        #expect(list(Shape().offsetBy(dx: 3, dy: 3)) == [[3, 3, 0, 0]])
        // Far past what a coordinate can be, without trouble.
        #expect(!x.offsetBy(dx: 1e300, dy: -.infinity).offsetBy(dx: 1e300, dy: -1e300).isEmpty)
        #expect(!x.insetBy(dx: -1e300, dy: -1e300).insetBy(dx: -1e9, dy: -1e9).isEmpty)
    }

    @Test(arguments: [
        (1.0, 1.0, [[1, 1, 8, 3], [1, 4, 3, 2], [1, 6, 3, 3], [11, 6, 3, 3], [11, 9, 3, 2], [6, 11, 8, 3]]),
        (-1, -1, [[-1, -1, 12, 5], [-1, 4, 17, 2], [-1, 6, 7, 3], [9, 6, 7, 3], [-1, 9, 17, 2], [4, 11, 12, 5]]),
        (2.5, 0, [[2, 0, 6, 5], [2, 5, 1, 5], [12, 5, 1, 5], [7, 10, 6, 5]]),
        (0, 2.5, [[0, 2, 10, 1], [0, 3, 5, 4], [0, 7, 5, 1], [10, 7, 5, 1], [10, 8, 5, 4], [5, 12, 10, 1]]),
        (3, -1, [[3, -1, 4, 7], [8, 9, 4, 7]]),
        (-5, 2, [[-5, 2, 20, 5], [-5, 7, 25, 1], [0, 8, 20, 5]]),
        (-1.9, -0.9, [[-1, 0, 12, 5], [-1, 5, 7, 5], [9, 5, 7, 5], [4, 10, 12, 5]]),
        (6, 6, []), (5, 0, []),
    ] as [(Double, Double, [[Double]])])
    func insets(_ dx: Double, _ dy: Double, _ expected: [[Double]]) {
        // macOS gives a band's rows apart where the band above ends; they are one area here, so areas are compared.
        let inset = a.symmetricDifference(b).insetBy(dx: dx, dy: dy)
        let area = expected.reduce(Shape()) { $0.union(rectangle($1[0], $1[1], $1[2], $1[3])) }
        #expect(inset.isEmpty ? expected.isEmpty : inset == area)
        if expected.isEmpty { #expect(bounds(inset) == [7, 7, 0, 0] && list(inset) == []) }
    }

    @Test func rectangleInsets() {
        #expect(list(f.insetBy(dx: 0.5, dy: 0.25)) == [[0, 0, 11, 5]] && list(f.insetBy(dx: -0.5, dy: -1.25)) == [[0, -1, 11, 7]])
        #expect(bounds(f.insetBy(dx: 6, dy: 1)) == [5, 2, 0, 0] && list(f.insetBy(dx: 6, dy: 1)) == [])
        #expect(list(a.insetBy(dx: 5, dy: 5)) == [[5, 5, 0, 0]] && list(a.insetBy(dx: 5, dy: 2)) == [[5, 2, 0, 6]])
        #expect(list(Shape().insetBy(dx: -2, dy: -2)) == [[-2, -2, 4, 4]])
        #expect(list(rectangle(10, 10, 0, 6).insetBy(dx: -1, dy: 1)) == [[9, 11, 2, 4]])
    }

    @Test func equality() {
        #expect(f == rectangle(0, 0, 11, 5) && rectangle(10, 10, 0, 6) != Shape())
        #expect(a.symmetricDifference(b) == b.symmetricDifference(a) && a.union(b) != a)
        #expect(Shape(a.union(b).region) == a.union(b))
    }
}
