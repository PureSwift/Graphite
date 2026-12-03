import Testing
import GraphiteCore
import Graphite2D

// Arithmetic whose intermediate values pass 32 bits, which an Int is only on
// some machines: there these trapped or came out wrong.
@Suite struct WideArithmeticTests {

    @Test func convertsBrightColors() {
        let white = RGBColor(red: 0xFFFF, green: 0xFFFF, blue: 0xFFFF)
        #expect(RGBColor(HSLColor(hue: 0, saturation: 0xFFFF, lightness: 0xFFFF)) == RGBColor(red: 0xFFFF, green: 0xFFFE, blue: 0xFFFE))
        #expect(RGBColor(HSVColor(hue: 0, saturation: 0, value: 0xFFFF)) == white)
        let red = RGBColor(red: 0xFFFF, green: 0, blue: 0)
        #expect(red.hsl == HSLColor(hue: 0, saturation: 0xFFFF, lightness: 0x7FFF))
        #expect(red.hsv == HSVColor(hue: 0, saturation: 0xFFFF, value: 0xFFFF))
        // A hue before red's, and one past it by most of a sixth.
        #expect(RGBColor(red: 0xFFFF, green: 0, blue: 0x8000).hsv.hue == 0xEAAB)
        #expect(RGBColor(red: 0, green: 0, blue: 0xFFFF).hsv.hue == 0xAAAA)
    }

    // The values Mac OS 9.2.2 gave (Utilities-macos-9.2.2-ppc.txt), and the
    // corners of the largest rectangle.
    @Test func findsAnglesInLargeRectangles() {
        let tall = Rect(top: 0, left: 0, bottom: 300, right: 100)
        #expect(tall.angle(to: Point(v: 50, h: -150)) == 279)
        let huge = Rect(top: -16000, left: -16000, bottom: 16000, right: 16000)
        #expect(huge.angle(to: Point(v: -100, h: -200)) == 296)
        let largest = Rect(top: -32767, left: -32767, bottom: 32767, right: 32767)
        #expect(largest.angle(to: Point(v: -32767, h: 32767)) == 45)
        #expect(largest.angle(to: Point(v: 32767, h: -32767)) == 225)
    }

    @Test func blendsBrightColors() {
        let color = TransferMode.blend.combine(isForeground: true, drawn: .white, existing: .white,
                                               fore: .black, back: .white,
                                               opColor: RGBColor(red: 0xFFFF, green: 0x8000, blue: 0))
        #expect(color == .white)
    }

    @Test func mapsBetweenLargeRectangles() {
        let source = Rect(top: 0, left: 0, bottom: 32767, right: 32767)
        let destination = Rect(top: -32767, left: -32767, bottom: 32767, right: 32767)
        let point = Point(v: 32767, h: 16384).mapped(from: source, to: destination)
        #expect(point == Point(v: 32767, h: 1))
        #expect(Point(v: 32767, h: 32767).scaled(from: source, to: destination) == Point(v: 32767, h: 32767))
        // Far past a coordinate's range.
        let one = Rect(top: 0, left: 0, bottom: 1, right: 1)
        #expect(Point(v: 32767, h: -32767).mapped(from: one, to: destination) == Point(v: 32767, h: -32768))
    }

    @Test func scalesFarPastThePort() throws {
        let source = try GraphicsWorld(bounds: Rect(top: 0, left: 0, bottom: 4, right: 4), depth: 32)
        source.port.eraseAll()
        source.port.perform(.paint, rect: Rect(top: 1, left: 1, bottom: 2, right: 2))
        let destination = try GraphicsWorld(bounds: Rect(top: 0, left: 0, bottom: 4, right: 4), depth: 32)
        destination.port.eraseAll()
        // Barely stretched, between rectangles far larger than either port.
        destination.port.copyBits(from: source.pixels,
                                  sourceRect: Rect(top: -32000, left: -32000, bottom: 32000, right: 32000),
                                  destinationRect: Rect(top: -32000, left: -32000, bottom: 32001, right: 32001))
        #expect(destination.pixels.color(at: Point(v: 2, h: 2)) == .black)
        #expect(destination.pixels.color(at: Point(v: 3, h: 3)) == .white)
    }
}
