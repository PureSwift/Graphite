import Testing
import GraphiteCore
import Graphite2D

@Suite struct HighlightingTests {

    let red = RGBColor(red8: 0xFF, green8: 0, blue8: 0)
    let blue = RGBColor(red8: 0, green8: 0, blue8: 0xFF)
    let shape = Rect(top: 2, left: 2, bottom: 6, right: 6)

    /// A white port, the background color, with a blue row through the shape.
    private func port(depth: Int) throws -> Port {
        let port = try GraphicsWorld(bounds: Rect(top: 0, left: 0, bottom: 8, right: 8), depth: depth).port
        port.eraseAll()
        port.highlightColor = red
        port.foreColor = blue
        port.perform(.paint, rect: Rect(top: 4, left: 0, bottom: 5, right: 8))
        return port
    }

    @Test(arguments: [8, 16, 32]) func exchangesTheBackgroundAndHighlightColors(depth: Int) throws {
        let port = try port(depth: depth)
        port.isHighlighting = true
        port.perform(.invert, rect: shape)
        #expect(port.pixels?.color(at: Point(v: 3, h: 3)) == red)
        #expect(port.pixels?.color(at: Point(v: 4, h: 3)) == blue)
        #expect(port.pixels?.color(at: Point(v: 1, h: 1)) == .white)
        port.perform(.invert, rect: shape)
        #expect(port.pixels?.color(at: Point(v: 3, h: 3)) == .white)
        #expect(port.pixels?.color(at: Point(v: 4, h: 3)) == blue)
    }

    @Test func invertsABitmap() throws {
        let port = try port(depth: 1)
        port.isHighlighting = true
        port.perform(.invert, rect: shape)
        #expect(port.pixels?.value(at: Point(v: 3, h: 3)) == 1)
        #expect(port.pixels?.value(at: Point(v: 4, h: 3)) == 0)
    }

    @Test func theModeAsksForItToo() throws {
        let port = try port(depth: 32)
        port.pen.mode = .hilite
        port.perform(.paint, rect: shape)
        #expect(port.pixels?.color(at: Point(v: 3, h: 3)) == red)
        #expect(port.pixels?.color(at: Point(v: 4, h: 3)) == blue)
    }

    @Test func onlyInvertingModesChange() throws {
        let port = try port(depth: 32)
        port.isHighlighting = true
        for mode in [TransferMode.patCopy, .srcOr, .blend, .notPatXor] { #expect(port.drawingMode(mode) == mode) }
        #expect(port.drawingMode(.srcXor) == .hilite && port.drawingMode(.patXor) == .hilite)
        port.isHighlighting = false
        #expect(port.drawingMode(.srcXor) == .srcXor)
    }

    @Test func copiesABitmapAsAHighlight() throws {
        let port = try port(depth: 32)
        let bits = try GraphicsWorld(bounds: Rect(top: 0, left: 0, bottom: 8, right: 8), depth: 1).port
        bits.eraseAll()
        bits.perform(.paint, rect: Rect(top: 0, left: 0, bottom: 8, right: 4))
        let all = Rect(top: 0, left: 0, bottom: 8, right: 8)
        port.isHighlighting = true
        port.foreColor = .black
        port.copyBits(from: bits, sourceRect: all, destinationRect: all, mode: .srcXor)
        #expect(port.pixels?.color(at: Point(v: 3, h: 3)) == red)
        #expect(port.pixels?.color(at: Point(v: 3, h: 4)) == .white)
        #expect(port.pixels?.color(at: Point(v: 4, h: 3)) == blue)
    }
}
