// Asking about a region, and going through its rectangles.

import CQuickDraw
import GraphiteCore
import Graphite2D

/// Whether the handle holds a region's record.
@c @implementation
public func IsValidRgnHandle(_ rgn: RgnHandle?) -> QDBoolean { boolean(rgn.flatMap(RegionStorage.load) != nil) }

/// Whether it is one rectangle, as an empty region is.
@c @implementation
public func IsRegionRectangular(_ region: RgnHandle?) -> QDBoolean {
    guard let block = region?.pointee else {
        fail()
        return boolean(false)
    }
    succeed()
    return boolean(UInt16(bitPattern: block.pointee.rgnSize) <= 10)
}

/// Calls a routine with the region and no rectangle that counts, then with
/// each rectangle in the order asked for, then once more. A result other than
/// zero for a rectangle only skips the rest. The order has to say both ways.
@c @implementation
public func QDRegionToRects(_ rgn: RgnHandle?, _ dir: Int32, _ proc: RegionToRectsUPP?, _ userData: UnsafeMutableRawPointer?) -> Int32 {
    guard let proc, let rgn, let region = RegionStorage.load(rgn) else {
        fail()
        return Int32(QuickDrawError.parameter)
    }
    let direction = RegionDirection(rawValue: dir)
    guard !direction.isDisjoint(with: [.fromTop, .fromBottom]), !direction.isDisjoint(with: [.fromLeft, .fromRight]) else {
        fail()
        return Int32(QuickDrawError.parameter)
    }
    succeed()
    var bounds = region.bounds.c
    let begun = proc(UInt16(kQDRegionToRectsMsgInit), rgn, &bounds, userData)
    if begun != 0 { return begun }
    for rect in region.rectangles(from: direction) {
        var rect = rect.c
        if proc(UInt16(kQDRegionToRectsMsgParse), rgn, &rect, userData) != 0 { break }
    }
    return proc(UInt16(kQDRegionToRectsMsgTerminate), rgn, &bounds, userData)
}
