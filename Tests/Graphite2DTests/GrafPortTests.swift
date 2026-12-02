import Testing
import Foundation
import GraphiteCore
import Graphite2D

private typealias Port = Graphite2D.Port

/// A port's fields after each call, replayed against what Mac OS 9.2.2 gave
/// (ReferenceTests/Retro68, GrafPortCapture.c).
@Suite struct GrafPortTests {

    private static let capture: [String] = {
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
            .deletingLastPathComponent().deletingLastPathComponent()
        let data = try! Data(contentsOf: root.appendingPathComponent("ReferenceTests/Retro68/GrafPort-macos-9.2.2-ppc.txt"))
        return String(decoding: data, as: UTF8.self).split(separator: "\r").map(String.init)
    }()

    private func line(_ label: String) -> String {
        Self.capture.first { $0.hasPrefix(label + " -> ") }!
    }

    /// The numbers in the parentheses after a key.
    private func numbers(_ text: String, after key: String) -> [Int16] {
        let start = text.range(of: key)!.upperBound
        let rest = text[start...]
        let open = rest.firstIndex(of: "(")!, close = rest.firstIndex(of: ")")!
        return rest[rest.index(after: open) ..< close].split(separator: ",").map { Int16($0)! }
    }

    private func value(_ text: String, _ key: String) -> Int {
        let start = text.range(of: " \(key) ")!.upperBound
        return Int(text[start...].prefix { $0 != " " })!
    }

    private func rect(_ numbers: [Int16]) -> Rect {
        Rect(top: numbers[0], left: numbers[1], bottom: numbers[2], right: numbers[3])
    }

    /// Checks a port against the captured line's fields.
    private func check(_ port: Port, _ label: String, sourceLocation: SourceLocation = #_sourceLocation) {
        let text = line(label)
        #expect(port.pixelBounds == rect(numbers(text, after: "bounds ")), "\(label) bounds", sourceLocation: sourceLocation)
        #expect(port.portRect == rect(numbers(text, after: "portRect ")), "\(label) portRect", sourceLocation: sourceLocation)
        #expect(port.visibleRegion.bounds == rect(numbers(text, after: "visRgn size 10 box ")), "\(label) visRgn", sourceLocation: sourceLocation)
        #expect(port.clipRegion.bounds == rect(numbers(text, after: "clipRgn size 10 box ")), "\(label) clipRgn", sourceLocation: sourceLocation)
        let loc = numbers(text, after: "pnLoc "), size = numbers(text, after: "pnSize ")
        #expect(port.pen.location == Point(v: loc[0], h: loc[1]), "\(label) pnLoc", sourceLocation: sourceLocation)
        #expect(port.pen.size == Point(v: size[0], h: size[1]), "\(label) pnSize", sourceLocation: sourceLocation)
        #expect(Int(port.pen.mode.rawValue) == value(text, "pnMode"), "\(label) pnMode", sourceLocation: sourceLocation)
        #expect(Int(port.pen.visibility) == value(text, "pnVis"), "\(label) pnVis", sourceLocation: sourceLocation)
        #expect(Int(port.text.font) == value(text, "txFont"), "\(label) txFont", sourceLocation: sourceLocation)
        #expect(Int(Int8(bitPattern: port.text.face)) == value(text, "txFace"), "\(label) txFace", sourceLocation: sourceLocation)
        #expect(Int(port.text.mode.rawValue) == value(text, "txMode"), "\(label) txMode", sourceLocation: sourceLocation)
        #expect(Int(port.text.size) == value(text, "txSize"), "\(label) txSize", sourceLocation: sourceLocation)
        #expect(Int(port.text.spaceExtra.rawValue) == value(text, "spExtra"), "\(label) spExtra", sourceLocation: sourceLocation)
    }

