import Testing
import GraphiteCore
import Graphite2D

@Suite struct RegionRectanglesTests {

    private let region = Region(rect: Rect(top: 0, left: 0, bottom: 10, right: 30))
        .subtracting(Region(rect: Rect(top: 0, left: 10, bottom: 10, right: 20)))
        .union(Region(rect: Rect(top: 10, left: 1, bottom: 20, right: 2)))

    @Test(arguments: [
        ([.fromTop, .fromLeft], [0, 20, 1001]),
        ([.fromTop, .fromRight], [20, 0, 1001]),
        ([.fromBottom, .fromLeft], [1001, 0, 20]),
        ([.fromBottom, .fromRight], [1001, 20, 0]),
        ([], [0, 20, 1001]),
    ] as [(RegionDirection, [Int])])
    func order(_ direction: RegionDirection, _ corners: [Int]) {
        #expect(region.rectangles(from: direction).map { Int($0.top) * 100 + Int($0.left) } == corners)
    }

    /// SetOrigin(3, 0) and a pattern origin of (-3, 0) leave the pattern on
    /// the pixels it was on.
    @Test func patternOrigin() {
        func columns(_ origin: Int16, _ pattern: Int16) -> [Bool] {
            let bounds = Rect(top: 0, left: origin, bottom: 1, right: origin + 10)
            let pixels = PixelBuffer(bounds: bounds, format: .indexed(depth: 1))
            let port = Port(pixels: pixels)
            port.patternOrigin = Point(v: 0, h: pattern)
            port.perform(.fill(Pattern([UInt8](repeating: 0x80, count: 8))), rect: bounds)
            return (bounds.left ..< bounds.right).map { pixels.value(at: Point(v: 0, h: $0)) == 1 }
        }
        #expect(columns(0, 0) == columns(3, -3))
        #expect(columns(0, 0) != columns(3, 0))
        #expect(columns(0, 0).filter { $0 }.count == 2)
    }
}
