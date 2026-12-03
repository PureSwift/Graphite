import Testing
import Foundation
import CQuickDraw
@testable import GraphiteQuickDrawABI

private typealias CPattern = CQuickDraw.Pattern
private typealias CRect = CQuickDraw.Rect

private func rect(_ top: Int16, _ left: Int16, _ bottom: Int16, _ right: Int16) -> CRect {
    CRect(top: top, left: left, bottom: bottom, right: right)
}

private let sourceBits: [UInt8] = [
    0x00, 0x00, 0x92, 0x33, 0x3F, 0xF8, 0x92, 0x33, 0x3F, 0xF8, 0x92, 0x33, 0x30, 0x00, 0x92,
    0x33, 0x30, 0x00, 0xFF, 0xFF, 0x30, 0x00, 0x00, 0x00, 0x3F, 0xC0, 0x00, 0x00, 0x3F, 0xC0,
    0xFF, 0xFF, 0x30, 0x00, 0x00, 0x00, 0x30, 0x00, 0xAA, 0xAA, 0x30, 0x00, 0x55, 0x55, 0x30,
    0x00, 0xAA, 0xAA, 0x30, 0x00, 0x55, 0x55, 0x30, 0x00, 0x81, 0x01, 0x30, 0x01, 0x00, 0x80,
    0x80, 0x01, 0x80, 0x01,
]
private let maskBits: [UInt8] = [
    0x01, 0x80, 0x03, 0xC0, 0x07, 0xE0, 0x0F, 0xF0, 0x1F, 0xF8, 0x3F, 0xFC, 0x7F, 0xFE, 0xFF,
    0xFF, 0xFF, 0xFF, 0x7F, 0xFE, 0x3F, 0xFC, 0x1F, 0xF8, 0x0F, 0xF0, 0x07, 0xE0, 0x03, 0xC0,
    0x01, 0x80,
]

private func memory(_ bytes: [UInt8]) -> UnsafeMutablePointer<UInt8> {
    let memory = UnsafeMutablePointer<UInt8>.allocate(capacity: bytes.count)
    memory.initialize(from: bytes, count: bytes.count)
    return memory
}

private func bitmap(_ data: UnsafeMutablePointer<UInt8>, _ rowBytes: Int16, _ height: Int16, _ width: Int16) -> BitMap {
    BitMap(baseAddr: UnsafeMutableRawPointer(data).assumingMemoryBound(to: CChar.self),
           rowBytes: rowBytes, bounds: rect(0, 0, height, width))
}

/// CopyBitsCapture.c's calls, made through the C API: a port over a 64 by 32
/// bitmap, and the lines the probe wrote.
private final class Probe {
    let port = UnsafeMutablePointer<GrafPort>.allocate(capacity: 1)
    let pixels = memory([UInt8](repeating: 0, count: 8 * 32))
    let other = memory([UInt8](repeating: 0, count: 8 * 32))
    let sourcePixels = memory(sourceBits)
    let maskPixels = memory(maskBits)
    var source = BitMap(), maskMap = BitMap(), destination = BitMap(), second = BitMap()
    var bars = CPattern()
    var lines: [String] = []

    init() {
        port.initialize(to: GrafPort())
        withUnsafeMutableBytes(of: &bars.pat) { $0.copyBytes(from: [0xF0, 0xF0, 0xF0, 0xF0, 0x0F, 0x0F, 0x0F, 0x0F] as [UInt8]) }
        OpenPort(port)
        source = bitmap(sourcePixels, 4, 16, 32)
        maskMap = bitmap(maskPixels, 2, 16, 16)
        destination = bitmap(pixels, 8, 32, 64)
        second = bitmap(other, 8, 32, 64)
    }

    deinit {
        ClosePort(port)
        port.deallocate()
        for buffer in [pixels, other, sourcePixels, maskPixels] { buffer.deallocate() }
    }

    func plain() {
        pixels.update(repeating: 0, count: 8 * 32)
        InitPort(port)
        SetPortBits(&destination)
        port.pointee.portRect = destination.bounds
        RectRgn(port.pointee.visRgn, &destination.bounds)
    }

