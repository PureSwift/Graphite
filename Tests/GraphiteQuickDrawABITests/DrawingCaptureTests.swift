import Testing
import Foundation
import CQuickDraw
@testable import GraphiteQuickDrawABI

private typealias CPattern = CQuickDraw.Pattern
private typealias CRect = CQuickDraw.Rect

private func pattern(_ rows: [UInt8]) -> CPattern {
    var pattern = CPattern()
    withUnsafeMutableBytes(of: &pattern.pat) { $0.copyBytes(from: rows) }
    return pattern
}

private func rect(_ top: Int16, _ left: Int16, _ bottom: Int16, _ right: Int16) -> CRect {
    CRect(top: top, left: left, bottom: bottom, right: right)
}

/// QuickDrawDrawingCapture.c's calls, made through the C API: a port over a 64
/// by 32 bitmap, and the lines the probe wrote.
private final class Probe {
    let port = UnsafeMutablePointer<GrafPort>.allocate(capacity: 1)
    let pixels = UnsafeMutablePointer<UInt8>.allocate(capacity: 8 * 32)
    var lines: [String] = []

    var dot = pattern([0x80, 0, 0, 0, 0, 0, 0, 0])
    var flag = pattern([0xF0, 0x80, 0x80, 0x80, 0, 0, 0, 0])
    var half = pattern([0xAA, 0x55, 0xAA, 0x55, 0xAA, 0x55, 0xAA, 0x55])

    init() {
        port.initialize(to: GrafPort())
        pixels.initialize(repeating: 0, count: 8 * 32)
        OpenPort(port)
    }

    deinit {
        ClosePort(port)
        port.deallocate()
        pixels.deallocate()
    }

    func picture(_ label: String) {
        var line = "\(label) ->"
        for row in 0 ..< 32 {
            line += " " + (0 ..< 8).map { String(format: "%02X", pixels[row * 8 + $0]) }.joined()
        }
        lines.append(line)
    }

    func record(_ label: String, _ result: Int16, _ region: RgnHandle) {
        let size = Int(UInt16(bitPattern: region.pointee!.pointee.rgnSize))
        let words = UnsafeRawPointer(region.pointee!).bindMemory(to: UInt16.self, capacity: size / 2)
        var line = "\(label) -> result \(result) size \(size) words"
        for index in 0 ..< size / 2 { line += " " + String(format: "%04X", words[index]) }
        lines.append(line)
    }

    func setup(_ bounds: CRect, _ portRect: CRect) {
        pixels.update(repeating: 0, count: 8 * 32)
        InitPort(port)
        var bits = BitMap(baseAddr: UnsafeMutableRawPointer(pixels).assumingMemoryBound(to: CChar.self),
                          rowBytes: 8, bounds: bounds)
        SetPortBits(&bits)
        port.pointee.portRect = portRect
        var visible = portRect
        RectRgn(port.pointee.visRgn, &visible)
    }

    func plain() {
        setup(rect(0, 0, 32, 64), rect(0, 0, 32, 64))
    }

    // Calls that take a rectangle, for rectangles written in place.
    func with(_ r: CRect, _ call: (UnsafeMutablePointer<CRect>) -> Void) {
        var r = r
        call(&r)
    }

    func alignment() {
        let all = rect(0, 0, 32, 64), inner = rect(3, 5, 29, 61)
        let shifted = rect(-3, -5, 29, 59), within = rect(0, 0, 26, 50), onward = rect(3, 5, 35, 69)
        plain(); with(all) { FillRect($0, &dot) }; picture("fill, bounds and portRect at 0,0")
        setup(all, inner); with(inner) { FillRect($0, &dot) }; picture("fill, portRect inside the bounds")
        setup(shifted, shifted); with(shifted) { FillRect($0, &dot) }; picture("fill, bounds at -3,-5")
        setup(shifted, within); with(within) { FillRect($0, &dot) }; picture("fill, bounds at -3,-5 and portRect at 0,0")
        plain(); SetOrigin(5, 3); with(port.pointee.portRect) { FillRect($0, &dot) }; picture("fill after SetOrigin 5,3")
        setup(onward, onward); with(onward) { FillRect($0, &dot) }; picture("fill, bounds at 3,5")
        setup(shifted, within); PenPat(&dot); with(within) { PaintRect($0) }; picture("paint, bounds at -3,-5 and portRect at 0,0")
        setup(shifted, within); BackPat(&dot); with(within) { EraseRect($0) }; picture("erase, bounds at -3,-5 and portRect at 0,0")
    }

