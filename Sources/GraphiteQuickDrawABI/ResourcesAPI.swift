// A picture's frame, PackBits, and the calls that read a resource, which find
// none: this library has no Resource Manager.

import CQuickDraw
import GraphiteCore
import Graphite2D

@c @implementation
public func QDGetPictureBounds(_ picH: UnsafeMutablePointer<UnsafeMutablePointer<CQuickDraw.Picture>?>?,
                               _ outRect: UnsafeMutablePointer<CQuickDraw.Rect>?) -> UnsafeMutablePointer<CQuickDraw.Rect>? {
    guard let picture = picH?.pointee, let outRect else {
        fail()
        return outRect
    }
    outRect.pointee = picture.pointee.picFrame
    succeed()
    return outRect
}

/// Packs `srcBytes` bytes, and moves both pointers past what they were used
/// for. The destination needs room for a byte more for every 127, rounded up.
@c @implementation
public func PackBits(_ srcPtr: UnsafeMutablePointer<UnsafeMutablePointer<CChar>?>?,
                     _ dstPtr: UnsafeMutablePointer<UnsafeMutablePointer<CChar>?>?, _ srcBytes: Int16) {
    guard let srcPtr, let dstPtr, let source = srcPtr.pointee, let destination = dstPtr.pointee, srcBytes > 0 else { return }
    let packed = Graphite2D.PackBits.pack(Array(UnsafeRawBufferPointer(start: source, count: Int(srcBytes))))
    for (index, byte) in packed.enumerated() { destination[index] = CChar(bitPattern: byte) }
    srcPtr.pointee = source + Int(srcBytes)
    dstPtr.pointee = destination + packed.count
}

/// Unpacks until it has `dstBytes` bytes, and never writes more.
@c @implementation
public func UnpackBits(_ srcPtr: UnsafeMutablePointer<UnsafeMutablePointer<CChar>?>?,
                       _ dstPtr: UnsafeMutablePointer<UnsafeMutablePointer<CChar>?>?, _ dstBytes: Int16) {
    guard let srcPtr, let dstPtr, var source = srcPtr.pointee, var destination = dstPtr.pointee else { return }
    var left = Int(dstBytes)
    while left > 0 {
        let flag = Int(Int8(truncatingIfNeeded: source.pointee))
        source += 1
        // -128 is nothing, as a Macintosh skipped it.
        if flag == -128 { continue }
        let length = flag >= 0 ? flag + 1 : 1 - flag
        let count = min(left, length)
        if flag >= 0 {
            for index in 0 ..< count { destination[index] = source[index] }
            source += length
        } else {
            for index in 0 ..< count { destination[index] = source.pointee }
            source += 1
        }
        destination += count
        left -= count
    }
    srcPtr.pointee = source
    dstPtr.pointee = destination
}

// MARK: Resources

@c @implementation
public func GetPicture(_ pictureID: Int16) -> UnsafeMutablePointer<UnsafeMutablePointer<CQuickDraw.Picture>?>? {
    fail(QuickDrawError.resourceNotFound)
    return nil
}

@c @implementation
public func GetPattern(_ patternID: Int16) -> UnsafeMutablePointer<UnsafeMutablePointer<CQuickDraw.Pattern>?>? {
    fail(QuickDrawError.resourceNotFound)
    return nil
}

/// Leaves the pattern as it was.
@c @implementation
public func GetIndPattern(_ thePat: UnsafeMutablePointer<CQuickDraw.Pattern>?, _ patternListID: Int16, _ index: Int16) {
    fail(QuickDrawError.resourceNotFound)
}

@c @implementation
public func GetCursor(_ cursorID: Int16) -> CursHandle? {
    fail(QuickDrawError.resourceNotFound)
    return nil
}
