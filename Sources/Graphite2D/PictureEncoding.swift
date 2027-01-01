// A picture made of pixels: what a program that has drawn an image somewhere
// can hand on as a 'PICT', as the Scrapbook or a paint program did. The picture
// is a version 2 one holding a single DirectBitsRect (Inside Macintosh:
// Imaging With QuickDraw, A-17), its rows packed a component at a time.

import GraphiteCore

extension Picture {

    /// A picture's bytes, from picSize, that draw `pixels` over `frame`.
    /// The pixels are written 32 bits deep whatever their own depth is.
    public static func bytes(drawing pixels: PixelBuffer, frame: Rect) -> [UInt8] {
        var data: [UInt8] = []
        func word(_ value: some BinaryInteger) { data += [UInt8(truncatingIfNeeded: value >> 8), UInt8(truncatingIfNeeded: value)] }
        func long(_ value: UInt32) { word(value >> 16); word(value & 0xFFFF) }
        func rect(_ rect: Rect) { for value in [rect.top, rect.left, rect.bottom, rect.right] { word(UInt16(bitPattern: value)) } }

        let bounds = pixels.bounds
        let width = max(0, pixels.width), height = max(0, pixels.height)
        let rowBytes = width * 4
        let isPacked = rowBytes >= 8

        word(0)                                     // picSize, filled in below
        rect(frame)
        word(0x0011); word(0x02FF)                  // version 2
        word(0x0C00)                                // header: extended version 2, 72 dpi
        word(0xFFFE); word(0)
        long(0x0048_0000); long(0x0048_0000)
        rect(frame)
        long(0)
        word(0x0001); word(10); rect(frame)         // clip
        word(0x009A)                                // DirectBitsRect
        long(0x0000_00FF)                           // baseAddr
        word(UInt16(rowBytes & 0x3FFF) | 0x8000)
        rect(bounds)
        word(0)                                     // pmVersion
        word(isPacked ? 4 : 1)                      // packType
        long(0)                                     // packSize
        long(0x0048_0000); long(0x0048_0000)
        word(16)                                    // pixelType: RGBDirect
        word(32)                                    // pixelSize
        word(3); word(8)                            // cmpCount, cmpSize
        long(0); long(0); long(0)                   // planeBytes, pmTable, pmReserved
        rect(bounds)                                // srcRect
        rect(frame)                                 // dstRect
        word(0)                                     // srcCopy

        for row in 0 ..< height {
            var red = [UInt8](), green = [UInt8](), blue = [UInt8]()
            for column in 0 ..< width {
                let color = pixels.color(for: pixels.value(column: column, row: row))
                red.append(UInt8(color.red >> 8))
                green.append(UInt8(color.green >> 8))
                blue.append(UInt8(color.blue >> 8))
            }
            if isPacked {
                let packed = PackBits.pack(red + green + blue)
                if rowBytes > 250 { word(packed.count) } else { data.append(UInt8(packed.count)) }
                data += packed
            } else {
                for column in 0 ..< width { data += [0xFF, red[column], green[column], blue[column]] }
            }
        }
        if data.count % 2 == 1 { data.append(0) }
        word(0x00FF)                                // the end
        data[0] = UInt8(truncatingIfNeeded: data.count >> 8)
        data[1] = UInt8(truncatingIfNeeded: data.count)
        return data
    }
}
