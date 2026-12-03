import Testing
import Foundation
import CQuickDraw
import GraphiteCore
import GraphiteText
@testable import GraphiteQuickDrawABI

private typealias CPattern = CQuickDraw.Pattern
private typealias CRect = CQuickDraw.Rect

private let retro68 = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
    .deletingLastPathComponent().deletingLastPathComponent().appendingPathComponent("ReferenceTests/Retro68")

/// The 'NFNT' in the probe's resource source, as Rez reads it.
private let probeFont: BitmapFont = {
    let source = String(decoding: try! Data(contentsOf: retro68.appendingPathComponent("TextCapture.r")), as: UTF8.self)
    let resource = source[source.range(of: "data 'NFNT'")!.upperBound...]
    var bytes: [UInt8] = []
    for line in resource.split(separator: "\n") {
        guard let open = line.range(of: "$\"") else { continue }
        let hex = Array(line[open.upperBound...].prefix { $0 != "\"" })
        for i in stride(from: 0, to: hex.count, by: 2) { bytes.append(UInt8(String(hex[i ... i + 1]), radix: 16)!) }
    }
    return BitmapFont(familyName: "GraphiteProbe", size: 12, resource: bytes)!
}()

private let family: Int16 = 1500
private let row = 12

private let faces: [(String, Int16)] = [
    ("plain", 0), ("bold", 1), ("italic", 2), ("underline", 4),
    ("outline", 8), ("shadow", 16), ("condense", 32), ("extend", 64),
    ("bold italic", 3), ("bold underline", 5), ("bold outline", 9),
    ("outline shadow", 24), ("italic shadow", 18), ("italic underline", 6),
    ("underline shadow", 20), ("bold condense", 33), ("condense extend", 96),
    ("all", 127),
]

/// A Pascal string of MacRoman characters.
private func pascal<Result>(_ text: String, _ body: (UnsafeMutablePointer<UInt8>) -> Result) -> Result {
    var bytes = [UInt8(text.utf8.count)] + Array(text.utf8)
    return bytes.withUnsafeMutableBufferPointer { body($0.baseAddress!) }
}

private let sample = "Afgj Wai."
private let pair = "gaf"

/// TextCapture.c's calls, made through the C API: a port over a 96 by 32
/// bitmap, and the lines the probe wrote.
private final class Probe {
    let port = UnsafeMutablePointer<GrafPort>.allocate(capacity: 1)
    let pixels = UnsafeMutablePointer<UInt8>.allocate(capacity: row * 32)
    var lines: [String] = []

    init() {
        Fonts.registry.register(probeFont, number: family)
        port.initialize(to: GrafPort())
        pixels.initialize(repeating: 0, count: row * 32)
        OpenPort(port)
    }

    deinit {
        ClosePort(port)
        port.deallocate()
        pixels.deallocate()
    }

    func plain() {
        pixels.update(repeating: 0, count: row * 32)
        InitPort(port)
        var bounds = CRect(top: 0, left: 0, bottom: 32, right: 96)
        var bits = BitMap(baseAddr: UnsafeMutableRawPointer(pixels).assumingMemoryBound(to: CChar.self),
                          rowBytes: Int16(row), bounds: bounds)
        SetPortBits(&bits)
        port.pointee.portRect = bounds
        RectRgn(port.pointee.visRgn, &bounds)
        TextFont(family)
        TextSize(12)
        MoveTo(8, 16)
    }

    func picture(_ label: String) {
        var line = "\(label) -> pen (\(port.pointee.pnLoc.v),\(port.pointee.pnLoc.h))"
        for y in 0 ..< 32 {
            line += " " + (0 ..< row).map { String(format: "%02X", pixels[y * row + $0]) }.joined()
        }
        lines.append(line)
    }

    func number(_ label: String, _ value: some BinaryInteger) {
        lines.append("\(label) -> \(value)")
    }

    func info(_ label: String) {
        var info = CQuickDraw.FontInfo()
        GetFontInfo(&info)
        lines.append("\(label) -> ascent \(info.ascent), descent \(info.descent), widMax \(info.widMax), leading \(info.leading)")
    }

    func width(_ text: String) -> Int16 {
        pascal(text) { StringWidth($0) }
    }

