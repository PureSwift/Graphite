// A color icon plotted, and as the record a program holds after GetCIcon.

import Foundation
import GraphiteCore

extension ColorIcon {

    /// PlotCIcon: the icon stretched or shrunk to a rectangle, each of the
    /// rectangle's pixels the icon's nearest, with its mask. Nil for an empty
    /// rectangle.
    public func plot(in rect: Rect) -> IconPlot? {
        let width = rect.width, height = rect.height
        guard width > 0, height > 0, width <= Int(Int16.max), height <= Int(Int16.max) else { return nil }
        let buffer = PixelBuffer(bounds: Rect(top: 0, left: 0, bottom: Int16(height), right: Int16(width)), format: .argb32)
        for row in 0 ..< height {
            let sourceRow = row * bounds.height / height
            for column in 0 ..< width {
                buffer.setValue(image[sourceRow * bounds.width + column * bounds.width / width], column: column, row: row)
            }
        }
        return IconPlot(bounds: rect, image: buffer)
    }
}

/// A 'cicn' resource as the parts of the CIcon record that a program reads
/// after GetCIcon, on a processor of 32 bits: the resource's numbers in the
/// host's byte order, and the addresses left for whoever owns the memory.
public struct ColorIconStorage: Sendable {

    /// The record: the pixel map (50 bytes), the mask's and the 1-bit
    /// image's bitmaps (14 each) and the handle of the pixels (4), then the
    /// mask's rows and the 1-bit image's. The addresses in it are zero.
    public var record: [UInt8]

    /// The pixel map's color table: its seed, flags and size, then each
    /// entry's value and color.
    public var colorTable: [UInt8]

    /// The pixel map's rows.
    public var pixels: [UInt8]

    /// Where in the record the 1-bit image's rows start; the mask's start
    /// at `maskDataOffset`.
    public var bitmapDataOffset: Int

    /// Where the addresses go in the record: the handle of the pixel map's
    /// color table, the mask's bits, the 1-bit image's bits and the handle
    /// of the pixels.
    public static let colorTableOffset = 42, maskAddressOffset = 50, bitmapAddressOffset = 64, pixelsOffset = 78
    /// Where the mask's rows start in the record.
    public static let maskDataOffset = 82

    /// The widths of the record's fields before the data: a pixel map's,
    /// two bitmaps' and a handle's.
    private static let bitmapFields = [4, 2, 2, 2, 2, 2]
    private static let recordFields = [4, 2, 2, 2, 2, 2, 2, 2, 4, 4, 4, 2, 2, 2, 2, 4, 4, 4] + bitmapFields + bitmapFields + [4]

    /// Takes a resource apart. What `ColorIcon` can't read is an error here
    /// too.
    public init(cicn bytes: some ContiguousBytes) throws(MacError) {
        _ = try ColorIcon(cicn: bytes)
        let source = bytes.withUnsafeBytes { Array($0) }
        func word(_ offset: Int) -> Int { Int(source[offset]) << 8 | Int(source[offset + 1]) }
        func signed(_ offset: Int) -> Int { Int(Int16(truncatingIfNeeded: word(offset))) }
        let height = signed(10) - signed(6)
        let rowBytes = word(4) & 0x3FFF, maskRowBytes = word(54), bitmapRowBytes = word(68)
        let tableStart = Self.maskDataOffset + (maskRowBytes + bitmapRowBytes) * height
        let entries = word(tableStart + 6) + 1
        let pixelStart = tableStart + 8 + entries * 8

        var header = Self.hostOrder(source[..<Self.maskDataOffset], fields: Self.recordFields)
        for offset in [0, Self.colorTableOffset, Self.maskAddressOffset, Self.bitmapAddressOffset, Self.pixelsOffset] {
            header.replaceSubrange(offset ..< offset + 4, with: [0, 0, 0, 0])
        }
        record = header + source[Self.maskDataOffset ..< tableStart]
        bitmapDataOffset = Self.maskDataOffset + maskRowBytes * height
        colorTable = Self.hostOrder(source[tableStart ..< pixelStart], fields: [4, 2, 2] + [Int](repeating: 2, count: entries * 4))
        pixels = Array(source[pixelStart ..< pixelStart + rowBytes * height])
    }

    /// Big-endian numbers of the widths given, one after another, as the
    /// host keeps them.
    private static func hostOrder(_ bytes: ArraySlice<UInt8>, fields: [Int]) -> [UInt8] {
        #if _endian(big)
        return Array(bytes)
        #else
        var out: [UInt8] = []
        out.reserveCapacity(bytes.count)
        var start = bytes.startIndex
        for width in fields {
            out += bytes[start ..< start + width].reversed()
            start += width
        }
        return out
        #endif
    }
}
