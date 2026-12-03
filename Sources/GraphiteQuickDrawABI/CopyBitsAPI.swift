// CopyBits and CopyMask between black and white bitmaps. A destination with
// the current port's pixels is drawn into as the port: within its clip and
// visible regions, and not with its pen hidden. Another bitmap is limited
// only by its bounds and the mask region. Either takes the port's colors.

import CQuickDraw
import GraphiteCore
import Graphite2D

/// The port to copy into `bits` through; nil, with QDError set, if there is
/// none to be had.
private func destination(_ bits: CBitMap) -> Graphite2D.Port? {
    guard let record = currentPort() else { return nil }
    let current = enginePort(record.pointee)
    if bits.baseAddr == record.pointee.portBits.baseAddr {
        return current.isPenVisible ? current : nil
    }
    guard let buffer = pixels(of: bits) else {
        fail()
        return nil
    }
    let port = Graphite2D.Port(pixels: buffer)
    port.foreColor = current.foreColor
    port.backColor = current.backColor
    return port
}

@c @implementation
public func CopyBits(_ src_bitmap: UnsafeMutablePointer<CQuickDraw.BitMap>?, _ dst_bitmap: UnsafeMutablePointer<CQuickDraw.BitMap>?,
                     _ src_rect: UnsafePointer<CQuickDraw.Rect>?, _ dst_rect: UnsafePointer<CQuickDraw.Rect>?,
                     _ mode: Int16, _ mask: RgnHandle?) {
    guard let src_bitmap, let dst_bitmap, let src_rect, let dst_rect,
          let source = pixels(of: src_bitmap.pointee) else { return fail() }
    var region: Graphite2D.Region?
    if let mask {
        guard let loaded = RegionStorage.load(mask) else { return fail() }
        region = loaded
    }
    guard let port = destination(dst_bitmap.pointee) else { return }
    port.copyBits(from: source, sourceRect: GraphiteCore.Rect(src_rect.pointee),
                  destinationRect: GraphiteCore.Rect(dst_rect.pointee), mode: TransferMode(rawValue: mode), mask: region)
}

@c @implementation
public func CopyMask(_ srcbp: UnsafeMutablePointer<CQuickDraw.BitMap>?, _ mskbp: UnsafeMutablePointer<CQuickDraw.BitMap>?,
                     _ dstbp: UnsafeMutablePointer<CQuickDraw.BitMap>?, _ srcrp: UnsafePointer<CQuickDraw.Rect>?,
                     _ mskrp: UnsafePointer<CQuickDraw.Rect>?, _ dstrp: UnsafePointer<CQuickDraw.Rect>?) {
    guard let srcbp, let mskbp, let dstbp, let srcrp, let mskrp, let dstrp,
          let source = pixels(of: srcbp.pointee), let mask = pixels(of: mskbp.pointee) else { return fail() }
    guard let port = destination(dstbp.pointee) else { return }
    port.copyMask(from: source, mask: mask, sourceRect: GraphiteCore.Rect(srcrp.pointee),
                  maskRect: GraphiteCore.Rect(mskrp.pointee), destinationRect: GraphiteCore.Rect(dstrp.pointee))
}