    func draw(_ text: String) {
        pascal(text) { DrawString($0) }
    }

    /// DrawText, TextWidth and MeasureText take the characters alone.
    func buffer<Result>(_ text: String, _ body: (UnsafeMutablePointer<CChar>) -> Result) -> Result {
        pascal(text) { body(UnsafeMutableRawPointer($0 + 1).assumingMemoryBound(to: CChar.self)) }
    }

    func measures(_ label: String) {
        number("StringWidth, \(label)", width(sample))
        var locations = [Int16](repeating: 0, count: 16)
        buffer(sample) { text in
            locations.withUnsafeMutableBytes { MeasureText(Int16(sample.count), text, $0.baseAddress!.assumingMemoryBound(to: CChar.self)) }
        }
        lines.append("MeasureText, \(label) ->" + (0 ... sample.count).map { " \(locations[$0])" }.joined())
    }

    func metrics() {
        plain()
        number("GetFNum", Fonts.registry.number(of: "GraphiteProbe") ?? 0)
        for (name, face) in faces {
            plain(); TextFace(face)
            info("GetFontInfo, \(name)")
            measures(name)
            number("CharWidth of A, \(name)", CharWidth(65))
            number("CharWidth of space, \(name)", CharWidth(32))
        }

        plain()
        for code: Int16 in [32, 46, 65, 66, 87, 97, 102, 103, 105, 106, 90, 126, 13, 9, 0] {
            number("CharWidth \(code)", CharWidth(code))
        }
        number("CharWidth 200", CharWidth(200))
        number("TextWidth from 0 for 0", buffer(sample) { TextWidth($0, 0, 0) })
        number("TextWidth from 2 for 4", buffer(sample) { TextWidth($0, 2, 4) })

        for size: Int16 in [12, 24, 18, 9, 6, 36, 13, 0] {
            plain(); TextSize(size)
            info("GetFontInfo at \(size)")
            measures("at \(size)")
            TextFace(1)
            measures("bold at \(size)")
        }

        plain(); SpaceExtra(0x00028000)
        number("StringWidth of one space, spExtra 2.5", width(" "))
        number("StringWidth of two spaces, spExtra 2.5", width("  "))
        number("StringWidth of three spaces, spExtra 2.5", width("   "))
        measures("spExtra 2.5")
        plain(); SpaceExtra(0x00004000)
        number("StringWidth of A space A space A, spExtra 0.25", width("A A A"))
        number("StringWidth of five spaces, spExtra 0.25", width("     "))
        plain(); SpaceExtra(-0x00018000)
        number("StringWidth of three spaces, spExtra -1.5", width("   "))
        plain(); CharExtra(0x00030000)
        number("StringWidth with CharExtra 3 in a GrafPort", width(sample))
    }

    func pen() {
        plain(); DrawChar(65); picture("DrawChar A")
        plain(); DrawChar(90); picture("DrawChar of a missing character")
        plain(); draw(sample); picture("DrawString")
        plain(); draw("BZ~a"); picture("DrawString with missing characters")
        plain(); buffer(sample) { DrawText($0, 2, 4) }; picture("DrawText from 2 for 4")
        plain(); draw(""); picture("DrawString of nothing")
        plain(); MoveTo(0, 16); draw("jfA"); picture("DrawString overhanging the left edge")
        plain(); MoveTo(90, 16); draw("AW"); picture("DrawString past the right edge")
    }

    func styles() {
        for (name, face) in faces {
            plain(); TextFace(face); draw(sample); picture("style \(name)")
            plain(); TextFace(face); draw(pair); picture("style \(name), short")
        }
    }

    /// Vertical stripes four pixels wide.
    func stripes() {
        pixels.update(repeating: 0xF0, count: row * 32)
    }

    func modes() {
        let list = ["srcCopy", "srcOr", "srcXor", "srcBic", "notSrcCopy", "notSrcOr", "notSrcXor", "notSrcBic"]
        for (mode, name) in list.enumerated() {
            plain(); stripes(); TextMode(Int16(mode)); draw(pair); picture("mode \(name)")
            plain(); stripes(); TextMode(Int16(mode)); TextFace(4); draw(pair); picture("mode \(name), underline")
        }
        plain(); stripes(); TextMode(0); TextFace(2); draw(pair); picture("mode srcCopy, italic")
        plain(); stripes(); TextMode(0); TextFace(16); draw(pair); picture("mode srcCopy, shadow")
        plain(); stripes(); TextMode(2); TextFace(8); draw(pair); picture("mode srcXor, outline")
    }

