import Foundation
import GraphiteCore
import Testing
@testable import Graphite2D

/// 'ppat' resources, built here field by field as Inside Macintosh:
/// Imaging With QuickDraw lays them out.
@Suite struct PixelPatternResourceTests {

    private static let red = RGBColor(red8: 0xFF, green8: 0, blue8: 0)
    private static let green = RGBColor(red8: 0, green8: 0xFF, blue8: 0)
    private static let blue = RGBColor(red8: 0, green8: 0, blue8: 0xFF)

    /// A resource with a pixel map of a given depth and rows, and a color
    /// table of red, green, blue and white.
    private func resource(type: UInt16 = 1, depth: UInt16, width: Int16, rows: [[UInt8]]) -> [UInt8] {
        let rowBytes = rows.first?.count ?? 0
        var writer = BigEndianWriter()
        writer.write(type)
        writer.write(UInt32(28))                                    // patMap
        writer.write(UInt32(28 + 50))                               // patData
        writer.write(UInt32(0))                                     // patXData
        writer.write(Int16(-1))                                     // patXValid
        writer.write(UInt32(0))                                     // patXMap
        writer.write(bytes: [0xAA, 0x55, 0xAA, 0x55, 0xAA, 0x55, 0xAA, 0x55])
        writer.write(UInt32(0))                                     // baseAddr
        writer.write(UInt16(0x8000 | UInt16(rowBytes)))
        writer.write(Rect(top: 0, left: 0, bottom: Int16(rows.count), right: width))
        writer.write(UInt16(0))                                     // pmVersion
        writer.write(UInt16(0))                                     // packType
        writer.write(UInt32(0))                                     // packSize
        writer.write(UInt32(0x0048_0000))                           // hRes
        writer.write(UInt32(0x0048_0000))                           // vRes
        writer.write(UInt16(0))                                     // pixelType
        writer.write(depth)                                         // pixelSize
        writer.write(UInt16(1))                                     // cmpCount
        writer.write(depth)                                         // cmpSize
        writer.write(UInt32(0))                                     // planeBytes
        writer.write(UInt32(28 + 50 + rowBytes * rows.count))       // pmTable
        writer.write(UInt32(0))                                     // pmReserved
        for row in rows { writer.write(bytes: row) }
        writer.write(bytes: ColorTable(colors: [Self.red, Self.green, Self.blue, .white]).clut)
        return writer.bytes
    }

    @Test func aPatternOfBitsIsOnlyItsRows() throws {
        let pattern = try Pattern(ppat: resource(type: 0, depth: 2, width: 4, rows: [[0x1B]]))
        #expect(pattern == .gray)
        #expect(pattern.tile == nil)
    }

    @Test func twoBitPixelsIndexTheColorTable() throws {
        // 00 01 10 11, then 11 10 01 00.
        let pattern = try Pattern(ppat: resource(depth: 2, width: 4, rows: [[0x1B], [0xE4]]))
        #expect(pattern.rows == Pattern.gray.rows)
        let tile = try #require(pattern.tile)
        #expect((tile.width, tile.height) == (4, 2))
        #expect(tile.colors == [Self.red, Self.green, Self.blue, .white, .white, Self.blue, Self.green, Self.red])
        // It repeats from the origin.
        #expect(tile.color(at: Point(v: 3, h: 5)) == Self.blue)
    }

    @Test func pixelsOfEachDepthAreRead() throws {
        let one = try #require(try Pattern(ppat: resource(depth: 1, width: 8, rows: [[0b0100_0001]])).tile)
        #expect(one.colors == [Self.red, Self.green, Self.red, Self.red, Self.red, Self.red, Self.red, Self.green])
        let four = try #require(try Pattern(ppat: resource(depth: 4, width: 2, rows: [[0x31]])).tile)
        #expect(four.colors == [.white, Self.green])
        let eight = try #require(try Pattern(ppat: resource(depth: 8, width: 2, rows: [[2, 0]])).tile)
        #expect(eight.colors == [Self.blue, Self.red])
        // A value past the table's end is black.
        #expect(try Pattern(ppat: resource(depth: 8, width: 1, rows: [[9]])).tile?.colors == [.black])
    }

    @Test func aRowsPaddingIsNotPixels() throws {
        // Three pixels of 2 bits in a row of two bytes.
        let tile = try #require(try Pattern(ppat: resource(depth: 2, width: 3, rows: [[0x1B, 0xFF]])).tile)
        #expect(tile.colors == [Self.red, Self.green, Self.blue])
    }

    @Test func aCutOffResourceIsRefused() throws {
        let whole = resource(depth: 2, width: 4, rows: [[0x1B], [0xE4]])
        #expect(throws: MacError.self) { try Pattern(ppat: Array(whole.prefix(20))) }
        #expect(throws: MacError.self) { try Pattern(ppat: Array(whole.prefix(60))) }
        #expect(throws: MacError.self) { try Pattern(ppat: Array(whole.prefix(79))) }
        #expect(throws: MacError.self) { try Pattern(ppat: Array(whole.dropLast(3))) }
        // A depth QuickDraw's indexed pixels don't come in.
        #expect(throws: MacError.self) { try Pattern(ppat: resource(depth: 16, width: 1, rows: [[0, 0]])) }
    }
}
