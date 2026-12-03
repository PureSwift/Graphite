// FrameRect, PaintRect, EraseRect, InvertRect and FillRect, and the same for
// ovals, round rectangles, arcs and regions, in the current port. FillRect and
// the other fills leave their pattern in the port's fillPat.

import CQuickDraw
import GraphiteCore
import Graphite2D

private func shape(_ rect: UnsafePointer<CQuickDraw.Rect>?, _ draw: (Graphite2D.Port, GraphiteCore.Rect) -> Void) {
    guard let rect else { return fail() }
    drawing { draw($0, GraphiteCore.Rect(rect.pointee)) }
}

private func shape(_ handle: RgnHandle?, _ operation: ShapeOperation) {
    guard let handle, let region = RegionStorage.load(handle) else { return fail() }
    drawing { $0.perform(operation, region: region) }
}

/// The fill with a pattern, which the port keeps; nil without a pattern or a
/// port.
private func filling(_ pattern: UnsafePointer<CQuickDraw.Pattern>?) -> ShapeOperation? {
    guard let pattern, let port = currentPort() else {
        fail()
        return nil
    }
    port.pointee.fillPat = pattern.pointee
    return .fill(Graphite2D.Pattern(pattern.pointee))
}

// MARK: Rect

@c @implementation
public func FrameRect(_ r: UnsafePointer<CQuickDraw.Rect>?) {
    shape(r) { $0.perform(.frame, rect: $1) }
}

@c @implementation
public func PaintRect(_ r: UnsafePointer<CQuickDraw.Rect>?) {
    shape(r) { $0.perform(.paint, rect: $1) }
}

@c @implementation
public func EraseRect(_ r: UnsafePointer<CQuickDraw.Rect>?) {
    shape(r) { $0.perform(.erase, rect: $1) }
}

@c @implementation
public func InvertRect(_ r: UnsafePointer<CQuickDraw.Rect>?) {
    shape(r) { $0.perform(.invert, rect: $1) }
}

@c @implementation
public func FillRect(_ r: UnsafePointer<CQuickDraw.Rect>?, _ pat: UnsafePointer<CQuickDraw.Pattern>?) {
    guard let fill = filling(pat) else { return }
    shape(r) { $0.perform(fill, rect: $1) }
}

// MARK: Oval

@c @implementation
public func FrameOval(_ r: UnsafePointer<CQuickDraw.Rect>?) {
    shape(r) { $0.perform(.frame, oval: $1) }
}

@c @implementation
public func PaintOval(_ r: UnsafePointer<CQuickDraw.Rect>?) {
    shape(r) { $0.perform(.paint, oval: $1) }
}

@c @implementation
public func EraseOval(_ r: UnsafePointer<CQuickDraw.Rect>?) {
    shape(r) { $0.perform(.erase, oval: $1) }
}

@c @implementation
public func InvertOval(_ r: UnsafePointer<CQuickDraw.Rect>?) {
    shape(r) { $0.perform(.invert, oval: $1) }
}

@c @implementation
public func FillOval(_ r: UnsafePointer<CQuickDraw.Rect>?, _ pat: UnsafePointer<CQuickDraw.Pattern>?) {
    guard let fill = filling(pat) else { return }
    shape(r) { $0.perform(fill, oval: $1) }
}

// MARK: RoundRect

@c @implementation
public func FrameRoundRect(_ r: UnsafePointer<CQuickDraw.Rect>?, _ ow: Int16, _ oh: Int16) {
    shape(r) { $0.perform(.frame, roundRect: $1, ovalWidth: ow, ovalHeight: oh) }
}

@c @implementation
public func PaintRoundRect(_ r: UnsafePointer<CQuickDraw.Rect>?, _ ow: Int16, _ oh: Int16) {
    shape(r) { $0.perform(.paint, roundRect: $1, ovalWidth: ow, ovalHeight: oh) }
}

@c @implementation
public func EraseRoundRect(_ r: UnsafePointer<CQuickDraw.Rect>?, _ ow: Int16, _ oh: Int16) {
    shape(r) { $0.perform(.erase, roundRect: $1, ovalWidth: ow, ovalHeight: oh) }
}

@c @implementation
public func InvertRoundRect(_ r: UnsafePointer<CQuickDraw.Rect>?, _ ow: Int16, _ oh: Int16) {
    shape(r) { $0.perform(.invert, roundRect: $1, ovalWidth: ow, ovalHeight: oh) }
}

@c @implementation
public func FillRoundRect(_ r: UnsafePointer<CQuickDraw.Rect>?, _ ow: Int16, _ oh: Int16, _ pat: UnsafePointer<CQuickDraw.Pattern>?) {
    guard let fill = filling(pat) else { return }
    shape(r) { $0.perform(fill, roundRect: $1, ovalWidth: ow, ovalHeight: oh) }
}

// MARK: Arc

@c @implementation
public func FrameArc(_ r: UnsafePointer<CQuickDraw.Rect>?, _ start: Int16, _ angle: Int16) {
    shape(r) { $0.perform(.frame, arc: $1, startAngle: start, arcAngle: angle) }
}

@c @implementation
public func PaintArc(_ r: UnsafePointer<CQuickDraw.Rect>?, _ start: Int16, _ angle: Int16) {
    shape(r) { $0.perform(.paint, arc: $1, startAngle: start, arcAngle: angle) }
}

@c @implementation
public func EraseArc(_ r: UnsafePointer<CQuickDraw.Rect>?, _ start: Int16, _ angle: Int16) {
    shape(r) { $0.perform(.erase, arc: $1, startAngle: start, arcAngle: angle) }
}

@c @implementation
public func InvertArc(_ r: UnsafePointer<CQuickDraw.Rect>?, _ start: Int16, _ angle: Int16) {
    shape(r) { $0.perform(.invert, arc: $1, startAngle: start, arcAngle: angle) }
}

@c @implementation
public func FillArc(_ r: UnsafePointer<CQuickDraw.Rect>?, _ start: Int16, _ angle: Int16, _ pat: UnsafePointer<CQuickDraw.Pattern>?) {
    guard let fill = filling(pat) else { return }
    shape(r) { $0.perform(fill, arc: $1, startAngle: start, arcAngle: angle) }
}

// MARK: Rgn

@c @implementation
public func FrameRgn(_ rh: RgnHandle?) {
    shape(rh, .frame)
}

@c @implementation
public func PaintRgn(_ rh: RgnHandle?) {
    shape(rh, .paint)
}

@c @implementation
public func EraseRgn(_ rh: RgnHandle?) {
    shape(rh, .erase)
}

@c @implementation
public func InvertRgn(_ rh: RgnHandle?) {
    shape(rh, .invert)
}

@c @implementation
public func FillRgn(_ rh: RgnHandle?, _ pat: UnsafePointer<CQuickDraw.Pattern>?) {
    guard let fill = filling(pat) else { return }
    shape(rh, fill)
}
