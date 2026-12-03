// ScrollRect and BitMapToRegion, as Inside Macintosh: Imaging With
// QuickDraw's "Basic QuickDraw" describes them.

import CQuickDraw
import GraphiteCore
import Graphite2D

private enum BitmapError {
    static let pixelMapTooDeep: Int16 = -148
    static let regionTooBig: Int16 = -500
}

/// Moves the current port's pixels in a rectangle, fills what they leave with
/// the background pattern, and puts that area in `updatergn`. The pen and the
/// clip region stay.
@c @implementation
public func ScrollRect(_ rp: UnsafeMutablePointer<CQuickDraw.Rect>?, _ dh: Int16, _ dv: Int16, _ updatergn: RgnHandle?) {
    guard let rp else { return fail() }
    let rect = GraphiteCore.Rect(rp.pointee)
    var update: Graphite2D.Region?
    drawing { update = $0.scroll(rect, dh: dh, dv: dv) }
    if let update, let updatergn { RegionStorage.store(update, in: updatergn) }
}

/// The region of a bitmap's set bits, in its bounds' coordinates. A pixel map
/// is taken too if it is 1 bit deep. A failure leaves the region as it was.
@c @implementation
public func BitMapToRegion(_ p0: RgnHandle?, _ p1: UnsafePointer<CQuickDraw.BitMap>?) -> Int16 {
    func finish(_ code: Int16) -> Int16 {
        cquickdraw_set_error(code)
        return code
    }
    guard let region = p0, var bitmap = p1 else { return finish(QuickDrawError.parameter) }
    // A color port's portBits stands for its world's pixel map.
    if UInt16(bitPattern: bitmap.pointee.rowBytes) & 0xC000 == 0xC000 {
        guard let base = bitmap.pointee.baseAddr,
              let world = Worlds.world(map: PixMapHandle(OpaquePointer(base))) else { return finish(QuickDrawError.parameter) }
        bitmap = UnsafeRawPointer(world.storage.map.pointee!).assumingMemoryBound(to: CQuickDraw.BitMap.self)
    }
    var rowBytes = Int(bitmap.pointee.rowBytes)
    if rowBytes < 0 {
        // A pixel map's rowBytes has its high bit set.
        let depth = UnsafeRawPointer(bitmap).load(fromByteOffset: MemoryLayout<CQuickDraw.PixMap>.offset(of: \.pixelSize)!,
                                                  as: Int16.self)
        guard depth == 1 else { return finish(BitmapError.pixelMapTooDeep) }
        rowBytes &= 0x3FFF
    }
    let bounds = GraphiteCore.Rect(bitmap.pointee.bounds)
    var runs: [GraphiteCore.Rect] = []
    if !bounds.isEmpty {
        guard let base = bitmap.pointee.baseAddr, rowBytes >= (bounds.width + 7) / 8 else {
            return finish(QuickDrawError.parameter)
        }
        let bytes = UnsafeRawPointer(base)
        for row in 0 ..< bounds.height {
            var start: Int?
            for column in 0 ... bounds.width {
                let isSet = column < bounds.width
                    && bytes.load(fromByteOffset: row * rowBytes + column / 8, as: UInt8.self) & (0x80 >> (column % 8)) != 0
                if isSet {
                    if start == nil { start = column }
                } else if let begun = start {
                    let top = Int(bounds.top) + row, left = Int(bounds.left)
                    runs.append(GraphiteCore.Rect(top: Int16(top), left: Int16(left + begun),
                                                  bottom: Int16(top + 1), right: Int16(left + column)))
                    start = nil
                }
            }
        }
    }
    let result = Graphite2D.Region(unionOf: runs)
    // rgnSize is 16 bits.
    guard result.record.count <= Int(UInt16.max) else { return finish(BitmapError.regionTooBig) }
    RegionStorage.store(result, in: region)
    return finish(QuickDrawError.none)
}
