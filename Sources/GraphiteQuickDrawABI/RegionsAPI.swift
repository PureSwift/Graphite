// The region calls that need no port, over Graphite2D's Region. Each sets what
// QDError gives: noErr, or paramErr for a NULL handle or a record that isn't a
// region, which leaves the destination as it was.

import CQuickDraw
import GraphiteCore
import Graphite2D

private func region(_ handle: RgnHandle?) -> Graphite2D.Region? {
    guard let handle, let region = RegionStorage.load(handle) else {
        fail()
        return nil
    }
    return region
}

private func put(_ region: Graphite2D.Region, in handle: RgnHandle?) {
    guard let handle else { return fail() }
    RegionStorage.store(region, in: handle)
    succeed()
}

/// Replaces a region by what `change` makes of it.
private func change(_ handle: RgnHandle?, _ change: (Graphite2D.Region) -> Graphite2D.Region) {
    guard let source = region(handle) else { return }
    put(change(source), in: handle)
}

private func combine(_ s1: RgnHandle?, _ s2: RgnHandle?, into dest: RgnHandle?,
                     _ combine: (Graphite2D.Region, Graphite2D.Region) -> Graphite2D.Region) {
    guard let first = region(s1), let second = region(s2) else { return }
    put(combine(first, second), in: dest)
}

@c @implementation
public func QDError() -> Int16 { cquickdraw_error() }

@c @implementation
public func NewRgn() -> RgnHandle! {
    succeed()
    return RegionStorage.make()
}

@c @implementation
public func DisposeRgn(_ rh: RgnHandle?) {
    guard let rh else { return fail() }
    RegionStorage.dispose(rh)
    succeed()
}

@c @implementation
public func CopyRgn(_ s: RgnHandle?, _ d: RgnHandle?) {
    guard let source = region(s) else { return }
    put(source, in: d)
}

@c @implementation
public func SetEmptyRgn(_ rh: RgnHandle?) {
    put(Graphite2D.Region(), in: rh)
}

@c @implementation
public func SetRectRgn(_ rh: RgnHandle?, _ left: Int16, _ top: Int16, _ right: Int16, _ bottom: Int16) {
    put(Graphite2D.Region(rect: GraphiteCore.Rect(top: top, left: left, bottom: bottom, right: right)), in: rh)
}

@c @implementation
public func RectRgn(_ rh: RgnHandle?, _ rect: UnsafePointer<CQuickDraw.Rect>?) {
    guard let rect else { return fail() }
    put(Graphite2D.Region(rect: GraphiteCore.Rect(rect.pointee)), in: rh)
}

@c @implementation
public func OffsetRgn(_ rh: RgnHandle?, _ dh: Int16, _ dv: Int16) {
    change(rh) { $0.offsetBy(dh: dh, dv: dv) }
}

@c @implementation
public func InsetRgn(_ rh: RgnHandle?, _ dh: Int16, _ dv: Int16) {
    change(rh) { $0.insetBy(dh: dh, dv: dv) }
}

@c @implementation
public func SectRgn(_ s1: RgnHandle?, _ s2: RgnHandle?, _ dest: RgnHandle?) {
    combine(s1, s2, into: dest) { $0.intersection($1) }
}

@c @implementation
public func UnionRgn(_ s1: RgnHandle?, _ s2: RgnHandle?, _ dest: RgnHandle?) {
    combine(s1, s2, into: dest) { $0.union($1) }
}

@c @implementation
public func DiffRgn(_ s1: RgnHandle?, _ s2: RgnHandle?, _ dest: RgnHandle?) {
    combine(s1, s2, into: dest) { $0.subtracting($1) }
}

@c @implementation
public func XorRgn(_ s1: RgnHandle?, _ s2: RgnHandle?, _ dest: RgnHandle?) {
    combine(s1, s2, into: dest) { $0.symmetricDifference($1) }
}

@c @implementation
public func EmptyRgn(_ rh: RgnHandle?) -> QDBoolean {
    guard let source = region(rh) else { return boolean(true) }
    succeed()
    return boolean(source.isEmpty)
}

@c @implementation
public func EqualRgn(_ r1: RgnHandle?, _ r2: RgnHandle?) -> QDBoolean {
    guard let first = region(r1), let second = region(r2) else { return boolean(false) }
    succeed()
    return boolean(first == second)
}

@c @implementation
public func PtInRgn(_ p: CQuickDraw.Point, _ rh: RgnHandle?) -> QDBoolean {
    guard let source = region(rh) else { return boolean(false) }
    succeed()
    return boolean(source.contains(GraphiteCore.Point(p)))
}

@c @implementation
public func RectInRgn(_ rp: UnsafePointer<CQuickDraw.Rect>?, _ rh: RgnHandle?) -> QDBoolean {
    guard let rp, let source = region(rh) else { return boolean(false) }
    succeed()
    return boolean(source.intersects(GraphiteCore.Rect(rp.pointee)))
}
