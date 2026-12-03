import Testing
import CQuickDraw
@testable import GraphiteQuickDrawABI

private typealias CRect = CQuickDraw.Rect

extension QuickDrawTests {

    /// ScrollRect and BitMapToRegion over a 16 by 4 bitmap.
    @Suite struct BitmapTests {

        private func withPort(_ body: (UnsafeMutablePointer<GrafPort>, UnsafeMutablePointer<UInt8>) throws -> Void) rethrows {
            let port = UnsafeMutablePointer<GrafPort>.allocate(capacity: 1)
            let pixels = UnsafeMutablePointer<UInt8>.allocate(capacity: 2 * 4)
            port.initialize(to: GrafPort())
            pixels.initialize(repeating: 0, count: 2 * 4)
            OpenPort(port)
            var box = CRect(top: 0, left: 0, bottom: 4, right: 16)
            var bits = BitMap(baseAddr: UnsafeMutableRawPointer(pixels).assumingMemoryBound(to: CChar.self),
                              rowBytes: 2, bounds: box)
            SetPortBits(&bits)
            port.pointee.portRect = box
            RectRgn(port.pointee.visRgn, &box)
            defer {
                ClosePort(port)
                port.deallocate()
                pixels.deallocate()
            }
            try body(port, pixels)
        }

        @Test func scrollingMovesPixelsAndGivesTheAreaLeft() throws {
            try withPort { port, pixels in
                var dot = CRect(top: 0, left: 0, bottom: 1, right: 1)
                PaintRect(&dot)
                MoveTo(3, 2)
                let update = try #require(NewRgn())
                defer { DisposeRgn(update) }
                var all = port.pointee.portRect
                ScrollRect(&all, 2, 1, update)
                #expect(QDError() == 0)
                #expect(GetPixel(2, 1) == boolean(true))
                #expect(GetPixel(0, 0) == boolean(false))
                // The row above and the two columns left of what moved.
                let area = try #require(RegionStorage.load(update))
                #expect(area.rectangles.map { [$0.top, $0.left, $0.bottom, $0.right] }
                    == [[0, 0, 1, 16], [1, 0, 4, 2]])
                #expect(port.pointee.pnLoc.h == 3 && port.pointee.pnLoc.v == 2)
            }
        }

        @Test func aBitmapsSetBitsMakeARegion() throws {
            try withPort { port, pixels in
                var rect = CRect(top: 1, left: 3, bottom: 3, right: 11)
                PaintRect(&rect)
                let region = try #require(NewRgn())
                defer { DisposeRgn(region) }
                var bits = port.pointee.portBits
                #expect(BitMapToRegion(region, &bits) == 0)
                let record = try #require(region.pointee?.pointee)
                #expect(record.rgnSize == 10)
                let box = record.rgnBBox
                #expect([box.top, box.left, box.bottom, box.right] == [1, 3, 3, 11])
            }
        }

        @Test func aDeepPixelMapIsRefused() throws {
            let region = try #require(NewRgn())
            defer { DisposeRgn(region) }
            var map = PixMap()
            map.rowBytes = Int16(bitPattern: 0x8002)
            map.pixelSize = 8
            let result = withUnsafePointer(to: &map) {
                $0.withMemoryRebound(to: BitMap.self, capacity: 1) { BitMapToRegion(region, $0) }
            }
            #expect(result == -148)
            #expect(QDError() == -148)
        }
    }
}
