// FrameRect, PaintRect, EraseRect, InvertRect and FillRect, and the same for
// ovals, round rectangles, arcs and regions, in the current port, through its
// procedures. FillRect and the other fills leave their pattern in the port's
// fillPat.

import CQuickDraw
import GraphiteCore
import Graphite2D

/// Puts the pattern in the port's fillPat; false without a pattern or a port.
func filling(_ pattern: UnsafePointer<CQuickDraw.Pattern>?) -> Bool {
    guard let pattern, let port = currentPort() else {
        fail()
        return false
    }
    port.fillPat = pattern.pointee
    return true
}

// MARK: Rect

@c @implementation
public func FrameRect(_ r: UnsafePointer<CQuickDraw.Rect>?) {
    draw(.frame, rect: r)
}

@c @implementation
public func PaintRect(_ r: UnsafePointer<CQuickDraw.Rect>?) {
    draw(.paint, rect: r)
}

@c @implementation
public func EraseRect(_ r: UnsafePointer<CQuickDraw.Rect>?) {
    draw(.erase, rect: r)
}

@c @implementation
public func InvertRect(_ r: UnsafePointer<CQuickDraw.Rect>?) {
    draw(.invert, rect: r)
}

@c @implementation
public func FillRect(_ r: UnsafePointer<CQuickDraw.Rect>?, _ pat: UnsafePointer<CQuickDraw.Pattern>?) {
    guard filling(pat) else { return }
    draw(.fill, rect: r)
}

// MARK: Oval

@c @implementation
public func FrameOval(_ r: UnsafePointer<CQuickDraw.Rect>?) {
    draw(.frame, oval: r)
}

@c @implementation
public func PaintOval(_ r: UnsafePointer<CQuickDraw.Rect>?) {
    draw(.paint, oval: r)
}

@c @implementation
public func EraseOval(_ r: UnsafePointer<CQuickDraw.Rect>?) {
    draw(.erase, oval: r)
}

@c @implementation
public func InvertOval(_ r: UnsafePointer<CQuickDraw.Rect>?) {
    draw(.invert, oval: r)
}

@c @implementation
public func FillOval(_ r: UnsafePointer<CQuickDraw.Rect>?, _ pat: UnsafePointer<CQuickDraw.Pattern>?) {
    guard filling(pat) else { return }
    draw(.fill, oval: r)
}

// MARK: RoundRect

@c @implementation
public func FrameRoundRect(_ r: UnsafePointer<CQuickDraw.Rect>?, _ ow: Int16, _ oh: Int16) {
    draw(.frame, roundRect: r, ow, oh)
}

@c @implementation
public func PaintRoundRect(_ r: UnsafePointer<CQuickDraw.Rect>?, _ ow: Int16, _ oh: Int16) {
    draw(.paint, roundRect: r, ow, oh)
}

@c @implementation
public func EraseRoundRect(_ r: UnsafePointer<CQuickDraw.Rect>?, _ ow: Int16, _ oh: Int16) {
    draw(.erase, roundRect: r, ow, oh)
}

@c @implementation
public func InvertRoundRect(_ r: UnsafePointer<CQuickDraw.Rect>?, _ ow: Int16, _ oh: Int16) {
    draw(.invert, roundRect: r, ow, oh)
}

@c @implementation
public func FillRoundRect(_ r: UnsafePointer<CQuickDraw.Rect>?, _ ow: Int16, _ oh: Int16, _ pat: UnsafePointer<CQuickDraw.Pattern>?) {
    guard filling(pat) else { return }
    draw(.fill, roundRect: r, ow, oh)
}

// MARK: Arc

@c @implementation
public func FrameArc(_ r: UnsafePointer<CQuickDraw.Rect>?, _ start: Int16, _ angle: Int16) {
    draw(.frame, arc: r, start, angle)
}

@c @implementation
public func PaintArc(_ r: UnsafePointer<CQuickDraw.Rect>?, _ start: Int16, _ angle: Int16) {
    draw(.paint, arc: r, start, angle)
}

@c @implementation
public func EraseArc(_ r: UnsafePointer<CQuickDraw.Rect>?, _ start: Int16, _ angle: Int16) {
    draw(.erase, arc: r, start, angle)
}

@c @implementation
public func InvertArc(_ r: UnsafePointer<CQuickDraw.Rect>?, _ start: Int16, _ angle: Int16) {
    draw(.invert, arc: r, start, angle)
}

@c @implementation
public func FillArc(_ r: UnsafePointer<CQuickDraw.Rect>?, _ start: Int16, _ angle: Int16, _ pat: UnsafePointer<CQuickDraw.Pattern>?) {
    guard filling(pat) else { return }
    draw(.fill, arc: r, start, angle)
}

// MARK: Rgn

@c @implementation
public func FrameRgn(_ rh: RgnHandle?) {
    draw(.frame, region: rh)
}

@c @implementation
public func PaintRgn(_ rh: RgnHandle?) {
    draw(.paint, region: rh)
}

@c @implementation
public func EraseRgn(_ rh: RgnHandle?) {
    draw(.erase, region: rh)
}

@c @implementation
public func InvertRgn(_ rh: RgnHandle?) {
    draw(.invert, region: rh)
}

@c @implementation
public func FillRgn(_ rh: RgnHandle?, _ pat: UnsafePointer<CQuickDraw.Pattern>?) {
    guard filling(pat) else { return }
    draw(.fill, region: rh)
}
