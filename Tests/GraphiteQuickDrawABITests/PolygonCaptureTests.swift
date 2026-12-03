import Testing
import Foundation
import CQuickDraw
@testable import GraphiteQuickDrawABI

private typealias CPattern = CQuickDraw.Pattern
private typealias CRect = CQuickDraw.Rect
private typealias CPoint = CQuickDraw.Point

private func rect(_ top: Int16, _ left: Int16, _ bottom: Int16, _ right: Int16) -> CRect {
    CRect(top: top, left: left, bottom: bottom, right: right)
}

/// Points as h, v pairs.
private let triangle: [Int16] = [2, 2, 30, 8, 10, 28, 2, 2]
private let arrow: [Int16] = [34, 2, 62, 16, 34, 30, 44, 16, 34, 2]
private let star: [Int16] = [16, 1, 25, 30, 2, 12, 30, 12, 7, 30, 16, 1]
private let bowtie: [Int16] = [34, 4, 60, 27, 60, 4, 34, 27, 34, 4]
private let openShape: [Int16] = [3, 3, 28, 5, 20, 27]
private let sliver: [Int16] = [36, 3, 61, 6, 36, 5, 36, 3]
private let slope: [Int16] = [36, 10, 59, 13, 50, 31, 41, 22, 36, 10]
private let box: [Int16] = [2, 2, 12, 2, 12, 10, 2, 10, 2, 2]

/// PolygonCapture.c's calls, made through the C API: a port over a 64 by 32
/// bitmap, and the lines the probe wrote.
private final class Probe {
    let port = UnsafeMutablePointer<GrafPort>.allocate(capacity: 1)
    let pixels = UnsafeMutablePointer<UInt8>.allocate(capacity: 8 * 32)
    var lines: [String] = []
    var half = CPattern()

    init() {
        port.initialize(to: GrafPort())
        pixels.initialize(repeating: 0, count: 8 * 32)
        withUnsafeMutableBytes(of: &half.pat) { $0.copyBytes(from: [0xAA, 0x55, 0xAA, 0x55, 0xAA, 0x55, 0xAA, 0x55] as [UInt8]) }
        OpenPort(port)
    }

    deinit {
        ClosePort(port)
        port.deallocate()
        pixels.deallocate()
    }

    func plain() {
        pixels.update(repeating: 0, count: 8 * 32)
        InitPort(port)
        var bounds = rect(0, 0, 32, 64)
        var bits = BitMap(baseAddr: UnsafeMutableRawPointer(pixels).assumingMemoryBound(to: CChar.self),
                          rowBytes: 8, bounds: bounds)
        SetPortBits(&bits)
        port.pointee.portRect = bounds
        RectRgn(port.pointee.visRgn, &bounds)
    }

    func picture(_ label: String) {
        var line = "\(label) ->"
        for row in 0 ..< 32 {
            line += " " + (0 ..< 8).map { String(format: "%02X", pixels[row * 8 + $0]) }.joined()
        }
        lines.append(line)
    }

    func state(_ label: String) {
        let error = QDError()
        let inked = (0 ..< 8 * 32).reduce(0) { $0 + pixels[$1].nonzeroBitCount }
        let record = port.pointee
        lines.append("\(label) -> pnVis \(record.pnVis), pen (\(record.pnLoc.v),\(record.pnLoc.h)), "
            + "polySave \(record.polySave == nil ? 0 : 1), rgnSave \(record.rgnSave == nil ? 0 : 1), "
            + "inked \(inked), QDError \(error)")
    }

    private func words(_ label: String, _ block: UnsafeRawPointer, _ size: Int) {
        let data = block.bindMemory(to: UInt16.self, capacity: size / 2)
        lines.append("\(label) -> size \(size) words" + (0 ..< size / 2).map { String(format: " %04X", data[$0]) }.joined())
    }

    func words(_ label: String, polygon: PolyHandle) {
        words(label, UnsafeRawPointer(polygon.pointee!), Int(polygon.pointee!.pointee.polySize))
    }

