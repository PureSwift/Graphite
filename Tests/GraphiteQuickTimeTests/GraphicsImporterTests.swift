import Testing
import GraphiteCore
import Graphite2D
@testable import GraphiteQuickTime

struct GraphicsImporterTests {

    /// A version 1 picture, four pixels square, that paints its frame.
    private var file: [UInt8] {
        let frame: [UInt8] = [0, 0, 0, 0, 0, 4, 0, 4]
        let body: [UInt8] = [0, 0] + frame + [0x11, 0x01, 0x31] + frame + [0xFF]
        return [UInt8](repeating: 0, count: 512) + body
    }

    @Test func boundsAreThePicturesFrame() throws {
        let importer = try GraphicsImporter(file: file)
        #expect(importer.naturalBounds == Rect(top: 0, left: 0, bottom: 4, right: 4))
        #expect(importer.boundsRect == importer.naturalBounds)
    }

    @Test func drawingNeedsAPort() throws {
        let importer = try GraphicsImporter(file: file)
        #expect(throws: MacError.self) { try importer.draw() }
    }

    @Test func drawsIntoItsPort() throws {
        let pixels = PixelBuffer(bounds: Rect(top: 0, left: 0, bottom: 4, right: 4), format: .argb32)
        let importer = try GraphicsImporter(file: file)
        importer.port = Port(pixels: pixels)
        try importer.draw()
        #expect(pixels.color(for: pixels.value(column: 1, row: 1)) == .black)
    }

    @Test func refusesAFileWithNoPicture() {
        #expect(throws: MacError.self) { try GraphicsImporter(file: [UInt8](repeating: 0, count: 100)) }
    }
}