    func shapes() {
        plain()
        for i in Int16(1) ... 8 {
            with(rect(1, (i * (i - 1)) / 2 + i, 1 + i, (i * (i - 1)) / 2 + 2 * i)) { PaintOval($0) }
        }
        picture("PaintOval 1x1 to 8x8")
        plain()
        for r in [rect(1, 1, 10, 10), rect(1, 12, 12, 23), rect(1, 25, 14, 38), rect(15, 1, 31, 17)] {
            with(r) { PaintOval($0) }
        }
        picture("PaintOval 9, 11, 13 and 16 square")
        plain(); with(rect(1, 1, 31, 63)) { PaintOval($0) }; picture("PaintOval 30x62")
        plain(); with(rect(0, 0, 31, 9)) { PaintOval($0) }; with(rect(3, 12, 12, 63)) { PaintOval($0) }
        picture("PaintOval tall and wide")
        plain(); with(rect(1, 1, 21, 31)) { FrameOval($0) }; PenSize(3, 2); with(rect(1, 33, 31, 63)) { FrameOval($0) }
        picture("FrameOval, pen 1x1 and 3 wide 2 high")

        plain(); with(rect(1, 1, 31, 31)) { PaintRoundRect($0, 8, 8) }; with(rect(1, 33, 31, 63)) { PaintRoundRect($0, 16, 10) }
        picture("PaintRoundRect 8,8 and 16,10")
        plain(); with(rect(1, 1, 31, 31)) { FrameRoundRect($0, 8, 8) }; PenSize(3, 2)
        with(rect(1, 33, 31, 63)) { FrameRoundRect($0, 16, 10) }
        picture("FrameRoundRect 8,8 and 16,10")
        plain(); with(rect(1, 1, 21, 41)) { PaintRoundRect($0, 100, 100) }; with(rect(1, 43, 21, 63)) { PaintRoundRect($0, 0, 0) }
        picture("PaintRoundRect corners 100 and 0")

        plain(); with(rect(0, 0, 31, 31)) { PaintArc($0, 0, 90) }; with(rect(0, 32, 31, 63)) { PaintArc($0, 45, 120) }
        picture("PaintArc 0,90 and 45,120")
        plain(); with(rect(0, 0, 31, 31)) { PaintArc($0, 0, -90) }; with(rect(2, 32, 22, 63)) { PaintArc($0, 0, 45) }
        picture("PaintArc 0,-90 and 0,45 not square")
        plain(); with(rect(1, 1, 31, 31)) { FrameArc($0, 0, 270) }; PenSize(3, 3); with(rect(1, 33, 31, 63)) { FrameArc($0, 90, 135) }
        picture("FrameArc 0,270 and 90,135")

        plain()
        func segment(_ a: Int16, _ b: Int16, _ c: Int16, _ d: Int16) { MoveTo(a, b); LineTo(c, d) }
        segment(16, 16, 31, 16); segment(16, 16, 31, 21); segment(16, 16, 30, 30); segment(16, 16, 21, 31)
        segment(16, 16, 12, 31); segment(16, 16, 1, 23); segment(16, 16, 1, 13); segment(16, 16, 9, 1)
        segment(16, 16, 23, 1); segment(36, 2, 62, 9); segment(62, 12, 36, 19); segment(36, 22, 39, 30)
        segment(45, 30, 42, 22); segment(50, 25, 50, 25)
        picture("LineTo, pen 1x1")
        plain(); PenSize(3, 2)
        segment(2, 2, 20, 9); segment(24, 2, 31, 24); segment(40, 20, 60, 3); segment(40, 26, 56, 26); segment(2, 28, 2, 14)
        picture("LineTo, pen 3 wide 2 high")

        plain()
        PenSize(3, 2); with(rect(1, 1, 11, 21)) { FrameRect($0) }
        PenSize(8, 8); with(rect(1, 24, 11, 34)) { FrameRect($0) }
        PenSize(0, 0); with(rect(1, 37, 11, 47)) { FrameRect($0); PaintRect($0) }
        PenSize(1, 1); with(rect(15, 1, 16, 21)) { FrameRect($0) }
        picture("FrameRect with pens 3x2, 8x8, 0x0 and a 1 high rectangle")

        let one = NewRgn()!, two = NewRgn()!
        with(rect(2, 2, 20, 30)) { RectRgn(one, $0) }
        with(rect(10, 16, 28, 44)) { RectRgn(two, $0) }
        UnionRgn(one, two, one)
        plain(); PenSize(2, 2); FrameRgn(one); picture("FrameRgn of two rectangles, pen 2x2")
        plain(); PaintRgn(one); XorRgn(one, two, one); InvertRgn(two); picture("PaintRgn then InvertRgn")
        DisposeRgn(one)
        DisposeRgn(two)

        plain()
        with(rect(8, 0, 24, 64)) { FillRect($0, &half) }
        PenPat(&flag)
        let columns: [Int16] = [1, 9, 17, 25, 33, 41, 49, 57, 64]
        for mode in 0 ..< 8 {
            PenMode(Int16(8 + mode))
            with(rect(2, columns[mode], 30, columns[mode + 1])) { PaintRect($0) }
        }
        picture("pen modes 8 to 15")
        plain(); with(rect(4, 4, 28, 40)) { PaintRect($0) }; with(rect(8, 24, 31, 60)) { InvertOval($0) }
        picture("InvertOval over a rectangle")
    }

