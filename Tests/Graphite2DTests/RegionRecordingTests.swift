import Foundation
import Testing
import GraphiteCore
import Graphite2D

/// Lines of the Mac OS 9.2.2 capture (ReferenceTests/Retro68,
/// RegionRecording-macos-9.2.2-ppc.txt).
private let capture: [String] = {
    let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
        .deletingLastPathComponent().deletingLastPathComponent()
    let data = try! Data(contentsOf: root.appendingPathComponent("ReferenceTests/Retro68/RegionRecording-macos-9.2.2-ppc.txt"))
    return String(decoding: data, as: UTF8.self).split(separator: "\r").map(String.init)
}()

/// The region record the capture shows for a case, and the pen it left.
private func captured(_ label: String) -> (record: [UInt8], pen: Point)? {
    guard let line = capture.first(where: { $0.hasPrefix(label + " -> size") }),
          let bytes = line.range(of: "bytes:"), let pen = line.range(of: "pen (") else { return nil }
    let hex = line[bytes.upperBound...].filter { !$0.isWhitespace }
    let record = stride(from: 0, to: hex.count, by: 2).map { offset -> UInt8 in
        let start = hex.index(hex.startIndex, offsetBy: offset)
        return UInt8(hex[start ..< hex.index(start, offsetBy: 2)], radix: 16)!
    }
    let numbers = line[pen.upperBound...].prefix { $0 != ")" }.split(separator: ",").map { Int16($0)! }
    return (record, Point(v: numbers[1], h: numbers[0]))
}

@Suite struct RegionRecordingTests {

    private func port() throws -> Graphite2D.Port {
        let world = try GraphicsWorld(bounds: Rect(top: 0, left: 0, bottom: 16, right: 32), depth: 1)
        world.port.eraseAll()
        return world.port
    }

    private let a = Rect(top: 2, left: 2, bottom: 6, right: 6)
    private let b = Rect(top: 4, left: 4, bottom: 10, right: 10)

    /// Records what `draw` does between OpenRgn and CloseRgn, then checks it against the capture.
    private func check(_ label: String, draw: (Graphite2D.Port) -> Void) throws {
        let port = try port()
        port.beginRegion()
        draw(port)
        let region = try #require(port.endRegion())
        let expected = try #require(captured(label), "\(label)")
        #expect(region.record == expected.record, "\(label)")
        #expect(port.pen.location == expected.pen, "\(label)")
        #expect(port.openRegion == nil)
        // Nothing is drawn while a region is open.
        #expect(port.pixels?.color(at: Point(v: 3, h: 3)) == .white, "\(label)")
    }

    @Test func nothingRecorded() throws {
        try check("OpenRgn, CloseRgn") { _ in }
    }

    @Test func framedShapesRecordTheirRegions() throws {
        try check("FrameRect") { $0.perform(.frame, rect: a) }
        try check("FrameRect, FrameRect overlapping") { $0.perform(.frame, rect: a); $0.perform(.frame, rect: b) }
        try check("FrameRect of an empty rectangle") { $0.perform(.frame, rect: Rect(top: 5, left: 5, bottom: 5, right: 9)) }
        try check("FrameRect, pen 2x2") { $0.pen.size = Point(v: 2, h: 2); $0.perform(.frame, rect: a) }
        try check("FrameRect with the pen hidden") { $0.hidePen(); $0.perform(.frame, rect: a) }
        try check("FrameRgn") { $0.perform(.frame, region: Region(rect: a)) }
    }

    @Test func curvedShapes() throws {
        try check("FrameOval") { $0.perform(.frame, oval: b) }
        try check("FrameRoundRect 4,4") { $0.perform(.frame, roundRect: b, ovalWidth: 4, ovalHeight: 4) }
    }

    @Test func framedPolygon() throws {
        let triangle = Polygon(points: [Point(v: 2, h: 2), Point(v: 2, h: 8), Point(v: 8, h: 5), Point(v: 2, h: 2)])
        try check("FramePoly of a triangle") { $0.perform(.frame, polygon: triangle) }
    }

    @Test func anArcEnclosesNothing() throws {
        try check("FrameArc 0,90") { $0.perform(.frame, arc: b, startAngle: 0, arcAngle: 90) }
    }

    @Test func otherVerbsNeitherDrawNorRecord() throws {
        try check("PaintRect") { $0.perform(.paint, rect: a) }
        try check("EraseRect") { $0.perform(.erase, rect: a) }
        try check("InvertRect") { $0.perform(.invert, rect: a) }
        try check("FillRect black") { $0.perform(.fill(.black), rect: a) }
        try check("PaintOval") { $0.perform(.paint, oval: a) }
        try check("FrameRect then PaintRect") { $0.perform(.frame, rect: a); $0.perform(.paint, rect: b) }
    }

    @Test func aSecondOpenRgnStartsOver() throws {
        try check("second OpenRgn after FrameRect, then FrameRect, one CloseRgn") {
            $0.perform(.frame, rect: a)
            $0.beginRegion()
            $0.perform(.frame, rect: b)
        }
    }

    @Test func pathsOfLines() throws {
        try check("MoveTo, LineTo: one line") { $0.move(to: Point(v: 1, h: 1)); $0.line(to: Point(v: 1, h: 9)) }
        try check("open path of two lines") {
            $0.move(to: Point(v: 1, h: 1)); $0.line(to: Point(v: 1, h: 9)); $0.line(to: Point(v: 7, h: 9))
        }
        try check("closed triangle of lines") {
            $0.move(to: Point(v: 2, h: 2)); $0.line(to: Point(v: 2, h: 8))
            $0.line(to: Point(v: 8, h: 5)); $0.line(to: Point(v: 2, h: 2))
        }
    }

    @Test func closingWithNoneOpenIsNil() throws {
        #expect(try port().endRegion() == nil)
    }
}
