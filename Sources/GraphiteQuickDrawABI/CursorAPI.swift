// The cursor. There is no display, so the library keeps which cursor is set and
// whether it is hidden, as Graphite's engine does, and draws nothing.

import CQuickDraw
import GraphiteCore
import Graphite2D

private enum Cursors {
    nonisolated(unsafe) static var state = CursorState()
}

private func rows(_ bits: CQuickDraw.Bits16) -> [UInt16] {
    withUnsafeBytes(of: bits) { Array($0.bindMemory(to: UInt16.self)) }
}

private func set(_ data: CQuickDraw.Bits16, _ mask: CQuickDraw.Bits16, _ hotSpot: CPoint) {
    Cursors.state.set(Graphite2D.Cursor(data: rows(data), mask: rows(mask), hotSpot: GraphiteCore.Point(hotSpot)))
}

@c @implementation
public func InitCursor() {
    Cursors.state.initialize()
    succeed()
}

@c @implementation
public func SetCursor(_ cp: UnsafeMutablePointer<CQuickDraw.Cursor>?) {
    guard let cp else { return fail() }
    set(cp.pointee.data, cp.pointee.mask, cp.pointee.hotSpot)
    succeed()
}

@c @implementation
public func HideCursor() {
    Cursors.state.hide()
    succeed()
}

@c @implementation
public func ShowCursor() {
    Cursors.state.show()
    succeed()
}

/// Hides the cursor until the mouse next moves, which it never does here.
@c @implementation
public func ObscureCursor() {
    succeed()
}

/// Hides the cursor if it is over the rectangle. Without a mouse it always
/// counts as hidden, so that the ShowCursor that follows is matched.
@c @implementation
public func ShieldCursor(_ rp: UnsafeMutablePointer<CQuickDraw.Rect>?, _ p: CQuickDraw.Point) {
    Cursors.state.hide()
    succeed()
}

/// 'crsr' resources need a Resource Manager, which this library does not have.
@c @implementation
public func GetCCursor(_ p0: Int16) -> CCrsrHandle? {
    fail(QuickDrawError.resourceNotFound)
    return nil
}

@c @implementation
public func SetCCursor(_ p0: CCrsrHandle?) {
    guard let cursor = p0?.pointee else { return fail() }
    set(cursor.pointee.crsr1Data, cursor.pointee.crsrMask, cursor.pointee.crsrHotSpot)
    succeed()
}

/// Frees the handle and the cursor record, which the program made itself, as
/// GetCCursor makes none.
@c @implementation
public func DisposeCCursor(_ p0: CCrsrHandle?) {
    succeed()
}

/// Makes room for a larger cursor; there is none to make here.
@c @implementation
public func AllocCursor() {
    succeed()
}