    func backdrop() {
        plain()
        with(rect(0, 0, 32, 64)) { FillRect($0, &flag) }
        with(rect(6, 12, 22, 36)) { PaintOval($0) }
        BackPat(&half)
        MoveTo(3, 7)
    }

    func scroll(_ label: String, _ dh: Int16, _ dv: Int16) {
        let update = NewRgn()!
        defer { DisposeRgn(update) }
        with(rect(4, 8, 28, 56)) { ScrollRect($0, dh, dv, update) }
        picture(label)
        record("\(label), update region", 0, update)
        lines.append("\(label), pen -> (\(port.pointee.pnLoc.v),\(port.pointee.pnLoc.h))")
    }

    func scrolling() {
        backdrop(); picture("before scrolling")
        backdrop(); scroll("ScrollRect 5,3", 5, 3)
        backdrop(); scroll("ScrollRect -5,-3", -5, -3)
        backdrop(); scroll("ScrollRect 100,0", 100, 0)
        backdrop(); scroll("ScrollRect 0,0", 0, 0)
        backdrop(); with(rect(8, 16, 24, 48)) { ClipRect($0) }; scroll("ScrollRect 5,3 clipped", 5, 3)
        backdrop(); port.pointee.portRect = rect(0, 0, 20, 40); scroll("ScrollRect 5,3 past the port rectangle", 5, 3)
    }

    func bitmaps() {
        let region = NewRgn()!
        defer { DisposeRgn(region) }
        plain()
        func convert(_ label: String, _ bits: BitMap) {
            var bits = bits
            let result = BitMapToRegion(region, &bits)
            record(label, result, region)
        }
        convert("an empty bitmap", port.pointee.portBits)
        with(rect(3, 5, 9, 30)) { PaintRect($0) }
        convert("one rectangle", port.pointee.portBits)
        with(rect(6, 20, 14, 50)) { PaintRect($0) }
        with(rect(20, 4, 29, 13)) { PaintOval($0) }
        picture("the bitmap converted")
        convert("two rectangles and an oval", port.pointee.portBits)
        var part = port.pointee.portBits
        part.bounds = rect(10, 20, 18, 52)
        convert("bounds not at 0,0", part)
    }
}

extension QuickDrawTests {

    /// What libQuickDraw draws, compared with what Mac OS 9.2.2 drew
    /// (ReferenceTests/Retro68/QuickDrawDrawingCapture.c).
    @Suite struct DrawingCaptureTests {

        private static let capture: [String: String] = {
            let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
                .deletingLastPathComponent().deletingLastPathComponent()
            let data = try! Data(contentsOf: root.appendingPathComponent("ReferenceTests/Retro68/QuickDrawDrawing-macos-9.2.2-ppc.txt"))
            var lines: [String: String] = [:]
            for line in String(decoding: data, as: UTF8.self).split(separator: "\r").map(String.init) {
                if let arrow = line.range(of: " -> ") { lines[String(line[..<arrow.lowerBound])] = line }
            }
            return lines
        }()

        /// Pictures that are not yet Mac OS's: single pixels at the edges of
        /// curves and where an arc's angles end. One that starts to match
        /// fails the test, to be taken off the list.
        private static let knownDifferences: Set<String> = [
            "PaintOval tall and wide",
            "PaintRoundRect 8,8 and 16,10",
            "FrameRoundRect 8,8 and 16,10",
            "PaintArc 0,90 and 45,120",
            "PaintArc 0,-90 and 0,45 not square",
        ]

        @Test func drawsWhatMacOSDrew() {
            let probe = Probe()
            probe.alignment()
            probe.shapes()
            probe.scrolling()
            probe.bitmaps()
            #expect(probe.lines.count == Self.capture.count)
            for line in probe.lines {
                let label = String(line[..<line.range(of: " -> ")!.lowerBound])
                #expect((Self.capture[label] == line) != Self.knownDifferences.contains(label), "\(label)")
            }
        }
    }
}
