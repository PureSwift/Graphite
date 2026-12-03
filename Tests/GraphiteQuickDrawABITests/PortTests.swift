import Testing
import Foundation
import CQuickDraw
@testable import GraphiteQuickDrawABI

private typealias CPattern = CQuickDraw.Pattern
private typealias CPoint = CQuickDraw.Point
private typealias CRect = CQuickDraw.Rect

private func text(_ pattern: CPattern) -> String {
    withUnsafeBytes(of: pattern.pat) { $0.map { String(format: "%02X", $0) }.joined() }
}

private func text(_ r: CRect) -> String { "(\(r.top),\(r.left),\(r.bottom),\(r.right))" }

private func text(_ name: String, _ region: RgnHandle?) -> String {
    guard let record = region?.pointee?.pointee else { return "\(name) nil" }
    return "\(name) size \(record.rgnSize) box \(text(record.rgnBBox))"
}

extension QuickDrawTests {

    /// The C calls GrafPortCapture.c made, in its order, each line it wrote
    /// compared with what Mac OS 9.2.2 wrote.
    @Suite struct PortTests {

        private static let capture: [String] = {
            let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
                .deletingLastPathComponent().deletingLastPathComponent()
            let data = try! Data(contentsOf: root.appendingPathComponent("ReferenceTests/Retro68/GrafPort-macos-9.2.2-ppc.txt"))
            return String(decoding: data, as: UTF8.self).split(separator: "\r").map(String.init)
        }()

