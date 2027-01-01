// ColorSync's calls that match QuickDraw's drawing. There is one profile
// here, the system's, which every device has: matching to it from itself
// changes no color, and there is no other for a program to give.

import CQuickDraw
import GraphiteCore

/// cmProfileError.
private let profileError: Int32 = -170

@c @implementation
public func CMEnableMatchingComment(_ enableIt: QDBoolean) {
    PicComment(Int16(enableIt != boolean(false) ? kQDEnableMatchingComment : kQDDisableMatchingComment), 0, nil)
}

/// No profile is the system's.
@c @implementation
public func NCMBeginMatching(_ src: OpaquePointer?, _ dst: OpaquePointer?, _ myRef: UnsafeMutablePointer<OpaquePointer?>?) -> Int32 {
    myRef?.pointee = nil
    guard src == nil, dst == nil else { return profileError }
    guard let myRef else { return Int32(QuickDrawError.parameter) }
    myRef.pointee = OpaquePointer(UnsafeMutableRawPointer.allocate(byteCount: 16, alignment: 8))
    return 0
}

@c @implementation
public func CMEndMatching(_ myRef: OpaquePointer?) {
    myRef.map { UnsafeMutableRawPointer($0).deallocate() }
}

/// The profiles a picture's comments hold are passed over.
@c @implementation
public func NCMDrawMatchedPicture(_ myPicture: UnsafeMutablePointer<UnsafeMutablePointer<CQuickDraw.Picture>?>?, _ dst: OpaquePointer?,
                                  _ myRect: UnsafeMutablePointer<CQuickDraw.Rect>?) {
    DrawPicture(myPicture, myRect)
}

@c @implementation
public func NCMUseProfileComment(_ prof: OpaquePointer?, _ flags: UInt32) -> Int32 { profileError }

/// There is no color world to give.
@c @implementation
public func CWMatchPixMap(_ cw: OpaquePointer?, _ myPixMap: UnsafeMutablePointer<CQuickDraw.PixMap>?, _ progressProc: UnsafeMutableRawPointer?,
                          _ refCon: UnsafeMutableRawPointer?) -> Int32 {
    Int32(QuickDrawError.parameter)
}

@c @implementation
public func CWCheckPixMap(_ cw: OpaquePointer?, _ myPixMap: UnsafeMutablePointer<CQuickDraw.PixMap>?, _ progressProc: UnsafeMutableRawPointer?,
                          _ refCon: UnsafeMutableRawPointer?, _ resultBitMap: UnsafeMutablePointer<CQuickDraw.BitMap>?) -> Int32 {
    Int32(QuickDrawError.parameter)
}