    func state() {
        var half = CPattern()
        withUnsafeMutableBytes(of: &half.pat) { $0.copyBytes(from: [0xAA, 0x55, 0xAA, 0x55, 0xAA, 0x55, 0xAA, 0x55] as [UInt8]) }
        plain(); ForeColor(30); stripes(); draw(pair); picture("fore color white")
        plain(); ForeColor(205); draw(pair); picture("fore color red")
        plain(); BackColor(33); TextMode(0); draw(pair); picture("back color black, srcCopy")
        plain(); BackPat(&half); TextMode(0); draw(pair); picture("back pattern, srcCopy")
        plain(); PenPat(&half); PenMode(10); PenSize(3, 3); draw(pair); picture("pen pattern, mode and size")
        plain(); HidePen(); draw(pair); ShowPen(); picture("pen hidden")
        plain()
        var clip = CRect(top: 10, left: 10, bottom: 18, right: 18)
        ClipRect(&clip)
        draw(sample)
        picture("clipped")
        plain(); SetOrigin(4, 2); MoveTo(12, 18); draw(pair); picture("origin 4,2")
        plain(); SpaceExtra(0x00028000); draw("a a a"); picture("spExtra 2.5")
        plain(); SpaceExtra(0x00028000); TextFace(4); draw("a a a"); picture("spExtra 2.5, underline")
        plain(); SpaceExtra(0x00004000); draw(". . . . ."); picture("spExtra 0.25")
        plain(); TextFace(4); draw("A g j"); picture("underline over spaces and descenders")
        plain(); TextFace(4); DrawChar(103); DrawChar(97); picture("underline, two DrawChars")
        plain(); TextFace(2); DrawChar(65); DrawChar(87); picture("italic, two DrawChars")
        plain()
        let region = NewRgn()!
        OpenRgn()
        draw(pair)
        CloseRgn(region)
        number("size of the region of a DrawString", region.pointee!.pointee.rgnSize)
        picture("DrawString in an open region")
        DisposeRgn(region)
    }

    func scaled() {
        for size: Int16 in [24, 18, 9, 6] {
            plain(); TextSize(size); MoveTo(8, 22); draw(pair); picture("size \(size)")
            plain(); TextSize(size); TextFace(1); MoveTo(8, 22); draw(pair); picture("size \(size), bold")
        }
    }
}

extension QuickDrawTests {

    /// Text, compared with what Mac OS 9.2.2 did
    /// (ReferenceTests/Retro68/TextCapture.c), in the probe's own font.
    @Suite struct TextCaptureTests {

        private static let capture: [String: String] = {
            let data = try! Data(contentsOf: retro68.appendingPathComponent("Text-macos-9.2.2-ppc.txt"))
            var lines: [String: String] = [:]
            for line in String(decoding: data, as: UTF8.self).split(separator: "\r").map(String.init) {
                if let arrow = line.range(of: " -> ") { lines[String(line[..<arrow.lowerBound])] = line }
            }
            return lines
        }()

        /// A pixel at the right edge of bold condensed text, and a few of text
        /// shrunk to 9 points. A line that starts to match fails the test, to
        /// be taken off the list.
        private static let knownDifferences: Set<String> = ["style bold condense, short", "size 9", "size 9, bold"]

        @Test func doesWhatMacOSDid() {
            let probe = Probe()
            probe.metrics()
            probe.pen()
            probe.styles()
            probe.modes()
            probe.state()
            probe.scaled()
            #expect(probe.lines.count == Self.capture.count)
            for line in probe.lines {
                let label = String(line[..<line.range(of: " -> ")!.lowerBound])
                #expect((Self.capture[label] == line) != Self.knownDifferences.contains(label),
                        "\(label): \(line.count < 200 ? "\(line) | \(Self.capture[label] ?? "?")" : "")")
            }
        }
    }
}