    func barred() {
        plain()
        FillRect(&port.pointee.portRect, &bars)
    }

    func rows(_ label: String, _ data: UnsafeMutablePointer<UInt8>) {
        var line = "\(label) ->"
        for row in 0 ..< 32 {
            line += " " + (0 ..< 8).map { String(format: "%02X", data[row * 8 + $0]) }.joined()
        }
        lines.append(line)
    }

    func picture(_ label: String) { rows(label, pixels) }

    func copy(_ from: BitMap, _ s: CRect, _ d: CRect, _ mode: Int16 = 0, _ region: RgnHandle? = nil) {
        var from = from, s = s, d = d
        CopyBits(&from, &port.pointee.portBits, &s, &d, mode, region)
    }

    func copyMask(_ s: CRect, _ d: CRect) {
        var s = s, d = d, m = rect(0, 0, 16, 16)
        CopyMask(&source, &maskMap, &port.pointee.portBits, &s, &m, &d)
    }

    func modes() {
        for mode in [0, 1, 2, 3, 4, 5, 6, 7, 8, 11, 36, 64] as [Int16] {
            barred()
            copy(source, rect(0, 0, 16, 32), rect(4, 4, 20, 36), mode)
            picture("mode \(mode)")
            lines.append("mode \(mode), QDError -> \(QDError())")
        }
    }

    func scaling() {
        let sizes: [(Int16, Int16)] = [(32, 64), (24, 48), (16, 40), (23, 45), (8, 16), (5, 11),
                                       (15, 31), (11, 23), (3, 5), (1, 1), (16, 16), (32, 32)]
        for (height, width) in sizes {
            plain()
            copy(source, rect(0, 0, 16, 32), rect(0, 0, height, width))
            picture("scaled to \(height)x\(width)")
        }
        let stripes = rect(0, 16, 16, 32)
        plain(); copy(source, stripes, rect(0, 0, 8, 8))
        copy(source, stripes, rect(0, 10, 5, 15))
        copy(source, stripes, rect(0, 18, 11, 29))
        copy(source, stripes, rect(0, 32, 16, 40))
        copy(source, stripes, rect(20, 32, 28, 48))
        picture("stripes shrunk")
        barred(); copy(source, stripes, rect(4, 4, 12, 12), 1)
        copy(source, stripes, rect(4, 20, 12, 28), 2)
        copy(source, stripes, rect(4, 36, 12, 44), 3)
        copy(source, stripes, rect(20, 4, 28, 12), 4)
        picture("stripes shrunk in other modes")
    }

    func clipping() {
        let all = rect(0, 0, 16, 32), there = rect(4, 4, 20, 36), full = rect(0, 0, 32, 64)
        var inner = rect(8, 8, 24, 40)
        let region = NewRgn()!
        defer { DisposeRgn(region) }

        barred(); copy(source, rect(-4, -6, 12, 26), there)
        picture("source rectangle above and left of its bitmap")
        barred(); copy(source, rect(8, 20, 24, 52), there)
        picture("source rectangle below and right of its bitmap")
        barred(); copy(source, all, rect(-6, -10, 10, 22))
        copy(source, all, rect(24, 50, 40, 82))
        picture("destination past the bitmap")
        barred(); copy(source, rect(0, 0, 0, 32), there)
        copy(source, all, rect(4, 4, 4, 36))
        copy(source, all, rect(20, 36, 4, 4))
        picture("empty and inverted rectangles")

        var oval = rect(6, 10, 26, 44)
        OpenRgn(); FrameOval(&oval); CloseRgn(region)
        barred(); copy(source, all, full, 0, region)
        picture("mask region")

        barred(); ClipRect(&inner)
        copy(source, all, full)
        picture("port's clip region")
        barred(); RectRgn(port.pointee.visRgn, &inner)
        copy(source, all, full)
        picture("port's visible region")
        barred(); port.pointee.portRect = inner
        copy(source, all, full)
        picture("port rectangle shrunk")
        plain(); port.pointee.portRect = inner
        var everything = full
        PaintRect(&everything)
        picture("PaintRect past the port rectangle")

        barred(); ClipRect(&inner)
        var s = all, d = full, mine = destination
        CopyBits(&source, &mine, &s, &d, 0, nil)
        picture("clip region, destination a copy of the port's BitMap")
        other.update(repeating: 0, count: 8 * 32)
        CopyBits(&source, &second, &s, &d, 0, nil)
        rows("clip region, destination another bitmap", other)

        barred(); HidePen()
        copy(source, all, there)
        picture("pen hidden")
        barred(); HidePen()
        d = all
        other.update(repeating: 0, count: 8 * 32)
        CopyBits(&source, &second, &s, &d, 0, nil)
        rows("pen hidden, destination another bitmap", other)
    }

