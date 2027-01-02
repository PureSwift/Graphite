import Testing
import GraphiteCore
import Graphite2D

@Suite struct PictureEncodingTests {

    private func pixels(_ bounds: Rect) -> PixelBuffer {
        let buffer = PixelBuffer(bounds: bounds, format: .argb32)
        buffer.fill(bounds, with: 0xFFFF_FFFF)
        return buffer
    }

    @Test func aPictureOfPixelsDrawsThemBack() throws {
        let bounds = Rect(top: 10, left: 20, bottom: 50, right: 320)
        let source = pixels(bounds)
        source.fill(Rect(top: 20, left: 40, bottom: 30, right: 200), with: 0xFFCC_3300)
        source.setValue(0xFF00_00FF, at: Point(v: 49, h: 319))

        let bytes = Picture.bytes(drawing: source, frame: bounds)
        #expect(Int(bytes[0]) << 8 | Int(bytes[1]) == bytes.count & 0xFFFF)
        #expect(bytes.count % 2 == 0)
        let picture = try Picture(bytes: bytes)
        #expect(picture.frame == bounds)
        #expect(picture.version == 2)

        let destination = pixels(bounds)
        destination.fill(bounds, with: 0xFF00_0000)
        picture.draw(in: Port(pixels: destination), destination: bounds)
        #expect(destination.bytes == source.bytes)
    }

    @Test func aNarrowPictureIsNotPacked() throws {
        let bounds = Rect(top: 0, left: 0, bottom: 3, right: 1)
        let source = pixels(bounds)
        source.setValue(0xFF12_3456, at: Point(v: 1, h: 0))
        let picture = try Picture(bytes: Picture.bytes(drawing: source, frame: bounds))
        let destination = pixels(bounds)
        picture.draw(in: Port(pixels: destination), destination: bounds)
        #expect(destination.bytes == source.bytes)
    }

    @Test func indexedPixelsAreWrittenAsTheirColors() throws {
        let bounds = Rect(top: 0, left: 0, bottom: 4, right: 16)
        let source = PixelBuffer(bounds: bounds, format: .indexed(depth: 1))
        source.setValue(1, at: Point(v: 2, h: 5))
        let picture = try Picture(bytes: Picture.bytes(drawing: source, frame: bounds))
        let destination = pixels(bounds)
        destination.fill(bounds, with: 0xFF80_8080)
        picture.draw(in: Port(pixels: destination), destination: bounds)
        #expect(destination.value(at: Point(v: 2, h: 5)) == 0xFF00_0000)
        #expect(destination.value(at: Point(v: 2, h: 6)) == 0xFFFF_FFFF)
    }

    @Test func thePictureScalesToItsFrame() throws {
        let bounds = Rect(top: 0, left: 0, bottom: 2, right: 8)
        let source = pixels(bounds)
        source.fill(Rect(top: 0, left: 0, bottom: 2, right: 4), with: 0xFF00_00FF)
        let frame = Rect(top: 0, left: 0, bottom: 4, right: 16)
        let picture = try Picture(bytes: Picture.bytes(drawing: source, frame: frame))
        #expect(picture.frame == frame)
        let destination = pixels(frame)
        picture.draw(in: Port(pixels: destination), destination: frame)
        #expect(destination.value(at: Point(v: 3, h: 7)) == 0xFF00_00FF)
        #expect(destination.value(at: Point(v: 3, h: 8)) == 0xFFFF_FFFF)
    }
}
