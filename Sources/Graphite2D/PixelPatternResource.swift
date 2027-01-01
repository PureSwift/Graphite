// A pixel pattern read from a 'ppat' resource, as GetPixPat read it.

import Foundation
import GraphiteCore

public extension Pattern {

    /// A 'ppat' resource: a PixPat record, then what its offsets name, a
    /// pixel map, the pixels' rows and the pixel map's color table. A
    /// pattern of type 0 is only the record's eight rows of bits; one of
    /// type 1 has colors too, which are drawn in place of the bits. The
    /// pixels index the color table and are 1, 2, 4 or 8 bits each.
    ///
    /// A pattern of type 2 is one MakeRGBPat made, which isn't kept in a
    /// resource; it is read as its rows of bits.
    init(ppat bytes: some ContiguousBytes) throws(MacError) {
        let source = bytes.withUnsafeBytes { Array($0) }
        guard source.count >= 28 else { throw .mapRead }
        func word(_ offset: Int) -> Int { Int(source[offset]) << 8 | Int(source[offset + 1]) }
        func signed(_ offset: Int) -> Int { Int(Int16(truncatingIfNeeded: word(offset))) }
        func long(_ offset: Int) -> Int { word(offset) << 16 | word(offset + 2) }
        self.init(source[20 ..< 28])
        guard word(0) == 1 else { return }

        // The record's patMap and patData, then the pixel map's rowBytes,
        // bounds, pixelSize and pmTable.
        let map = long(2), data = long(6)
        guard map >= 28, map + 50 <= source.count else { throw .mapRead }
        let rowBytes = word(map + 4) & 0x3FFF
        let height = signed(map + 10) - signed(map + 6), width = signed(map + 12) - signed(map + 8)
        let depth = word(map + 32), table = long(map + 42)
        guard [1, 2, 4, 8].contains(depth), width > 0, height > 0, rowBytes * 8 >= width * depth,
              data >= 28, data + rowBytes * height <= source.count,
              table >= 28, table + 8 <= source.count else { throw .mapRead }
        let colors = try ColorTable(clut: Array(source[table...]))

        var tile: [RGBColor] = []
        tile.reserveCapacity(width * height)
        for row in 0 ..< height {
            for column in 0 ..< width {
                let bit = column * depth
                let byte = Int(source[data + row * rowBytes + bit / 8])
                tile.append(colors[(byte >> (8 - depth - bit % 8)) & ((1 << depth) - 1)])
            }
        }
        self.tile = PixelTile(width: width, height: height, colors: tile)
    }
}