    func colors() {
        let list: [(Int32, Int32)] = [(33, 30), (30, 33), (205, 30), (33, 409), (69, 33), (30, 30), (33, 33)]
        for (fore, back) in list {
            barred(); ForeColor(fore); BackColor(back)
            copy(source, rect(0, 0, 16, 32), rect(4, 4, 20, 36))
            picture("colors \(fore) on \(back)")
        }
    }

    func places() {
        let all = rect(0, 0, 16, 32), there = rect(4, 4, 20, 36), further = rect(7, 9, 23, 41)
        var moved = source
        moved.bounds = rect(10, 20, 26, 52)
        plain(); copy(moved, rect(10, 20, 26, 52), there)
        picture("source bounds not at 0,0")

        barred(); copy(source, all, there)
        var s = there, d = further
        CopyBits(&port.pointee.portBits, &port.pointee.portBits, &s, &d, 0, nil)
        picture("overlapping copy down and right")
        barred(); copy(source, all, further)
        s = further; d = there
        CopyBits(&port.pointee.portBits, &port.pointee.portBits, &s, &d, 0, nil)
        picture("overlapping copy up and left")
    }

    func masks() {
        let left = rect(0, 0, 16, 16), there = rect(4, 4, 20, 20)
        barred(); copyMask(left, there)
        copyMask(rect(0, 16, 16, 32), rect(4, 24, 20, 40))
        picture("CopyMask")
        barred(); copyMask(left, rect(0, 0, 32, 32))
        copyMask(left, rect(2, 40, 13, 51))
        picture("CopyMask scaled")
        barred(); ForeColor(30); BackColor(33)
        copyMask(left, there)
        picture("CopyMask with white on black")
        barred(); HidePen(); copyMask(left, there)
        picture("CopyMask with the pen hidden")
        barred()
        var clip = rect(8, 8, 14, 14)
        ClipRect(&clip)
        copyMask(left, there)
        picture("CopyMask with a clip region")
    }
}

extension QuickDrawTests {

    /// CopyBits and CopyMask, compared with what Mac OS 9.2.2 did
    /// (ReferenceTests/Retro68/CopyBitsCapture.c).
    @Suite struct CopyBitsCaptureTests {

        private static let capture: [String: String] = {
            let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
                .deletingLastPathComponent().deletingLastPathComponent()
            let data = try! Data(contentsOf: root.appendingPathComponent("ReferenceTests/Retro68/CopyBits-macos-9.2.2-ppc.txt"))
            var lines: [String: String] = [:]
            for line in String(decoding: data, as: UTF8.self).split(separator: "\r").map(String.init) {
                if let arrow = line.range(of: " -> ") { lines[String(line[..<arrow.lowerBound])] = line }
            }
            return lines
        }()

        /// Source rectangles reaching outside their bitmap: QuickDraw copied
        /// whatever memory lay there, which Graphite doesn't read.
        private static let knownDifferences: Set<String> = [
            "source rectangle above and left of its bitmap",
            "source rectangle below and right of its bitmap",
        ]

        @Test func copiesAsMacOSDid() {
            let probe = Probe()
            probe.modes()
            probe.scaling()
            probe.clipping()
            probe.colors()
            probe.places()
            probe.masks()
            #expect(probe.lines.count == Self.capture.count)
            for line in probe.lines {
                let label = String(line[..<line.range(of: " -> ")!.lowerBound])
                #expect((Self.capture[label] == line) != Self.knownDifferences.contains(label), "\(label)")
            }
        }
    }
}
