import Testing
import GraphiteCore
import Graphite2D

@Suite struct CopyBitsTests {

    let red = RGBColor(red8: 0xFF, green8: 0, blue8: 0)
    let blue = RGBColor(red8: 0, green8: 0, blue8: 0xFF)

    private func world(_ width: Int16, _ height: Int16, depth: Int) throws -> GraphicsWorld {
        let world = try GraphicsWorld(bounds: Rect(top: 0, left: 0, bottom: height, right: width), depth: depth)
        world.port.eraseAll()
        return world
    }

    @Test func copiesBetweenDepths() throws {
        let source = try world(4, 4, depth: 8)
        source.port.foreColor = red
        source.port.perform(.paint, rect: Rect(top: 0, left: 0, bottom: 2, right: 2))
        for depth in [16, 32, 8] {
            let destination = try world(4, 4, depth: depth)
            destination.port.copyBits(from: source.pixels, sourceRect: source.port.portRect, destinationRect: destination.port.portRect)
            #expect(destination.pixels.color(at: Point(v: 1, h: 1)) == red)
            #expect(destination.pixels.color(at: Point(v: 3, h: 3)) == .white)
        }
    }

    @Test func bitmapsAreColorized() throws {
        let bitmap = bitmapPort(width: 2, height: 1)
        bitmap.perform(.paint, rect: Rect(top: 0, left: 0, bottom: 1, right: 1))
        let destination = try world(2, 1, depth: 32)
        destination.port.foreColor = red
        destination.port.backColor = blue
        destination.port.copyBits(from: bitmap.pixels!, sourceRect: bitmap.portRect, destinationRect: destination.port.portRect)
        #expect(destination.pixels.color(at: Point(v: 0, h: 0)) == red)
        #expect(destination.pixels.color(at: Point(v: 0, h: 1)) == blue)
        // srcOr leaves what the clear bits fall on: here, the background
        // the port was erased to.
        destination.port.eraseAll()
        destination.port.foreColor = .black
        destination.port.copyBits(from: bitmap.pixels!, sourceRect: bitmap.portRect, destinationRect: destination.port.portRect, mode: .srcOr)
        #expect(destination.pixels.color(at: Point(v: 0, h: 0)) == .black)
        #expect(destination.pixels.color(at: Point(v: 0, h: 1)) == blue)
    }

