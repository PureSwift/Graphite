import Testing
import Foundation
import CQuickDraw
@testable import GraphiteQuickDrawABI

private typealias CRect = CQuickDraw.Rect
private typealias CColor = CQuickDraw.RGBColor

private let retro68 = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
    .deletingLastPathComponent().deletingLastPathComponent().appendingPathComponent("ReferenceTests/Retro68")

private func rect(_ top: Int16, _ left: Int16, _ bottom: Int16, _ right: Int16) -> CRect {
    CRect(top: top, left: left, bottom: bottom, right: right)
}

private func hex(_ value: some BinaryInteger, _ digits: Int) -> String {
    let text = String(value, radix: 16, uppercase: true)
    return String(repeating: "0", count: max(0, digits - text.count)) + text
}

private func long(_ value: some BinaryInteger) -> String { hex(UInt32(truncatingIfNeeded: value), 8) }

private let colors: [(UInt16, UInt16, UInt16)] = [
    (0, 0, 0), (0xFFFF, 0xFFFF, 0xFFFF), (0x8000, 0x8000, 0x8000),
    (0xFFFF, 0, 0), (0, 0xFFFF, 0), (0, 0, 0xFFFF),
    (0xFFFF, 0xFFFF, 0), (0, 0xFFFF, 0xFFFF), (0xFFFF, 0, 0xFFFF),
    (0x8000, 0x4000, 0xC000), (0x1234, 0x5678, 0x9ABC), (0xFEDC, 0xBA98, 0x7654),
    (1, 2, 3), (0xFFFE, 0xFFFF, 0xFFFD), (0x2000, 0xC000, 0x6000),
    (0xC000, 0x2000, 0x2001), (0x00FF, 0xFF00, 0x0F0F), (0x5555, 0xAAAA, 0xAAAA),
    (0x7FFF, 0x8000, 0x8001), (0, 1, 0),
]

/// UtilitiesCapture.c's calls, made through the C API, and the lines the probe
/// wrote. The slope calls are left out: they are not QuickDraw's.
private final class Probe {
    let globals = UnsafeMutablePointer<QDGlobals>.allocate(capacity: 1)
    var lines: [String] = []

    init() {
        globals.initialize(to: QDGlobals())
        InitGraf(UnsafeMutableRawPointer(globals)
            .advanced(by: MemoryLayout<QDGlobals>.offset(of: \.thePort)!).assumingMemoryBound(to: GrafPtr?.self))
    }

    deinit {
        CurrentPort.global = nil
        CurrentPort.port = nil
        globals.deallocate()
    }

    func line(_ label: String, _ rest: String) { lines.append("\(label) ->\(rest)") }

    func randoms() {
        let seeds: [UInt32] = [
            1, 0, 0xFFFF_FFFF, 2, 12345, 0x7FFF_FFFE, 0x7FFF_FFFF, 0x8000_0000, 0x8000_0001,
            0xFFFF_FFFE, 0x3924_53E7, 0x2B6C_FBB6, 0x653C_E19E, 0x1E61_3586,
        ]
        line("randSeed after InitGraf", " \(globals.pointee.randSeed)")
        for seed in seeds {
            globals.pointee.randSeed = .init(truncatingIfNeeded: seed)
            var rest = ""
            for _ in 0 ..< 8 {
                let value = Random()
                rest += " \(value):\(long(globals.pointee.randSeed))"
            }
            line("Random from \(long(seed))", rest)
        }
    }

    func stuff(_ label: String, _ characters: [UInt8]) {
        var bytes = [UInt8](repeating: 0xA5, count: 12)
        let string = [UInt8(characters.count)] + characters
        bytes.withUnsafeMutableBytes { into in
            StuffHex(into.baseAddress!.assumingMemoryBound(to: CChar.self), string)
        }
        line("StuffHex \(label)", bytes.map { " " + hex($0, 2) }.joined())
    }

    func stuffs() {
        stuff("digits", Array("0123456789ABCDEF".utf8))
        stuff("lowercase", Array("abcdefABCDEF".utf8))
        stuff("odd length", Array("FFF".utf8))
        stuff("one character", Array("F".utf8))
        stuff("empty", [])
        stuff("beyond F", Array("GHIJKLMNOPQRSTUV".utf8))
        stuff("lowercase beyond f", Array("ghijklmnopqrstuv".utf8))
        stuff("punctuation", Array(" !#$%&()*+,-./:".utf8))
        stuff("more punctuation", Array(";<=>?@[]^_`{|}~".utf8))
        stuff("high characters", [0x80, 0x81, 0x9F, 0xA0, 0xC0, 0xF0, 0xFE, 0xFF])
    }

    func angle(_ r: CRect, v: Int, h: Int) -> Int16 {
        var r = r
        var angle: Int16 = -1
        PtToAngle(&r, CQuickDraw.Point(v: Int16(v), h: Int16(h)), &angle)
        return angle
    }

    func angles(_ label: String, _ r: CRect, _ step: Int) {
        // C's division, toward zero.
        let midV = (Int(r.top) + Int(r.bottom)) / 2, midH = (Int(r.left) + Int(r.right)) / 2
        for dv in -6 ... 6 {
            let rest = (-6 ... 6).map { " \(angle(r, v: midV + dv * step, h: midH + $0 * step))" }.joined()
            line("PtToAngle \(label) (\(r.top),\(r.left),\(r.bottom),\(r.right)) step \(step) row \(dv)", rest)
        }
    }

