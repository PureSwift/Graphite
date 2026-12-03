// OpenPoly and ClosePoly, OpenRgn and CloseRgn, and the polygon calls.

import CQuickDraw
import GraphiteCore
import Graphite2D

// MARK: Recording

@c @implementation
public func OpenRgn() {
    drawing { $0.beginRegion() }
}

/// With no region open the one given is emptied, with no error, as Mac OS
/// 9.2.2 left it.
@c @implementation
public func CloseRgn(_ rh: RgnHandle?) {
    var region = Graphite2D.Region()
    drawing { region = $0.endRegion() ?? region }
    guard let rh else { return fail() }
    if QDError() == QuickDrawError.none { RegionStorage.store(region, in: rh) }
}

@c @implementation
public func OpenPoly() -> PolyHandle? {
    guard let record = currentPort() else { return nil }
    let handle = PolygonStorage.make()
    drawing { $0.beginPolygon() }
    var recordings = Recordings[record.pointer]
    recordings.polygon?.handle = handle
    Recordings[record.pointer] = recordings
    return handle
}

@c @implementation
public func ClosePoly() {
    guard let record = currentPort() else { return }
    let handle = Recordings[record.pointer].polygon?.handle
    var polygon: Graphite2D.Polygon?
    drawing { polygon = $0.endPolygon() }
    if let handle, let polygon { PolygonStorage.store(polygon, in: handle) }
}

// MARK: Polygons

@c @implementation
public func KillPoly(_ poly: PolyHandle?) {
    guard let poly else { return fail() }
    Recordings.forget(poly)
    PolygonStorage.dispose(poly)
    succeed()
}

private func change(_ poly: PolyHandle?, _ transform: (Graphite2D.Polygon) -> Graphite2D.Polygon) {
    guard let poly, let polygon = PolygonStorage.load(poly) else { return fail() }
    PolygonStorage.store(transform(polygon), in: poly)
    succeed()
}

@c @implementation
public func OffsetPoly(_ poly: PolyHandle?, _ dh: Int16, _ dv: Int16) {
    change(poly) { polygon in
        Graphite2D.Polygon(points: polygon.points.map { $0 + GraphiteCore.Point(v: dv, h: dh) })
    }
}

private func shape(_ poly: PolyHandle?, _ operation: ShapeOperation) {
    guard let poly, let polygon = PolygonStorage.load(poly) else { return fail() }
    drawing { $0.perform(operation, polygon: polygon) }
}

@c @implementation
public func FramePoly(_ poly: PolyHandle?) {
    shape(poly, .frame)
}

@c @implementation
public func PaintPoly(_ poly: PolyHandle?) {
    shape(poly, .paint)
}

@c @implementation
public func ErasePoly(_ poly: PolyHandle?) {
    shape(poly, .erase)
}

@c @implementation
public func InvertPoly(_ poly: PolyHandle?) {
    shape(poly, .invert)
}

@c @implementation
public func FillPoly(_ poly: PolyHandle?, _ pat: UnsafePointer<CQuickDraw.Pattern>?) {
    guard let fill = filling(pat) else { return }
    shape(poly, fill)
}

// MARK: Mapping

private func rects(_ source: UnsafePointer<CRect>?, _ destination: UnsafePointer<CRect>?)
    -> (GraphiteCore.Rect, GraphiteCore.Rect)? {
    guard let source, let destination else {
        fail()
        return nil
    }
    succeed()
    return (GraphiteCore.Rect(source.pointee), GraphiteCore.Rect(destination.pointee))
}

@c @implementation
public func ScalePt(_ pt: UnsafeMutablePointer<CQuickDraw.Point>?, _ srcr: UnsafePointer<CQuickDraw.Rect>?, _ dstr: UnsafePointer<CQuickDraw.Rect>?) {
    guard let pt, let (from, to) = rects(srcr, dstr) else { return fail() }
    pt.pointee = GraphiteCore.Point(pt.pointee).scaled(from: from, to: to).c
}

@c @implementation
public func MapPt(_ pt: UnsafeMutablePointer<CQuickDraw.Point>?, _ srcr: UnsafePointer<CQuickDraw.Rect>?, _ dstr: UnsafePointer<CQuickDraw.Rect>?) {
    guard let pt, let (from, to) = rects(srcr, dstr) else { return fail() }
    pt.pointee = GraphiteCore.Point(pt.pointee).mapped(from: from, to: to).c
}

@c @implementation
public func MapRect(_ r: UnsafeMutablePointer<CQuickDraw.Rect>?, _ srcr: UnsafePointer<CQuickDraw.Rect>?, _ dstr: UnsafePointer<CQuickDraw.Rect>?) {
    guard let r, let (from, to) = rects(srcr, dstr) else { return fail() }
    r.pointee = GraphiteCore.Rect(r.pointee).mapped(from: from, to: to).c
}

@c @implementation
public func MapRgn(_ rh: RgnHandle?, _ srcr: UnsafePointer<CQuickDraw.Rect>?, _ dstr: UnsafePointer<CQuickDraw.Rect>?) {
    guard let rh, let region = RegionStorage.load(rh), let (from, to) = rects(srcr, dstr) else { return fail() }
    RegionStorage.store(region.mapped(from: from, to: to), in: rh)
}

@c @implementation
public func MapPoly(_ poly: PolyHandle?, _ srcr: UnsafePointer<CQuickDraw.Rect>?, _ dstr: UnsafePointer<CQuickDraw.Rect>?) {
    guard let (from, to) = rects(srcr, dstr) else { return }
    change(poly) { $0.mapped(from: from, to: to) }
}
