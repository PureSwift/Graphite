// Carbon's accessors of QuickDraw's globals. They read and write the
// program's QDGlobals, which InitGraf gave; before it, what InitGraf would put
// there is read, and nothing but the random seed can be set.

import CQuickDraw
import GraphiteCore
import Graphite2D

@c @implementation
public func GetQDGlobalsRandomSeed() -> Int {
    succeed()
    return globals().map { Int($0.pointee.randSeed) } ?? Int(Int32(bitPattern: Seed.unbound))
}

@c @implementation
public func SetQDGlobalsRandomSeed(_ randomSeed: Int) {
    if let globals = globals() {
        globals.pointee.randSeed = .init(truncatingIfNeeded: randomSeed)
    } else {
        Seed.unbound = UInt32(truncatingIfNeeded: randomSeed)
    }
    succeed()
}

/// A cursor as a program has it.
func record(of cursor: Graphite2D.Cursor) -> CQuickDraw.Cursor {
    var record = CQuickDraw.Cursor()
    withUnsafeMutableBytes(of: &record.data) { $0.copyBytes(from: cursor.data.withUnsafeBytes { Array($0) }) }
    withUnsafeMutableBytes(of: &record.mask) { $0.copyBytes(from: cursor.mask.withUnsafeBytes { Array($0) }) }
    record.hotSpot = cursor.hotSpot.c
    return record
}

@c @implementation
public func GetQDGlobalsArrow(_ arrow: UnsafeMutablePointer<CQuickDraw.Cursor>?) -> UnsafeMutablePointer<CQuickDraw.Cursor>? {
    guard let arrow else {
        fail()
        return nil
    }
    arrow.pointee = globals()?.pointee.arrow ?? record(of: .arrow)
    succeed()
    return arrow
}

@c @implementation
public func SetQDGlobalsArrow(_ arrow: UnsafePointer<CQuickDraw.Cursor>?) {
    guard let arrow, let globals = globals() else { return fail() }
    globals.pointee.arrow = arrow.pointee
    succeed()
}

private func give(_ result: UnsafeMutablePointer<CQuickDraw.Pattern>?, _ field: KeyPath<CQuickDraw.QDGlobals, CPattern>,
                  _ standard: Graphite2D.Pattern) -> UnsafeMutablePointer<CQuickDraw.Pattern>? {
    guard let result else {
        fail()
        return nil
    }
    result.pointee = globals()?.pointee[keyPath: field] ?? standard.c
    succeed()
    return result
}

@c @implementation
public func GetQDGlobalsDarkGray(_ dkGray: UnsafeMutablePointer<CQuickDraw.Pattern>?) -> UnsafeMutablePointer<CQuickDraw.Pattern>? {
    give(dkGray, \.dkGray, .darkGray)
}

@c @implementation
public func GetQDGlobalsLightGray(_ ltGray: UnsafeMutablePointer<CQuickDraw.Pattern>?) -> UnsafeMutablePointer<CQuickDraw.Pattern>? {
    give(ltGray, \.ltGray, .lightGray)
}

@c @implementation
public func GetQDGlobalsGray(_ gray: UnsafeMutablePointer<CQuickDraw.Pattern>?) -> UnsafeMutablePointer<CQuickDraw.Pattern>? {
    give(gray, \.gray, .gray)
}

@c @implementation
public func GetQDGlobalsBlack(_ black: UnsafeMutablePointer<CQuickDraw.Pattern>?) -> UnsafeMutablePointer<CQuickDraw.Pattern>? {
    give(black, \.black, .black)
}

@c @implementation
public func GetQDGlobalsWhite(_ white: UnsafeMutablePointer<CQuickDraw.Pattern>?) -> UnsafeMutablePointer<CQuickDraw.Pattern>? {
    give(white, \.white, .white)
}

@c @implementation
public func GetQDGlobalsThePort() -> CGrafPtr? {
    succeed()
    return CurrentPort.port.map { PortRef($0).color }
}

@c @implementation
public func SetQDError(_ err: Int16) { cquickdraw_set_error(err) }
