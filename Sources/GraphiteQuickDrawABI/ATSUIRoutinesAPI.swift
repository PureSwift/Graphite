// The routine descriptors of ATSUI's procedures: a UPP is the routine's own
// address, as for QuickDraw's.

import CQuickDraw
import GraphiteCore

private func invoke<Routine>(_ routine: Routine?, _ body: (Routine) -> Int32) -> Int32 {
    guard let routine else {
        fail()
        return Int32(QuickDrawError.parameter)
    }
    return body(routine)
}

// MARK: RedrawBackground

@c @implementation
public func NewRedrawBackgroundUPP(_ userRoutine: RedrawBackgroundProcPtr?) -> RedrawBackgroundUPP? { userRoutine }

@c @implementation
public func DisposeRedrawBackgroundUPP(_ userUPP: RedrawBackgroundUPP?) {}

@c @implementation
public func InvokeRedrawBackgroundUPP(_ iLayout: OpaquePointer?, _ iTextOffset: UInt, _ iTextLength: UInt,
                                      _ iUnhighlightArea: UnsafeMutablePointer<ATSTrapezoid>?, _ iTrapezoidCount: UInt,
                                      _ userUPP: RedrawBackgroundUPP?) -> QDBoolean {
    guard let userUPP else {
        fail()
        return boolean(false)
    }
    return boolean(userUPP(iLayout, iTextOffset, iTextLength, iUnhighlightArea, iTrapezoidCount))
}

// MARK: ATSQuadraticNewPath

@c @implementation
public func NewATSQuadraticNewPathUPP(_ userRoutine: ATSQuadraticNewPathProcPtr?) -> ATSQuadraticNewPathUPP? { userRoutine }

@c @implementation
public func DisposeATSQuadraticNewPathUPP(_ userUPP: ATSQuadraticNewPathUPP?) {}

@c @implementation
public func InvokeATSQuadraticNewPathUPP(_ callBackDataPtr: UnsafeMutableRawPointer?,
    _ userUPP: ATSQuadraticNewPathUPP?) -> Int32 {
    invoke(userUPP) { $0(callBackDataPtr) }
}

// MARK: ATSQuadraticLine

@c @implementation
public func NewATSQuadraticLineUPP(_ userRoutine: ATSQuadraticLineProcPtr?) -> ATSQuadraticLineUPP? { userRoutine }

@c @implementation
public func DisposeATSQuadraticLineUPP(_ userUPP: ATSQuadraticLineUPP?) {}

@c @implementation
public func InvokeATSQuadraticLineUPP(_ pt1: UnsafePointer<QDFloatPoint>?, _ pt2: UnsafePointer<QDFloatPoint>?, _ callBackDataPtr: UnsafeMutableRawPointer?,
    _ userUPP: ATSQuadraticLineUPP?) -> Int32 {
    invoke(userUPP) { $0(pt1, pt2, callBackDataPtr) }
}

// MARK: ATSQuadraticCurve

@c @implementation
public func NewATSQuadraticCurveUPP(_ userRoutine: ATSQuadraticCurveProcPtr?) -> ATSQuadraticCurveUPP? { userRoutine }

@c @implementation
public func DisposeATSQuadraticCurveUPP(_ userUPP: ATSQuadraticCurveUPP?) {}

@c @implementation
public func InvokeATSQuadraticCurveUPP(_ pt1: UnsafePointer<QDFloatPoint>?, _ controlPt: UnsafePointer<QDFloatPoint>?, _ pt2: UnsafePointer<QDFloatPoint>?, _ callBackDataPtr: UnsafeMutableRawPointer?,
    _ userUPP: ATSQuadraticCurveUPP?) -> Int32 {
    invoke(userUPP) { $0(pt1, controlPt, pt2, callBackDataPtr) }
}

// MARK: ATSQuadraticClosePath

@c @implementation
public func NewATSQuadraticClosePathUPP(_ userRoutine: ATSQuadraticClosePathProcPtr?) -> ATSQuadraticClosePathUPP? { userRoutine }

@c @implementation
public func DisposeATSQuadraticClosePathUPP(_ userUPP: ATSQuadraticClosePathUPP?) {}

@c @implementation
public func InvokeATSQuadraticClosePathUPP(_ callBackDataPtr: UnsafeMutableRawPointer?,
    _ userUPP: ATSQuadraticClosePathUPP?) -> Int32 {
    invoke(userUPP) { $0(callBackDataPtr) }
}

// MARK: ATSCubicMoveTo

@c @implementation
public func NewATSCubicMoveToUPP(_ userRoutine: ATSCubicMoveToProcPtr?) -> ATSCubicMoveToUPP? { userRoutine }

@c @implementation
public func DisposeATSCubicMoveToUPP(_ userUPP: ATSCubicMoveToUPP?) {}

@c @implementation
public func InvokeATSCubicMoveToUPP(_ pt: UnsafePointer<QDFloatPoint>?, _ callBackDataPtr: UnsafeMutableRawPointer?,
    _ userUPP: ATSCubicMoveToUPP?) -> Int32 {
    invoke(userUPP) { $0(pt, callBackDataPtr) }
}

// MARK: ATSCubicLineTo

@c @implementation
public func NewATSCubicLineToUPP(_ userRoutine: ATSCubicLineToProcPtr?) -> ATSCubicLineToUPP? { userRoutine }

@c @implementation
public func DisposeATSCubicLineToUPP(_ userUPP: ATSCubicLineToUPP?) {}

@c @implementation
public func InvokeATSCubicLineToUPP(_ pt: UnsafePointer<QDFloatPoint>?, _ callBackDataPtr: UnsafeMutableRawPointer?,
    _ userUPP: ATSCubicLineToUPP?) -> Int32 {
    invoke(userUPP) { $0(pt, callBackDataPtr) }
}

// MARK: ATSCubicCurveTo

@c @implementation
public func NewATSCubicCurveToUPP(_ userRoutine: ATSCubicCurveToProcPtr?) -> ATSCubicCurveToUPP? { userRoutine }

@c @implementation
public func DisposeATSCubicCurveToUPP(_ userUPP: ATSCubicCurveToUPP?) {}

@c @implementation
public func InvokeATSCubicCurveToUPP(_ pt1: UnsafePointer<QDFloatPoint>?, _ pt2: UnsafePointer<QDFloatPoint>?, _ pt3: UnsafePointer<QDFloatPoint>?, _ callBackDataPtr: UnsafeMutableRawPointer?,
    _ userUPP: ATSCubicCurveToUPP?) -> Int32 {
    invoke(userUPP) { $0(pt1, pt2, pt3, callBackDataPtr) }
}

// MARK: ATSCubicClosePath

@c @implementation
public func NewATSCubicClosePathUPP(_ userRoutine: ATSCubicClosePathProcPtr?) -> ATSCubicClosePathUPP? { userRoutine }

@c @implementation
public func DisposeATSCubicClosePathUPP(_ userUPP: ATSCubicClosePathUPP?) {}

@c @implementation
public func InvokeATSCubicClosePathUPP(_ callBackDataPtr: UnsafeMutableRawPointer?,
    _ userUPP: ATSCubicClosePathUPP?) -> Int32 {
    invoke(userUPP) { $0(callBackDataPtr) }
}
