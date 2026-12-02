// Points and rectangles, over GraphiteCore. Each writes its result through the
// caller's pointer, which may be one of its inputs; a NULL pointer is ignored.

import CQuickDraw
import GraphiteCore

// MARK: Points

@c @implementation
public func SetPt(_ pt: UnsafeMutablePointer<CQuickDraw.Point>?, _ h: Int16, _ v: Int16) {
    pt?.pointee = CPoint(v: v, h: h)
}

/// AddPt: src is added to dst.
@c @implementation
public func AddPt(_ src: CQuickDraw.Point, _ dst: UnsafeMutablePointer<CQuickDraw.Point>?) {
    guard let dst else { return }
    dst.pointee = (GraphiteCore.Point(dst.pointee) + GraphiteCore.Point(src)).c
}

/// SubPt: src is taken from dst.
@c @implementation
public func SubPt(_ src: CQuickDraw.Point, _ dst: UnsafeMutablePointer<CQuickDraw.Point>?) {
    guard let dst else { return }
    dst.pointee = (GraphiteCore.Point(dst.pointee) - GraphiteCore.Point(src)).c
}

@c @implementation
public func EqualPt(_ p1: CQuickDraw.Point, _ p2: CQuickDraw.Point) -> QDBoolean {
    boolean(GraphiteCore.Point(p1) == GraphiteCore.Point(p2))
}

// MARK: Rectangles

@c @implementation
public func SetRect(_ r: UnsafeMutablePointer<CQuickDraw.Rect>?, _ left: Int16, _ top: Int16, _ right: Int16, _ bottom: Int16) {
    r?.pointee = CRect(top: top, left: left, bottom: bottom, right: right)
}

@c @implementation
public func OffsetRect(_ r: UnsafeMutablePointer<CQuickDraw.Rect>?, _ dh: Int16, _ dv: Int16) {
    guard let r else { return }
    r.pointee = GraphiteCore.Rect(r.pointee).offsetBy(dh: dh, dv: dv).c
}

@c @implementation
public func InsetRect(_ r: UnsafeMutablePointer<CQuickDraw.Rect>?, _ dh: Int16, _ dv: Int16) {
    guard let r else { return }
    r.pointee = GraphiteCore.Rect(r.pointee).insetBy(dh: dh, dv: dv).c
}

@c @implementation
public func EmptyRect(_ r: UnsafePointer<CQuickDraw.Rect>?) -> QDBoolean {
    guard let r else { return boolean(true) }
    return boolean(GraphiteCore.Rect(r.pointee).isEmpty)
}

@c @implementation
public func EqualRect(_ r1: UnsafePointer<CQuickDraw.Rect>?, _ r2: UnsafePointer<CQuickDraw.Rect>?) -> QDBoolean {
    guard let r1, let r2 else { return boolean(false) }
    return boolean(GraphiteCore.Rect(r1.pointee) == GraphiteCore.Rect(r2.pointee))
}

@c @implementation
public func SectRect(_ s1: UnsafePointer<CQuickDraw.Rect>?, _ s2: UnsafePointer<CQuickDraw.Rect>?,
                     _ dest: UnsafeMutablePointer<CQuickDraw.Rect>?) -> QDBoolean {
    guard let s1, let s2, let dest else { return boolean(false) }
    let both = GraphiteCore.Rect(s1.pointee).intersection(GraphiteCore.Rect(s2.pointee))
    dest.pointee = both.c
    return boolean(!both.isEmpty)
}

@c @implementation
public func UnionRect(_ s1: UnsafePointer<CQuickDraw.Rect>?, _ s2: UnsafePointer<CQuickDraw.Rect>?,
                      _ dest: UnsafeMutablePointer<CQuickDraw.Rect>?) {
    guard let s1, let s2, let dest else { return }
    dest.pointee = GraphiteCore.Rect(s1.pointee).union(GraphiteCore.Rect(s2.pointee)).c
}

@c @implementation
public func PtInRect(_ p: CQuickDraw.Point, _ r: UnsafePointer<CQuickDraw.Rect>?) -> QDBoolean {
    guard let r else { return boolean(false) }
    return boolean(GraphiteCore.Rect(r.pointee).contains(GraphiteCore.Point(p)))
}

@c @implementation
public func Pt2Rect(_ p1: CQuickDraw.Point, _ p2: CQuickDraw.Point, _ dest: UnsafeMutablePointer<CQuickDraw.Rect>?) {
    dest?.pointee = GraphiteCore.Rect(enclosing: GraphiteCore.Point(p1), GraphiteCore.Point(p2)).c
}