    @Test func scaling() throws {
        let source = bitmapPort(width: 2, height: 2)
        source.perform(.paint, rect: Rect(top: 0, left: 0, bottom: 1, right: 1))
        source.perform(.paint, rect: Rect(top: 1, left: 1, bottom: 2, right: 2))
        let doubled = bitmapPort(width: 4, height: 4)
        doubled.copyBits(from: source.pixels!, sourceRect: source.portRect, destinationRect: doubled.portRect)
        #expect(snapshot(doubled) == """
        ##..
        ##..
        ..##
        ..##
        """)
        let halved = bitmapPort(width: 1, height: 1)
        halved.copyBits(from: doubled.pixels!, sourceRect: doubled.portRect, destinationRect: halved.portRect)
        #expect(snapshot(halved) == "#")
    }

    @Test func maskRegionsAndClipping() throws {
        let source = try world(4, 4, depth: 32)
        source.port.foreColor = red
        source.port.perform(.paint, rect: source.port.portRect)
        let destination = try world(4, 4, depth: 32)
        destination.port.clip(to: Rect(top: 0, left: 0, bottom: 4, right: 3))
        destination.port.copyBits(from: source.pixels, sourceRect: source.port.portRect, destinationRect: destination.port.portRect,
                                  mask: .oval(in: destination.port.portRect))
        #expect(destination.pixels.color(at: Point(v: 1, h: 1)) == red)
        #expect(destination.pixels.color(at: Point(v: 0, h: 0)) == .white)
        #expect(destination.pixels.color(at: Point(v: 1, h: 3)) == .white)
    }

    @Test func transparentAndArithmeticModes() throws {
        let source = try world(2, 1, depth: 32)
        source.pixels.setColor(red, at: Point(v: 0, h: 0))
        let destination = try world(2, 1, depth: 32)
        destination.port.backColor = .white
        destination.port.perform(.erase, rect: destination.port.portRect)
        destination.pixels.setColor(blue, at: Point(v: 0, h: 1))
        destination.port.copyBits(from: source.pixels, sourceRect: source.port.portRect, destinationRect: destination.port.portRect, mode: .transparent)
        #expect(destination.pixels.color(at: Point(v: 0, h: 0)) == red)
        #expect(destination.pixels.color(at: Point(v: 0, h: 1)) == blue)
        destination.port.copyBits(from: source.pixels, sourceRect: source.port.portRect, destinationRect: destination.port.portRect, mode: .addMin)
        #expect(destination.pixels.color(at: Point(v: 0, h: 1)) == blue)
    }

    @Test func copyMask() throws {
        let source = try world(2, 1, depth: 32)
        source.port.foreColor = red
        source.port.perform(.paint, rect: source.port.portRect)
        let mask = bitmapPort(width: 2, height: 1)
        mask.perform(.paint, rect: Rect(top: 0, left: 1, bottom: 1, right: 2))
        let destination = try world(2, 1, depth: 32)
        destination.port.copyMask(from: source.pixels, mask: mask.pixels!, sourceRect: source.port.portRect,
                                  maskRect: mask.portRect, destinationRect: destination.port.portRect)
        #expect(destination.pixels.color(at: Point(v: 0, h: 0)) == .white)
        #expect(destination.pixels.color(at: Point(v: 0, h: 1)) == red)
    }

    @Test func scrollRect() throws {
        let port = bitmapPort(width: 4, height: 3)
        port.perform(.paint, rect: Rect(top: 0, left: 0, bottom: 3, right: 1))
        let update = port.scroll(port.portRect, dh: 2, dv: 0)
        #expect(snapshot(port) == """
        ..#.
        ..#.
        ..#.
        """)
        #expect(update == Region(rect: Rect(top: 0, left: 0, bottom: 3, right: 2)))
        // Up, over itself.
        let column = bitmapPort(width: 1, height: 4)
        column.perform(.paint, rect: Rect(top: 2, left: 0, bottom: 3, right: 1))
        column.scroll(column.portRect, dh: 0, dv: -1)
        #expect(snapshot(column) == """
        .
        #
        .
        .
        """)
    }

    /// Pixels of the same format are copied a row at a time: each depth,
    /// unscaled and scaled, from partly outside the source, through a mask.
    @Test(arguments: [8, 16, 32]) func storedPixels(depth: Int) throws {
        let format = try #require(PixelFormat(depth: depth))
        let bounds = Rect(top: 0, left: 0, bottom: 8, right: 8)
        let source = PixelBuffer(bounds: bounds, format: format)
        for v: Int16 in 0 ..< 8 {
            for h: Int16 in 0 ..< 8 { source.setValue(UInt32(v) * 8 + UInt32(h) + 1, at: Point(v: v, h: h)) }
        }
        let port = Port(pixels: PixelBuffer(bounds: bounds, format: format))
        let target = try #require(port.pixels)
        var mask = Region(rect: bounds)
        mask = mask.subtracting(Region(rect: Rect(top: 3, left: 3, bottom: 5, right: 5)))
        // Column 7 of the destination would read the source's column 9.
        let sourceRect = Rect(top: 0, left: 2, bottom: 8, right: 10)
        port.copyBits(from: source, sourceRect: sourceRect, destinationRect: bounds, mask: mask)
        for v: Int16 in 0 ..< 8 {
            for h: Int16 in 0 ..< 8 {
                let point = Point(v: v, h: h)
                let expected = mask.contains(point) && h < 6 ? UInt32(v) * 8 + UInt32(h) + 3 : 0
                #expect(target.value(at: point) == expected, "\(h), \(v)")
            }
        }
        // Doubled: each source pixel is a square of four.
        port.copyBits(from: source, sourceRect: Rect(top: 0, left: 0, bottom: 4, right: 4), destinationRect: bounds)
        for v: Int16 in 0 ..< 8 {
            for h: Int16 in 0 ..< 8 {
                #expect(target.value(at: Point(v: v, h: h)) == UInt32(v / 2) * 8 + UInt32(h / 2) + 1, "\(h), \(v)")
            }
        }
        // Within one buffer, the pixels are read as they were.
        port.copyBits(from: target, sourceRect: bounds, destinationRect: Rect(top: 0, left: 1, bottom: 8, right: 9))
        #expect(target.value(at: Point(v: 0, h: 3)) == 2)
        #expect(target.value(at: Point(v: 0, h: 4)) == 2)
    }

    /// 16- and 32-bit pixels copied to the other depth convert as their
    /// colors do: every 16-bit value, and 32-bit ones of every component.
    @Test(arguments: [16, 32], [0, 0xFF] as [UInt8]) func convertedPixels(depth: Int, alpha: UInt8) throws {
        let bounds = Rect(top: 0, left: 0, bottom: 128, right: 256)
        let source = PixelBuffer(bounds: bounds, format: try #require(PixelFormat(depth: depth)))
        for row in 0 ..< 128 {
            for column in 0 ..< 256 {
                let index = UInt32(row * 256 + column)
                source.setValue(depth == 16 ? index : index &* 0x0002_0F3D, column: column, row: row)
            }
        }
        let port = Port(pixels: PixelBuffer(bounds: bounds, format: try #require(PixelFormat(depth: 48 - depth))))
        let target = try #require(port.pixels)
        target.alphaByte = alpha
        port.copyBits(from: source, sourceRect: bounds, destinationRect: bounds)
        let wrong = (0 ..< 128 * 256).filter { index in
            let column = index % 256, row = index / 256
            let expected = target.value(for: source.color(for: source.value(column: column, row: row)))
            return target.value(column: column, row: row) != expected
        }
        #expect(wrong.isEmpty)
    }
}
