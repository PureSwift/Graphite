// Points, rectangles and regions between a port's coordinates and the
// screen's, the pattern origin, and angles as slopes.

import CQuickDraw
import GraphiteCore
import Graphite2D

/// Where a port's coordinates start on the screen, as an offset to add.
private func origin(_ port: CGrafPtr?) -> GraphiteCore.Point? { read(port, globalOffset) }

/// What to add to a point in a port's coordinates to have a global one.
func globalOffset(_ port: PortRef) -> GraphiteCore.Point {
    PortOrigins.offset(ofPortAt: UInt(bitPattern: UnsafeRawPointer(port.pointer)), pixelBounds: GraphiteCore.Rect(port.bounds))
}

private func convert<T>(_ value: UnsafeMutablePointer<T>?, _ port: CGrafPtr?, toGlobal: Bool,
                        _ offset: (T, GraphiteCore.Point) -> T?) -> UnsafeMutablePointer<T>? {
    guard let value, let origin = origin(port) else {
        fail()
        return value
    }
    let by = toGlobal ? origin : GraphiteCore.Point(v: 0, h: 0) - origin
    if let moved = offset(value.pointee, by) { value.pointee = moved } else { fail() }
    return value
}

private func move(_ point: CPoint, _ by: GraphiteCore.Point) -> CPoint? { (GraphiteCore.Point(point) + by).c }

private func move(_ rect: CRect, _ by: GraphiteCore.Point) -> CRect? { GraphiteCore.Rect(rect).offsetBy(dh: by.h, dv: by.v).c }

@c @implementation
public func QDLocalToGlobalPoint(_ port: CGrafPtr?, _ point: UnsafeMutablePointer<CQuickDraw.Point>?)
    -> UnsafeMutablePointer<CQuickDraw.Point>? {
    convert(point, port, toGlobal: true, move)
}

@c @implementation
public func QDGlobalToLocalPoint(_ port: CGrafPtr?, _ point: UnsafeMutablePointer<CQuickDraw.Point>?)
    -> UnsafeMutablePointer<CQuickDraw.Point>? {
    convert(point, port, toGlobal: false, move)
}

@c @implementation
public func QDLocalToGlobalRect(_ port: CGrafPtr?, _ bounds: UnsafeMutablePointer<CQuickDraw.Rect>?)
    -> UnsafeMutablePointer<CQuickDraw.Rect>? {
    convert(bounds, port, toGlobal: true, move)
}

@c @implementation
public func QDGlobalToLocalRect(_ port: CGrafPtr?, _ bounds: UnsafeMutablePointer<CQuickDraw.Rect>?)
    -> UnsafeMutablePointer<CQuickDraw.Rect>? {
    convert(bounds, port, toGlobal: false, move)
}

@c @implementation
public func QDLocalToGlobalRegion(_ port: CGrafPtr?, _ region: RgnHandle?) -> RgnHandle? {
    guard region != nil, let origin = origin(port) else {
        fail()
        return region
    }
    OffsetRgn(region, origin.h, origin.v)
    return region
}

@c @implementation
public func QDGlobalToLocalRegion(_ port: CGrafPtr?, _ region: RgnHandle?) -> RgnHandle? {
    guard region != nil, let origin = origin(port) else {
        fail()
        return region
    }
    OffsetRgn(region, 0 &- origin.h, 0 &- origin.v)
    return region
}

// MARK: Points and angles

/// The second point taken from the first: down in the high word and across in
/// the low one.
@c @implementation
public func DeltaPoint(_ ptA: CQuickDraw.Point, _ ptB: CQuickDraw.Point) -> Int {
    let delta = GraphiteCore.Point(ptA) - GraphiteCore.Point(ptB)
    return Int(Int32(delta.v) << 16 | Int32(UInt16(bitPattern: delta.h)))
}

@c @implementation
public func deltapoint(_ ptA: UnsafeMutablePointer<CQuickDraw.Point>?, _ ptB: UnsafeMutablePointer<CQuickDraw.Point>?) -> Int {
    guard let ptA, let ptB else { return 0 }
    return DeltaPoint(ptA.pointee, ptB.pointee)
}

@c @implementation
public func SlopeFromAngle(_ angle: Int16) -> Int32 { .init(truncatingIfNeeded: Graphite2D.slope(fromAngle: angle)) }

@c @implementation
public func AngleFromSlope(_ slope: Int32) -> Int16 { Graphite2D.angle(fromSlope: slope) }

// MARK: The pattern origin

/// Where the current port's patterns start from, added to a point to find its
/// pixel of the pattern.
@c @implementation
public func QDSetPatternOrigin(_ origin: CQuickDraw.Point) {
    guard let port = currentPort() else { return }
    PortExtras[port.pointer].patternOrigin = GraphiteCore.Point(origin)
}

@c @implementation
public func QDGetPatternOrigin(_ origin: UnsafeMutablePointer<CQuickDraw.Point>?) {
    guard let origin, let port = currentPort() else { return fail() }
    origin.pointee = PortExtras[port.pointer].patternOrigin.c
}
