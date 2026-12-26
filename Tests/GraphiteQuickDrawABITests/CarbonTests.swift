import Testing
import CQuickDraw
import Graphite2D
import GraphiteCore
@testable import GraphiteQuickDrawABI

private typealias CPoint = CQuickDraw.Point
private typealias CRect = CQuickDraw.Rect

private func text(_ r: CRect) -> String { "(\(r.top),\(r.left),\(r.bottom),\(r.right))" }

/// A 32-bit world that is the current port while `body` runs.
private func withWorld(_ bounds: CRect = CRect(top: 0, left: 0, bottom: 40, right: 60), _ body: (CGrafPtr) throws -> Void) throws {
    var bounds = bounds
    var world: GWorldPtr?
    try #require(NewGWorld(&world, 32, &bounds, nil, nil, 0) == 0)
    let port = try #require(world)
    SetGWorld(port, nil)
    defer { DisposeGWorld(port) }
    try body(port)
}

private func rect(_ region: RgnHandle?) -> CRect {
    var bounds = CRect()
    _ = GetRegionBounds(region, &bounds)
    return bounds
}

extension QuickDrawTests {

    /// The calls Carbon added. conformance/carbon.c makes more of them, from
    /// C; none has been compared with a Macintosh.
    @Suite struct CarbonTests {

        @Test func fields() throws {
            try withWorld(CRect(top: 10, left: 20, bottom: 90, right: 120)) { port in
                var bounds = CRect()
                let given = withUnsafeMutablePointer(to: &bounds) { pointer in GetPortBounds(port, pointer) == pointer }
                #expect(given)
                #expect(text(bounds) == "(10,20,90,120)")
                SetPortTextFont(port, 4)
                SetPortTextSize(port, 9)
                SetPortPenSize(port, CPoint(v: 7, h: 5))
                SetPortPenMode(port, 10)
                #expect(port.pointee.txFont == 4 && port.pointee.txSize == 9 && port.pointee.pnSize.h == 5)
                #expect(GetPortPenMode(port) == 10)
                #expect(IsPortColor(port) == boolean(true) && IsPortOffscreen(port) == boolean(true))
                let region = NewRgn()
                defer { DisposeRgn(region) }
                SetRectRgn(region, 30, 20, 60, 50)
                SetPortClipRegion(port, region)
                SetEmptyRgn(region)
                #expect(GetPortClipRegion(port, region) == region)
                #expect(text(rect(region)) == "(20,30,50,60)")
            }
            #expect(GetPortTextFont(nil) == 0)
            #expect(QDError() == -50)
        }

        /// A GrafPort's fields are at other offsets than a color port's.
        @Test func blackAndWhitePort() {
            let port = UnsafeMutablePointer<GrafPort>.allocate(capacity: 1)
            port.initialize(to: GrafPort())
            defer { port.deallocate() }
            OpenPort(port)
            defer { ClosePort(port) }
            let cast = CGrafPtr(OpaquePointer(port))
            SetPortTextSize(cast, 18)
            SetPortPenSize(cast, CPoint(v: 2, h: 3))
            #expect(port.pointee.txSize == 18 && port.pointee.pnSize.h == 3)
            #expect(IsPortColor(cast) == boolean(false) && IsPortOffscreen(cast) == boolean(false))
            #expect(GetPortPixMap(cast) == nil)
            #expect(QDError() == -50)
        }

        @Test func swapping() throws {
            try withWorld { port in
                let made = try #require(CreateNewPort())
                SetGWorld(port, nil)
                var old: CGrafPtr?
                #expect(QDSwapPort(made, &old) == boolean(true) && old == port)
                #expect(QDSwapPort(made, &old) == boolean(false) && old == made)
                SetGWorld(port, nil)
                DisposePort(made)
                #expect(QDError() == 0)
                // Only what CreateNewPort made.
                DisposePort(port)
                #expect(QDError() == -50)
            }
        }

        /// A region being recorded goes on after something else was drawn.
        @Test func savedRecording() throws {
            try withWorld { port in
                var inside = CRect(top: 0, left: 0, bottom: 10, right: 10), other = CRect(top: 20, left: 20, bottom: 30, right: 30)
                OpenRgn()
                FrameRect(&inside)
                let saved = SwapPortRegionSaveHandle(port, nil)
                #expect(saved != nil && IsPortRegionBeingDefined(port) == boolean(false))
                FrameRect(&other)
                #expect(SwapPortRegionSaveHandle(port, saved) == nil)
                let region = NewRgn()
                defer { DisposeRgn(region) }
                CloseRgn(region)
                #expect(text(rect(region)) == "(0,0,10,10)")
            }
        }

        @Test func coordinates() throws {
            try withWorld { port in
                SetOrigin(15, -25)
                var point = CPoint(v: 4, h: 3), known = point
                LocalToGlobal(&known)
                _ = QDLocalToGlobalPoint(port, &point)
                #expect(point.h == known.h && point.v == known.v)
                _ = QDGlobalToLocalPoint(port, &point)
                #expect(point.h == 3 && point.v == 4)
            }
            #expect(DeltaPoint(CPoint(v: 20, h: 10), CPoint(v: 15, h: 13)) == 0x5FFFD)
            #expect(SlopeFromAngle(45) == -0x10000 && AngleFromSlope(-0x10000) == 45)
            // Past a half turn, as Mac OS X 10.5.8 has them.
            #expect(SlopeFromAngle(-45) == 0x10000 && SlopeFromAngle(270) == .max && SlopeFromAngle(359) == 1144)
        }