    func words(_ label: String, region: RgnHandle) {
        words(label, UnsafeRawPointer(region.pointee!), Int(region.pointee!.pointee.rgnSize))
    }

    func path(_ points: [Int16]) {
        MoveTo(points[0], points[1])
        for i in stride(from: 2, to: points.count, by: 2) { LineTo(points[i], points[i + 1]) }
    }

    func polygon(_ points: [Int16]) -> PolyHandle {
        let poly = OpenPoly()!
        path(points)
        ClosePoly()
        return poly
    }

    /// A polygon of what `body` calls, written out and freed.
    func recorded(_ label: String, _ body: () -> Void) {
        plain()
        let poly = OpenPoly()!
        body()
        ClosePoly()
        words(label, polygon: poly)
        KillPoly(poly)
    }

    func records() {
        var small = rect(2, 2, 8, 8)

        plain(); MoveTo(5, 7)
        state("before OpenPoly")
        var poly = OpenPoly()!
        state("after OpenPoly")
        LineTo(20, 9)
        state("after a LineTo in a polygon")
        ClosePoly()
        state("after ClosePoly")
        words("polygon of one LineTo from the pen", polygon: poly)
        KillPoly(poly)

        recorded("polygon of nothing") {}
        recorded("polygon of a MoveTo") { MoveTo(9, 9) }

        plain()
        poly = polygon(triangle)
        words("triangle", polygon: poly)
        state("after the triangle")
        OffsetPoly(poly, 3, -5)
        words("triangle offset 3,-5", polygon: poly)
        KillPoly(poly)

        recorded("polygon with a MoveTo in it") {
            MoveTo(2, 2); LineTo(10, 2); MoveTo(20, 20); LineTo(30, 22); LineTo(24, 30)
        }
        recorded("polygon of Line calls") { MoveTo(4, 4); Line(6, 0); Line(0, 6); Line(0, 0) }

        plain()
        poly = OpenPoly()!; FrameRect(&small); PaintRect(&small); MoveTo(3, 3); LineTo(9, 4); ClosePoly()
        words("polygon with FrameRect and PaintRect in it", polygon: poly)
        state("after drawing rectangles in a polygon")
        KillPoly(poly)

        plain()
        poly = OpenPoly()!; ShowPen(); path(triangle); state("polygon open, after ShowPen and lines")
        ClosePoly(); state("after ClosePoly of that")
        words("triangle with ShowPen", polygon: poly)
        KillPoly(poly)

        plain(); MoveTo(5, 7)
        OpenRgn()
        state("after OpenRgn")
        path(triangle)
        state("after lines in a region")
        var region = NewRgn()!
        CloseRgn(region)
        state("after CloseRgn")
        words("region of the triangle", region: region)
        DisposeRgn(region)

        plain()
        OpenRgn(); ShowPen(); path(triangle); state("region open, after ShowPen and lines")
        region = NewRgn()!
        CloseRgn(region)
        state("after CloseRgn of that")
        DisposeRgn(region)
    }

    func drawingPolygons() {
        for (name, first, second) in [("triangle and arrow", triangle, arrow), ("star and bowtie", star, bowtie),
                                      ("open and sliver", openShape, sliver)] {
            let one = polygon(first), two = polygon(second)
            plain(); PaintPoly(one); PaintPoly(two); picture("PaintPoly \(name)")
            plain(); FramePoly(one); FramePoly(two); picture("FramePoly \(name)")
            KillPoly(one)
            KillPoly(two)
        }
        let one = polygon(slope), two = polygon(box)
        plain(); PaintPoly(one); PaintPoly(two); picture("PaintPoly slope and box")
        plain(); PenSize(3, 2); FramePoly(one); FramePoly(two); picture("FramePoly slope and box, pen 3x2")
        state("after FramePoly")
        plain(); FillPoly(one, &half); BackPat(&half); ErasePoly(two); picture("FillPoly slope and ErasePoly box")
        plain(); PaintRect(&port.pointee.portRect); InvertPoly(one); ErasePoly(two); picture("InvertPoly and ErasePoly on black")
        plain(); PenPat(&half); PenMode(10); PaintPoly(one); PaintPoly(one); PaintPoly(two); picture("PaintPoly with a pattern in patXor")
        plain(); HidePen(); PaintPoly(one); FillPoly(two, &half); ShowPen(); picture("PaintPoly and FillPoly with the pen hidden")
        KillPoly(one)
        KillPoly(two)
    }