    func sweep(_ label: String, _ r: CRect) {
        let midV = (Int(r.top) + Int(r.bottom)) / 2, midH = (Int(r.left) + Int(r.right)) / 2
        let rest = stride(from: -200, through: 200, by: 3).map { " \(angle(r, v: midV - 100, h: midH + $0))" }.joined()
        line("PtToAngle sweep \(label) (\(r.top),\(r.left),\(r.bottom),\(r.right))", rest)
    }

    func ptAngles() {
        angles("square", rect(0, 0, 100, 100), 10)
        angles("wide", rect(0, 0, 100, 200), 10)
        angles("tall", rect(0, 0, 200, 100), 10)
        angles("odd", rect(0, 0, 7, 13), 1)
        angles("away", rect(-30, 40, 11, 63), 3)
        angles("empty", rect(10, 10, 10, 10), 5)
        angles("no width", rect(0, 10, 40, 10), 5)
        angles("no height", rect(10, 0, 10, 40), 5)
        angles("inverted", rect(100, 200, 0, 0), 10)
        angles("one pixel", rect(0, 0, 1, 1), 1)
        sweep("square", rect(0, 0, 100, 100))
        sweep("wide", rect(0, 0, 100, 300))
        sweep("tall", rect(0, 0, 300, 100))
        sweep("odd", rect(0, 0, 41, 23))
        sweep("huge", rect(-16000, -16000, 16000, 16000))
    }

    func fixes() {
        let values: [UInt32] = [
            0, 1, 0x7FFF, 0x8000, 0xFFFF, 0x10000, 0x10001, 0x18000, 0x7FFF_FFFF, 0xFFFF_FFFF, 0xFFFF_8000,
            0xFFFF_0000, 0x8000_0000,
        ]
        line("Fix2SmallFract", values.map {
            " \(long($0)):\(hex(Fix2SmallFract(.init(truncatingIfNeeded: $0)), 4))"
        }.joined())
        let fracts: [UInt16] = [0, 1, 0x7FFF, 0x8000, 0xFFFE, 0xFFFF]
        line("SmallFract2Fix", fracts.map { " \(hex($0, 4)):\(long(SmallFract2Fix($0)))" }.joined())
    }

    /// Each color to another space and back, and its three numbers taken as a
    /// color of that space. The space's record is three SmallFracts.
    func convert<Space>(_ name: String, _ blank: Space,
                        _ there: (UnsafeMutablePointer<CColor>, UnsafeMutablePointer<Space>) -> Void,
                        _ back: (UnsafeMutablePointer<Space>, UnsafeMutablePointer<CColor>) -> Void) {
        func text(_ a: UInt16, _ b: UInt16, _ c: UInt16) -> String { "\(hex(a, 4)),\(hex(b, 4)),\(hex(c, 4))" }
        for (a, b, c) in colors {
            var from = CColor(red: a, green: b, blue: c), returned = CColor()
            var space = blank
            there(&from, &space)
            let parts = withUnsafeBytes(of: space) { Array($0.bindMemory(to: UInt16.self)) }
            back(&space, &returned)
            line("RGB2\(name) \(text(a, b, c))",
                 " \(text(parts[0], parts[1], parts[2])) back \(text(returned.red, returned.green, returned.blue))")
            withUnsafeMutableBytes(of: &space) { bytes in
                let parts = bytes.bindMemory(to: UInt16.self)
                (parts[0], parts[1], parts[2]) = (a, b, c)
            }
            back(&space, &returned)
            line("\(name)2RGB \(text(a, b, c))", " \(text(returned.red, returned.green, returned.blue))")
        }
    }

    func run() {
        randoms()
        stuffs()
        ptAngles()
        fixes()
        convert("CMY", CMYColor(), { RGB2CMY($0, $1) }, { CMY2RGB($0, $1) })
        convert("HSL", HSLColor(), { RGB2HSL($0, $1) }, { HSL2RGB($0, $1) })
        convert("HSV", HSVColor(), { RGB2HSV($0, $1) }, { HSV2RGB($0, $1) })
        line("done", "")
    }
}

extension QuickDrawTests {

    /// Random, StuffHex, PtToAngle and the color conversions, compared with
    /// what Mac OS 9.2.2 did (ReferenceTests/Retro68/UtilitiesCapture.c).
    @Suite struct UtilitiesCaptureTests {

        private static let capture: [String] = {
            let data = try! Data(contentsOf: retro68.appendingPathComponent("Utilities-macos-9.2.2-ppc.txt"))
            return String(decoding: data, as: UTF8.self).split(separator: "\r").map(String.init)
                .filter { !$0.hasPrefix("SlopeFromAngle") && !$0.hasPrefix("AngleFromSlope") }
        }()

        @Test func doesWhatMacOSDid() {
            let probe = Probe()
            probe.run()
            #expect(probe.lines.count == Self.capture.count)
            for (ours, mac) in zip(probe.lines, Self.capture) {
                #expect(ours == mac)
            }
        }
    }
}