        @Test func replaysTheCapture() {
            let port = UnsafeMutablePointer<GrafPort>.allocate(capacity: 1)
            let other = UnsafeMutablePointer<GrafPort>.allocate(capacity: 1)
            let pixels = UnsafeMutablePointer<CChar>.allocate(capacity: 4 * 16)
            port.initialize(to: GrafPort())
            other.initialize(to: GrafPort())
            pixels.initialize(repeating: 0, count: 4 * 16)
            defer {
                port.deallocate()
                other.deallocate()
                pixels.deallocate()
            }
            // The probe never called InitGraf, so its qd.gray, qd.black and
            // qd.white were all zeros.
            var gray = CPattern(), black = CPattern(), white = CPattern()

            var lines: [String] = []
            func expect(_ line: String, sourceLocation: SourceLocation = #_sourceLocation) {
                lines.append(line)
                let label = line.prefix(upTo: line.range(of: " -> ")!.upperBound)
                // A label the probe used twice is matched in order.
                let wanted = Self.capture.filter { $0.hasPrefix(label) }
                let index = lines.filter { $0.hasPrefix(label) }.count - 1
                #expect(index < wanted.count && wanted[index] == line, "\(line)", sourceLocation: sourceLocation)
            }
            func dump(_ label: String, _ p: UnsafeMutablePointer<GrafPort>, sourceLocation: SourceLocation = #_sourceLocation) {
                let r = p.pointee
                let base = r.portBits.baseAddr == pixels ? "bitmap" : "other"
                var line = "\(label) -> device \(r.device) base \(base) rowBytes \(r.portBits.rowBytes)"
                line += " bounds \(text(r.portBits.bounds)) portRect \(text(r.portRect))"
                line += " \(text("visRgn", r.visRgn)) \(text("clipRgn", r.clipRgn))"
                line += " bkPat \(text(r.bkPat)) fillPat \(text(r.fillPat))"
                line += " pnLoc (\(r.pnLoc.v),\(r.pnLoc.h)) pnSize (\(r.pnSize.v),\(r.pnSize.h)) pnMode \(r.pnMode)"
                line += " pnPat \(text(r.pnPat)) pnVis \(r.pnVis) txFont \(r.txFont)"
                line += " txFace \(Int8(bitPattern: r.txFace)) txMode \(r.txMode) txSize \(r.txSize)"
                line += " spExtra \(r.spExtra) fgColor \(r.fgColor) bkColor \(r.bkColor) colrBit \(r.colrBit)"
                line += " patStretch \(r.patStretch) picSave \(r.picSave == nil ? "nil" : "set")"
                line += " rgnSave \(r.rgnSave == nil ? "nil" : "set") polySave \(r.polySave == nil ? "nil" : "set")"
                line += " grafProcs \(r.grafProcs == nil ? "nil" : "set")"
                expect(line, sourceLocation: sourceLocation)
            }
            func here(_ label: String, sourceLocation: SourceLocation = #_sourceLocation) {
                var current: GrafPtr?
                GetPort(&current)
                let name = current == port ? "port" : current == other ? "other" : current != nil ? "another" : "nil"
                expect("\(label) -> current is \(name)", sourceLocation: sourceLocation)
            }

            var box = CRect(top: 0, left: 0, bottom: 16, right: 32)
            var small = CRect(top: 2, left: 3, bottom: 8, right: 12)
            var big = CRect(top: -100, left: -100, bottom: 100, right: 100)

            OpenPort(port)
            dump("OpenPort", port)
            here("after OpenPort")
            var bits = BitMap(baseAddr: pixels, rowBytes: 4, bounds: box)
            SetPortBits(&bits)
            dump("SetPortBits", port)
            port.pointee.portRect = box
            RectRgn(port.pointee.visRgn, &box)
            RectRgn(port.pointee.clipRgn, &box)
            dump("after making the port 32 by 16", port)

            SetOrigin(10, 20)
            dump("SetOrigin 10,20", port)
            var point = CPoint(v: 0, h: 0)
            LocalToGlobal(&point)
            expect("LocalToGlobal 0,0 -> (\(point.v),\(point.h))")
            point = CPoint(v: 7, h: 5)
            GlobalToLocal(&point)
            expect("GlobalToLocal 5,7 -> (\(point.v),\(point.h))")
            SetOrigin(0, 0)
            dump("SetOrigin 0,0", port)
            PortSize(20, 10)
            dump("PortSize 20,10", port)
            MovePortTo(3, 4)
            dump("MovePortTo 3,4", port)
            SetOrigin(-5, -6)
            dump("SetOrigin -5,-6", port)
            SetOrigin(0, 0)

            ClipRect(&small)
            dump("ClipRect 2,3,8,12", port)
            ClipRect(&big)
            dump("ClipRect larger than the port", port)
            let rgn = NewRgn()
            RectRgn(rgn, &small)
            SetClip(rgn)
            dump("SetClip", port)
            SetEmptyRgn(rgn)
            GetClip(rgn)
            expect("GetClip into a region -> \(text("rgn", rgn))")
            DisposeRgn(rgn)

            MoveTo(5, 6); dump("MoveTo 5,6", port)
            Move(1, 2); dump("Move 1,2", port)
            PenSize(3, 4); dump("PenSize 3,4", port)
            PenSize(0, 0); dump("PenSize 0,0", port)
            PenSize(-2, -3); dump("PenSize -2,-3", port)
            PenMode(10); dump("PenMode patXor", port)
            PenPat(&gray); dump("PenPat gray", port)
            HidePen(); dump("HidePen", port)
            HidePen(); dump("HidePen again", port)
            ShowPen(); dump("ShowPen", port)
            ShowPen(); dump("ShowPen again", port)
            var saved = PenState()
            GetPenState(&saved)
            PenNormal(); dump("PenNormal", port)
            SetPenState(&saved); dump("SetPenState to the saved one", port)
            PenNormal()
            BackPat(&black); dump("BackPat black", port)
            BackPat(&white)

            TextFont(3); dump("TextFont 3", port)
            TextFace(3); dump("TextFace bold+italic", port)
            TextFace(0xFF); dump("TextFace 0xFF", port)
            TextFace(0)
            TextMode(2); dump("TextMode srcXor", port)
            TextSize(12); dump("TextSize 12", port)
            TextSize(0); dump("TextSize 0", port)
            SpaceExtra(0x0001_8000); dump("SpaceExtra 1.5", port)
            ForeColor(205); dump("ForeColor red", port)
            BackColor(341); dump("BackColor green", port)
            ForeColor(33); BackColor(30)

            OpenPort(other)
            here("after OpenPort other")
            SetPort(port)
            here("SetPort port")
            SetPort(other)
            here("SetPort other")
            SetPort(nil)
            here("SetPort nil")
            SetPort(port)

            MoveTo(9, 9); PenSize(5, 5); TextFont(3); TextSize(12); SetOrigin(7, 7)
            InitPort(port)
            dump("InitPort after changes", port)
            here("after InitPort")

            SetPort(other)
            ClosePort(port)
            here("ClosePort of a port that is not current")
            ClosePort(other)
            here("ClosePort of the current port")

            // Every line with a result, but the one from before any port.
            #expect(lines.count == Self.capture.filter { $0.contains(" -> ") }.count - 1)
        }
    }
}
