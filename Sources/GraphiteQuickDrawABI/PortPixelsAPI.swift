// A port's pixels: locking them, the buffer Mac OS X drew windows through,
// saving the pixels under a region, and a pixel map's fields.

import CQuickDraw
import GraphiteCore
import Graphite2D

private func status(_ code: Int16) -> Int16 {
    cquickdraw_set_error(code)
    return code
}

/// Pixels here are always where they are.
@c @implementation
public func LockPortBits(_ port: GrafPtr?) -> Int16 { status(port == nil ? QuickDrawError.parameter : QuickDrawError.none) }

@c @implementation
public func UnlockPortBits(_ port: GrafPtr?) -> Int16 { status(port == nil ? QuickDrawError.parameter : QuickDrawError.none) }

// MARK: The buffer

// Drawing goes straight to the pixels: there is no buffer, so nothing in one
// waits to be flushed.

@c @implementation
public func QDIsPortBuffered(_ port: CGrafPtr?) -> QDBoolean { boolean(false) }

@c @implementation
public func QDIsPortBufferDirty(_ port: CGrafPtr?) -> QDBoolean { boolean(false) }

@c @implementation
public func QDGetDirtyRegion(_ port: CGrafPtr?, _ rgn: RgnHandle?) -> Int32 {
    guard port != nil, let rgn else { return Int32(status(QuickDrawError.parameter)) }
    RegionStorage.store(Graphite2D.Region(), in: rgn)
    return Int32(status(QuickDrawError.none))
}

private func marking(_ port: CGrafPtr?, _ area: Bool) -> Int32 {
    Int32(status(port != nil && area ? QuickDrawError.none : QuickDrawError.parameter))
}

@c @implementation
public func QDSetDirtyRegion(_ port: CGrafPtr?, _ rgn: RgnHandle?) -> Int32 {
    // Unlike adding to it, which a port without a buffer ignores.
    Int32(status(QuickDrawError.parameter))
}

@c @implementation
public func QDAddRectToDirtyRegion(_ inPort: CGrafPtr?, _ inBounds: UnsafePointer<CQuickDraw.Rect>?) -> Int32 {
    marking(inPort, inBounds != nil)
}

@c @implementation
public func QDAddRegionToDirtyRegion(_ inPort: CGrafPtr?, _ inRegion: RgnHandle?) -> Int32 { marking(inPort, inRegion != nil) }

// MARK: Saving pixels

/// The pixel values of a region of the port that was current, by its
/// rectangles.
private struct SavedBits {
    var runs: [(rect: GraphiteCore.Rect, values: [UInt32])]

    nonisolated(unsafe) static var all: [QDRegionBitsRef: SavedBits] = [:]
}

/// The current port's pixels within a region, in its coordinates; NULL without
/// a region or a port with pixels. Only what drawing could reach is saved.
@c @implementation
public func QDSaveRegionBits(_ region: RgnHandle?) -> QDRegionBitsRef? {
    guard let record = currentPort(), let region = region.flatMap(RegionStorage.load) else {
        fail()
        return nil
    }
    let port = enginePort(record)
    guard let pixels = port.pixels else {
        fail()
        return nil
    }
    let runs = region.intersection(port.drawableRegion).rectangles.map { rect -> (GraphiteCore.Rect, [UInt32]) in
        var values: [UInt32] = []
        values.reserveCapacity(rect.width * rect.height)
        for v in rect.top ..< rect.bottom {
            for h in rect.left ..< rect.right { values.append(pixels.value(at: GraphiteCore.Point(v: v, h: h)) ?? 0) }
        }
        return (rect, values)
    }
    // The reference is only an address of its own.
    let ref = QDRegionBitsRef(UnsafeMutableRawPointer.allocate(byteCount: 1, alignment: 1))
    SavedBits.all[ref] = SavedBits(runs: runs)
    succeed()
    return ref
}

/// Puts back what was saved of the region in the current port, and disposes of
/// it.
@c @implementation
public func QDRestoreRegionBits(_ region: RgnHandle?, _ regionBits: QDRegionBitsRef?) -> Int32 {
    guard let region = region.flatMap(RegionStorage.load), let regionBits, let saved = SavedBits.all[regionBits],
          let record = currentPort() else { return Int32(status(QuickDrawError.parameter)) }
    let port = enginePort(record)
    let area = region.intersection(port.drawableRegion)
    if let pixels = port.pixels {
        for (rect, values) in saved.runs {
            var index = 0
            for v in rect.top ..< rect.bottom {
                for h in rect.left ..< rect.right {
                    let point = GraphiteCore.Point(v: v, h: h)
                    if area.contains(point) { pixels.setValue(values[index], at: point) }
                    index += 1
                }
            }
        }
    }
    return QDDisposeRegionBits(regionBits)
}

@c @implementation
public func QDDisposeRegionBits(_ regionBits: QDRegionBitsRef?) -> Int32 {
    guard let regionBits, SavedBits.all.removeValue(forKey: regionBits) != nil else {
        return Int32(status(QuickDrawError.parameter))
    }
    UnsafeMutableRawPointer(regionBits).deallocate()
    return Int32(status(QuickDrawError.none))
}

// MARK: Pixel maps

private func map(_ handle: PixMapHandle?) -> CPixMap? {
    guard let map = handle?.pointee else {
        fail()
        return nil
    }
    succeed()
    return map.pointee
}

@c @implementation
public func GetPixBounds(_ pixMap: PixMapHandle?, _ bounds: UnsafeMutablePointer<CQuickDraw.Rect>?)
    -> UnsafeMutablePointer<CQuickDraw.Rect>? {
    guard let bounds, let map = map(pixMap) else {
        fail()
        return bounds
    }
    bounds.pointee = map.bounds
    return bounds
}

@c @implementation
public func GetPixDepth(_ pixMap: PixMapHandle?) -> Int16 { map(pixMap)?.pixelSize ?? 0 }

/// Without the flags that share its word.
@c @implementation
public func GetPixRowBytes(_ pm: PixMapHandle?) -> Int32 { map(pm).map { Int32(UInt16(bitPattern: $0.rowBytes) & 0x3FFF) } ?? 0 }
