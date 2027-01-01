import Testing
import GraphiteCore
import Graphite2D

@Suite struct IconCompositingTests {

    /// Four pixels in a row: red, red at half strength, none, blue.
    private func plot(left: Int16, top: Int16) -> IconPlot {
        let image = PixelBuffer(bounds: Rect(top: 0, left: 0, bottom: 1, right: 4), format: .argb32)
        for (column, value) in ([0xFFFF_0000, 0x80FF_0000, 0x00FF_0000, 0xFF00_00FF] as [UInt32]).enumerated() {
            image.setValue(value, column: column, row: 0)
        }
        return IconPlot(bounds: Rect(top: top, left: left, bottom: top + 1, right: left + 4), image: image)
    }

    private func whitePort() -> Port {
        let pixels = PixelBuffer(bounds: Rect(top: 0, left: 0, bottom: 4, right: 8), format: .argb32)
        pixels.fill(pixels.bounds, with: 0xFFFF_FFFF)
        return Port(pixels: pixels)
    }

    private func color(_ port: Port, _ h: Int16, _ v: Int16) -> UInt32? {
        port.pixels?.color(at: Point(v: v, h: h)).map { UInt32($0.red >> 8) << 16 | UInt32($0.green >> 8) << 8 | UInt32($0.blue >> 8) }
    }

    @Test func pixelsGoOverWhatIsUnderThemByTheMask() {
        let port = whitePort()
        port.draw(plot(left: 2, top: 1))
        #expect(color(port, 2, 1) == 0xFF0000)
        // (255 * 128 + 255 * 128) >> 8 and (0 * 128 + 255 * 128) >> 8.
        #expect(color(port, 3, 1) == 0xFF7F7F)
        #expect(color(port, 4, 1) == 0xFFFFFF)
        #expect(color(port, 5, 1) == 0x0000FF)
        #expect(color(port, 1, 1) == 0xFFFFFF)
        #expect(color(port, 2, 0) == 0xFFFFFF)
        #expect(color(port, 2, 2) == 0xFFFFFF)
    }

    @Test func theClipAndVisibleRegionsKeepPixelsOut() {
        let port = whitePort()
        port.clipRegion = Region(rect: Rect(top: 0, left: 0, bottom: 4, right: 3))
        port.draw(plot(left: 2, top: 1))
        #expect(color(port, 2, 1) == 0xFF0000)
        #expect(color(port, 5, 1) == 0xFFFFFF)

        let hidden = whitePort()
        hidden.visibleRegion = Region(rect: Rect(top: 0, left: 5, bottom: 4, right: 8))
        hidden.draw(plot(left: 2, top: 1))
        #expect(color(hidden, 2, 1) == 0xFFFFFF)
        #expect(color(hidden, 5, 1) == 0x0000FF)
    }

    @Test func whatIsOutsideThePixelsIsLeftOut() {
        let port = whitePort()
        port.draw(plot(left: 6, top: 3))
        #expect(color(port, 6, 3) == 0xFF0000)
        #expect(color(port, 7, 3) == 0xFF7F7F)
        port.draw(plot(left: -3, top: 0))
        #expect(color(port, 0, 0) == 0x0000FF)
    }

    @Test func aHiddenPenShowsNothing() {
        let port = whitePort()
        port.pen.visibility = -1
        port.draw(plot(left: 2, top: 1))
        #expect(color(port, 2, 1) == 0xFFFFFF)
    }
}
