// What crosses between QuickDraw's C structures and Graphite's types. Both
// have a Point, a Rect and a Region, so the C ones are named for what they are.

#if canImport(Darwin)
import Darwin
#endif
import CQuickDraw
import GraphiteCore
import Graphite2D

typealias CPoint = CQuickDraw.Point
typealias CRect = CQuickDraw.Rect
typealias CRegion = CQuickDraw.Region

/// QuickDraw's errors that these calls report through QDError.
enum QuickDrawError {
    static let none: Int16 = 0
    static let parameter: Int16 = -50
    static let resourceNotFound: Int16 = -192
    static let unimplemented: Int16 = -4
    /// kDMNotFoundErr and kDMMainDisplayCannotMoveErr.
    static let displayNotFound: Int16 = -6229
    static let mainDisplayCannotMove: Int16 = -6231
    /// kQDCursorAlreadyRegistered and kQDCursorNotRegistered.
    static let cursorAlreadyRegistered: Int16 = -3952
    static let cursorNotRegistered: Int16 = -3953
}

func succeed() { cquickdraw_set_error(QuickDrawError.none) }

func fail(_ code: Int16 = QuickDrawError.parameter) { cquickdraw_set_error(code) }

/// A Boolean as Swift imports the header's: Bool where it is Apple's MacTypes'.
#if canImport(Darwin)
public typealias QDBoolean = Bool
func boolean(_ value: Bool) -> QDBoolean { value }
/// The same in memory and in what a program's routine returns.
public typealias QDStoredBoolean = DarwinBoolean
func boolean(_ value: DarwinBoolean) -> QDBoolean { value.boolValue }
#else
public typealias QDBoolean = UInt8
func boolean(_ value: Bool) -> QDBoolean { value ? 1 : 0 }
public typealias QDStoredBoolean = UInt8
extension UInt8 { init(_ value: Bool) { self = value ? 1 : 0 } }
func boolean(_ value: UInt8) -> QDBoolean { value }
#endif

extension GraphiteCore.Point {
    init(_ point: CPoint) { self.init(v: point.v, h: point.h) }
    var c: CPoint { CPoint(v: v, h: h) }
}

extension GraphiteCore.Rect {
    init(_ rect: CRect) { self.init(top: rect.top, left: rect.left, bottom: rect.bottom, right: rect.right) }
    var c: CRect { CRect(top: top, left: left, bottom: bottom, right: right) }
}