    func mapping() {
        let values: [Int16] = [-7, -1, 0, 1, 2, 3, 5, 7, 11, 100]
        let frames: [(CRect, CRect)] = [
            (rect(0, 0, 10, 10), rect(0, 0, 25, 25)),
            (rect(0, 0, 10, 10), rect(0, 0, 3, 3)),
            (rect(2, 4, 12, 24), rect(100, 200, 107, 233)),
            (rect(0, 0, 10, 10), rect(10, 10, 0, 0)),
            (rect(0, 0, 0, 0), rect(0, 0, 5, 5)),
        ]
        for (f, frame) in frames.enumerated() {
            var (from, to) = frame
            for value in values {
                var point = CPoint(v: value, h: value)
                MapPt(&point, &from, &to)
                lines.append("MapPt \(value) frames \(f) -> (\(point.v),\(point.h))")
                point = CPoint(v: value, h: value)
                ScalePt(&point, &from, &to)
                lines.append("ScalePt \(value) frames \(f) -> (\(point.v),\(point.h))")
            }
            var r = rect(1, 3, 7, 9)
            let poly = polygon(triangle)
            let region = NewRgn()!, other = NewRgn()!
            MapRect(&r, &from, &to)
            lines.append("MapRect frames \(f) -> (\(r.top),\(r.left),\(r.bottom),\(r.right))")
            MapPoly(poly, &from, &to)
            words("MapPoly frames \(f)", polygon: poly)
            SetRectRgn(region, 1, 1, 6, 5)
            MapRgn(region, &from, &to)
            words("MapRgn of a rectangle frames \(f)", region: region)
            SetRectRgn(region, 1, 1, 6, 5)
            SetRectRgn(other, 4, 3, 9, 9)
            UnionRgn(region, other, region)
            MapRgn(region, &from, &to)
            words("MapRgn of two rectangles frames \(f)", region: region)
            DisposeRgn(region)
            DisposeRgn(other)
            KillPoly(poly)
        }
    }
}

extension QuickDrawTests {

    /// Polygons, region recording and mapping, compared with what Mac OS
    /// 9.2.2 did (ReferenceTests/Retro68/PolygonCapture.c).
    @Suite struct PolygonCaptureTests {

        private static let capture: [String: String] = {
            let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
                .deletingLastPathComponent().deletingLastPathComponent()
            let data = try! Data(contentsOf: root.appendingPathComponent("ReferenceTests/Retro68/Polygon-macos-9.2.2-ppc.txt"))
            var lines: [String: String] = [:]
            for line in String(decoding: data, as: UTF8.self).split(separator: "\r").map(String.init) {
                if let arrow = line.range(of: " -> ") { lines[String(line[..<arrow.lowerBound])] = line }
            }
            return lines
        }()

        /// Mapping into an inverted rectangle (frames 3), which Graphite
        /// doesn't reproduce. A line that starts to match fails the test, to
        /// be taken off the list.
        private static let knownDifferences: Set<String> = Set(
            [-7, -1, 1, 2, 3, 5, 7, 11, 100].map { "MapPt \($0) frames 3" }
                + ["MapRect", "MapRgn of a rectangle", "MapRgn of two rectangles"].map { "\($0) frames 3" })

        @Test func doesWhatMacOSDid() {
            let probe = Probe()
            probe.records()
            probe.drawingPolygons()
            probe.mapping()
            #expect(probe.lines.count == Self.capture.count)
            for line in probe.lines {
                let label = String(line[..<line.range(of: " -> ")!.lowerBound])
                #expect((Self.capture[label] == line) != Self.knownDifferences.contains(label), "\(label)")
            }
        }
    }
}