    @Test func fieldsAfterEachCall() {
        let box = Rect(top: 0, left: 0, bottom: 16, right: 32)
        let port = Port(pixels: PixelBuffer(bounds: box, format: .argb32))
        port.clip(to: box)
        check(port, "after making the port 32 by 16")

        port.setOrigin(h: 10, v: 20)
        check(port, "SetOrigin 10,20")
        #expect(port.localToGlobal(.zero) == Point(v: -20, h: -10))
        #expect(port.globalToLocal(Point(v: 7, h: 5)) == Point(v: 27, h: 15))
        port.setOrigin(h: 0, v: 0)
        check(port, "SetOrigin 0,0")
        port.resize(width: 20, height: 10)
        check(port, "PortSize 20,10")
        port.move(toGlobalLeft: 3, top: 4)
        check(port, "MovePortTo 3,4")
        port.setOrigin(h: -5, v: -6)
        check(port, "SetOrigin -5,-6")
        port.setOrigin(h: 0, v: 0)
        port.move(toGlobalLeft: 3, top: 4)

        port.clip(to: Rect(top: 2, left: 3, bottom: 8, right: 12))
        check(port, "ClipRect 2,3,8,12")
        port.clip(to: Rect(top: -100, left: -100, bottom: 100, right: 100))
        check(port, "ClipRect larger than the port")
        port.clip(to: Rect(top: 2, left: 3, bottom: 8, right: 12))

        port.move(to: Point(v: 6, h: 5))
        check(port, "MoveTo 5,6")
        port.move(dh: 1, dv: 2)
        check(port, "Move 1,2")
        port.pen.size = Point(v: 4, h: 3)
        check(port, "PenSize 3,4")
        port.pen.size = Point(v: 0, h: 0)
        check(port, "PenSize 0,0")
        port.pen.size = Point(v: -3, h: -2)
        check(port, "PenSize -2,-3")
        port.pen.mode = TransferMode(rawValue: 10)
        check(port, "PenMode patXor")
        port.hidePen()
        check(port, "HidePen")
        port.hidePen()
        check(port, "HidePen again")
        port.showPen()
        check(port, "ShowPen")
        port.showPen()
        check(port, "ShowPen again")

        port.pen = PenState(location: port.pen.location)
        check(port, "PenNormal")
        port.text.font = 3
        check(port, "TextFont 3")
        port.text.face = 3
        check(port, "TextFace bold+italic")
        port.text.face = 0xFF
        check(port, "TextFace 0xFF")
        port.text.face = 0
        port.text.mode = .srcXor
        check(port, "TextMode srcXor")
        port.text.size = 12
        check(port, "TextSize 12")
        port.text.size = 0
        port.text.spaceExtra = Fixed(rawValue: 0x0001_8000)
        check(port, "SpaceExtra 1.5")
    }

    @Test func recordHasTheCapturedLayout() throws {
        var record = GrafPortRecord(baseAddress: 0x1000, rowBytes: 4, bounds: Rect(top: 0, left: 0, bottom: 16, right: 32))
        record.visibleRegion = 0x2000
        record.clipRegion = 0x2004
        record.pen.location = Point(v: 6, h: 5)
        record.pen.size = Point(v: 3, h: 4)
        record.pen.visibility = -1
        record.text.font = 3
        record.text.face = 3
        record.text.size = 12
        record.text.spaceExtra = Fixed(rawValue: 0x0001_8000)
        record.foreColor = 205
        let bytes = record.bytes
        #expect(bytes.count == 108)
        // device, baseAddr, rowBytes, bounds, portRect, visRgn, clipRgn: Inside Macintosh's offsets.
        #expect(Array(bytes[2 ..< 6]) == [0, 0, 0x10, 0])
        #expect(Array(bytes[16 ..< 24]) == [0, 0, 0, 0, 0, 16, 0, 32])
        #expect(Array(bytes[24 ..< 32]) == [0, 0, 0x20, 0, 0, 0, 0x20, 4])
        #expect(Array(bytes[48 ..< 56]) == [0, 6, 0, 5, 0, 3, 0, 4])
        #expect(Array(bytes[66 ..< 80]) == [0xFF, 0xFF, 0, 3, 3, 0, 0, 1, 0, 12, 0, 1, 0x80, 0])
        #expect(Array(bytes[80 ..< 84]) == [0, 0, 0, 205])
        #expect(try GrafPortRecord(bytes: bytes) == record)
        #expect(throws: MacError.parameter) { try GrafPortRecord(bytes: Array(bytes.prefix(107))) }
    }

    @Test func aPortAndItsRecordAgree() throws {
        let port = Port(pixels: PixelBuffer(bounds: Rect(top: 0, left: 0, bottom: 16, right: 32), format: .argb32))
        port.setOrigin(h: 4, v: 5)
        port.text.font = 3
        port.pen.visibility = -2
        var record = GrafPortRecord(baseAddress: 0x1000, rowBytes: 4, bounds: .zero)
        port.store(in: &record)
        #expect(record.portRect == port.portRect && record.bounds == port.pixelBounds)
        #expect(record.baseAddress == 0x1000)
        let other = Port(portRect: .zero)
        other.apply(try GrafPortRecord(bytes: record.bytes))
        #expect(other.portRect == port.portRect && other.pixelBounds == port.pixelBounds)
        #expect(other.text.font == 3 && other.pen.visibility == -2)
        other.apply({ var r = record; r.foreColor = 205; return r }())
        #expect(other.foreColor == RGBColor(classic: 205))
    }
}
