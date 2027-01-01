import Testing
import CQuickDraw
import GraphiteCore
import Graphite2D
@testable import GraphiteQuickDrawABI

private typealias CRect = CQuickDraw.Rect
private typealias CPoint = CQuickDraw.Point

extension QuickDrawTests {

    /// What the layers over QuickDraw draw in the current port, read back with its C calls.
    @Suite struct LayersAboveTests {

        @Test func anIconsPlotGoesInTheCurrentPort() {
            let port = UnsafeMutablePointer<GrafPort>.allocate(capacity: 1)
            let pixels = UnsafeMutablePointer<CChar>.allocate(capacity: 4 * 16)
            port.initialize(to: GrafPort())
            pixels.initialize(repeating: 0, count: 4 * 16)
            var saved: GrafPtr?
            GetPort(&saved)
            defer {
                SetPort(saved)
                ClosePort(port)
                port.deallocate()
                pixels.deallocate()
            }
            var box = CRect(top: 0, left: 0, bottom: 16, right: 32)
            OpenPort(port)
            var bits = BitMap(baseAddr: pixels, rowBytes: 4, bounds: box)
            SetPortBits(&bits)
            port.pointee.portRect = box
            RectRgn(port.pointee.visRgn, &box)
            var clip = CRect(top: 0, left: 0, bottom: 16, right: 6)
            RectRgn(port.pointee.clipRgn, &clip)

            // Black at 4 and 6 across, nothing at 5; the clip ends before 6.
            let image = PixelBuffer(bounds: GraphiteCore.Rect(top: 0, left: 0, bottom: 1, right: 3), format: .argb32)
            image.setValue(0xFF00_0000, column: 0, row: 0)
            image.setValue(0x0000_0000, column: 1, row: 0)
            image.setValue(0xFF00_0000, column: 2, row: 0)
            #expect(QuickDrawPorts.draw(IconPlot(bounds: GraphiteCore.Rect(top: 2, left: 4, bottom: 3, right: 7), image: image)))
            #expect(GetPixel(4, 2) == boolean(true))
            #expect(GetPixel(5, 2) == boolean(false))
            #expect(GetPixel(6, 2) == boolean(false))
            #expect(GetPixel(4, 3) == boolean(false))
        }

        @Test func aRegionGoesInARegionHandle() throws {
            let handle = try #require(NewRgn())
            defer { DisposeRgn(handle) }
            var region = Graphite2D.Region(rect: GraphiteCore.Rect(top: 0, left: 0, bottom: 10, right: 10))
            region = region.union(Graphite2D.Region(rect: GraphiteCore.Rect(top: 5, left: 5, bottom: 20, right: 20)))
            QuickDrawPorts.setRegion(UnsafeMutableRawPointer(handle), to: region)
            #expect(handle.pointee?.pointee.rgnBBox.right == 20)
            #expect(handle.pointee?.pointee.rgnBBox.top == 0)
            #expect(PtInRgn(CPoint(v: 15, h: 15), handle) == boolean(true))
            #expect(PtInRgn(CPoint(v: 15, h: 2), handle) == boolean(false))
            #expect(RegionStorage.load(handle) == region)
        }
    }
}