        /// A port placed on the screen, as a window's is, keeps its origin too.
        @Test func placedPort() throws {
            try withWorld { port in
                let address = UInt(bitPattern: UnsafeRawPointer(port))
                var place = GraphiteCore.Point(v: 100, h: 200)
                PortOrigins.provider = { $0 == address ? place : nil }
                defer { PortOrigins.provider = nil }
                var point = CPoint(v: 4, h: 3)
                LocalToGlobal(&point)
                #expect(point.v == 104 && point.h == 203)
                GlobalToLocal(&point)
                #expect(point.v == 4 && point.h == 3)
                // It moved, and its coordinates start elsewhere.
                place = GraphiteCore.Point(v: 50, h: 60)
                SetOrigin(10, 20)
                _ = QDLocalToGlobalPoint(port, &point)
                #expect(point.v == 34 && point.h == 53)
                var box = CRect(top: 20, left: 10, bottom: 30, right: 30)
                _ = QDLocalToGlobalRect(port, &box)
                #expect(text(box) == "(50,60,60,80)")
                // Another port isn't.
                try withWorld { _ in
                    var other = CPoint(v: 4, h: 3)
                    LocalToGlobal(&other)
                    #expect(other.v == 4 && other.h == 3)
                }
            }
        }

        /// The program's pixels are drawn in and outlive the world.
        @Test func worldOverMemory() throws {
            let memory = UnsafeMutablePointer<CChar>.allocate(capacity: 96)
            memory.initialize(repeating: 0, count: 96)
            defer { memory.deallocate() }
            var bounds = CRect(top: 0, left: 0, bottom: 3, right: 4), dot = CRect(top: 1, left: 1, bottom: 2, right: 2)
            var world: GWorldPtr?
            try #require(NewGWorldFromPtr(&world, 32, &bounds, nil, nil, 0, memory, 32) == 0)
            SetGWorld(world, nil)
            var red = CQuickDraw.RGBColor(red: 0xFFFF, green: 0, blue: 0)
            RGBForeColor(&red)
            PaintRect(&dot)
            DisposeGWorld(world)
            #expect(UInt8(truncatingIfNeeded: memory[37]) == 0xFF)
            #expect(memory[33] == 0)
            #expect(NewGWorldFromPtr(&world, 32, &bounds, nil, nil, 0, memory, 8) == -50)
            #expect(NewGWorldFromPtr(&world, 7, &bounds, nil, nil, 0, memory, 32) == -157)
        }

        @Test func savedPixels() throws {
            try withWorld { _ in
                var all = CRect(top: 0, left: 0, bottom: 40, right: 60), dot = CRect(top: 2, left: 2, bottom: 8, right: 8)
                EraseRect(&all)
                PaintRect(&dot)
                let region = NewRgn()
                defer { DisposeRgn(region) }
                SetRectRgn(region, 0, 0, 10, 10)
                let bits = QDSaveRegionBits(region)
                EraseRect(&all)
                #expect(QDRestoreRegionBits(region, bits) == 0)
                #expect(GetPixel(3, 3) == boolean(true) && GetPixel(9, 9) == boolean(false))
                // Restoring them disposed of them.
                #expect(QDDisposeRegionBits(bits) == -50)
            }
        }

        /// Each is an even share of the slop for each space.
        @Test func justifiedText() throws {
            try withWorld { _ in
                let one = CPoint(v: 1, h: 1)
                var line = Array("ab cd e".utf8CString)
                let plain = TextWidth(&line, 0, 7)
                #expect(CharToPixel(&line, 7, 6 << 16, 7, 1, 0, one, one) == plain + 6)
                #expect(PortionLine(&line, 7, 0, one, one) == 2 * 12 * 2048)
                var width = Int32(plain - 1) << 16, offset: Int32 = 1
                #expect(StyledLineBreak(&line, 7, 0, 7, 0, &width, &offset) == 0)
                #expect(offset == 6)
                // Full, whatever the characters before the break take.
                #expect(width == -0x10000)
                var string: [UInt8] = [3, 0x61, 0x62, 0x63]
                #expect(TruncString(0, &string, 0) == -1 && string[0] == 0)
            }
        }

        @Test func characterExtra() throws {
            try withWorld { port in
                var line = Array("ab c".utf8CString)
                let plain = TextWidth(&line, 0, 4)
                CharExtra(3 << 16)
                #expect(TextWidth(&line, 0, 4) == plain + 9)
                #expect(GetPortChExtra(port) == 1024)
                // Rounded down, which can lose a pixel.
                CharExtra(2 << 16)
                #expect(GetPortChExtra(port) == 682)
                #expect(TextWidth(&line, 0, 4) == plain + 5)
                SetPortFracHPenLocation(port, 0x1234)
                #expect(GetPortFracHPenLocation(port) == 0x1234)
                MoveTo(1, 1)
                #expect(UInt16(bitPattern: GetPortFracHPenLocation(port)) == 0x8000)
            }
        }

        @Test func packing() {
            var source = Array("aaaaaabcdefffff".utf8CString), packed = [CChar](repeating: 0, count: 20), unpacked = packed
            source.withUnsafeMutableBufferPointer { source in
                packed.withUnsafeMutableBufferPointer { packed in
                    unpacked.withUnsafeMutableBufferPointer { unpacked in
                        var from = source.baseAddress, to = packed.baseAddress
                        PackBits(&from, &to, 15)
                        #expect(from == source.baseAddress! + 15)
                        let end = to
                        from = packed.baseAddress
                        to = unpacked.baseAddress
                        UnpackBits(&from, &to, 15)
                        #expect(from == end)
                    }
                }
            }
            #expect(source.prefix(15) == unpacked.prefix(15))
        }

        /// There is no Resource Manager.
        @Test func resources() {
            #expect(GetPicture(128) == nil)
            #expect(QDError() == -192)
        }
    }
}
