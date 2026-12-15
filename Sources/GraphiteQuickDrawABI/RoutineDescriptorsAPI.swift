// Routine descriptors: the New, Dispose and Invoke of each procedure a program
// gives QuickDraw. Here a UPP is the routine's own address, so making one gives
// back the routine and there is nothing to dispose of.

import CQuickDraw
import GraphiteCore

private func invoke<Routine, Result>(_ routine: Routine?, otherwise none: Result, _ body: (Routine) -> Result) -> Result {
    guard let routine else {
        fail()
        return none
    }
    return body(routine)
}

// MARK: QDText

@c @implementation
public func NewQDTextUPP(_ userRoutine: QDTextProcPtr?) -> QDTextUPP? { userRoutine.map { unsafeBitCast($0, to: QDTextUPP.self) } }

@c @implementation
public func DisposeQDTextUPP(_ userUPP: QDTextUPP?) {}

@c @implementation
public func InvokeQDTextUPP(_ byteCount: Int16, _ textBuf: UnsafeRawPointer?, _ numer: CQuickDraw.Point,
                            _ denom: CQuickDraw.Point, _ userUPP: QDTextUPP?) {
    invoke(userUPP, otherwise: ()) { unsafeBitCast($0, to: QDTextProcPtr.self)(byteCount, textBuf, numer, denom) }
}

// MARK: QDLine

@c @implementation
public func NewQDLineUPP(_ userRoutine: QDLineProcPtr?) -> QDLineUPP? { userRoutine }

@c @implementation
public func DisposeQDLineUPP(_ userUPP: QDLineUPP?) {}

@c @implementation
public func InvokeQDLineUPP(_ newPt: CQuickDraw.Point, _ userUPP: QDLineUPP?) {
    invoke(userUPP, otherwise: ()) { $0(newPt) }
}

// MARK: QDRect

@c @implementation
public func NewQDRectUPP(_ userRoutine: QDRectProcPtr?) -> QDRectUPP? { userRoutine }

@c @implementation
public func DisposeQDRectUPP(_ userUPP: QDRectUPP?) {}

@c @implementation
public func InvokeQDRectUPP(_ verb: Int8, _ r: UnsafePointer<CQuickDraw.Rect>?, _ userUPP: QDRectUPP?) {
    invoke(userUPP, otherwise: ()) { $0(verb, r) }
}

// MARK: QDRRect

@c @implementation
public func NewQDRRectUPP(_ userRoutine: QDRRectProcPtr?) -> QDRRectUPP? { userRoutine }

@c @implementation
public func DisposeQDRRectUPP(_ userUPP: QDRRectUPP?) {}

@c @implementation
public func InvokeQDRRectUPP(_ verb: Int8, _ r: UnsafePointer<CQuickDraw.Rect>?, _ ovalWidth: Int16, _ ovalHeight: Int16,
                             _ userUPP: QDRRectUPP?) {
    invoke(userUPP, otherwise: ()) { $0(verb, r, ovalWidth, ovalHeight) }
}

// MARK: QDOval

@c @implementation
public func NewQDOvalUPP(_ userRoutine: QDOvalProcPtr?) -> QDOvalUPP? { userRoutine }

@c @implementation
public func DisposeQDOvalUPP(_ userUPP: QDOvalUPP?) {}

@c @implementation
public func InvokeQDOvalUPP(_ verb: Int8, _ r: UnsafePointer<CQuickDraw.Rect>?, _ userUPP: QDOvalUPP?) {
    invoke(userUPP, otherwise: ()) { $0(verb, r) }
}

// MARK: QDArc

@c @implementation
public func NewQDArcUPP(_ userRoutine: QDArcProcPtr?) -> QDArcUPP? { userRoutine }

@c @implementation
public func DisposeQDArcUPP(_ userUPP: QDArcUPP?) {}

@c @implementation
public func InvokeQDArcUPP(_ verb: Int8, _ r: UnsafePointer<CQuickDraw.Rect>?, _ startAngle: Int16, _ arcAngle: Int16,
                           _ userUPP: QDArcUPP?) {
    invoke(userUPP, otherwise: ()) { $0(verb, r, startAngle, arcAngle) }
}

// MARK: QDPoly

@c @implementation
public func NewQDPolyUPP(_ userRoutine: QDPolyProcPtr?) -> QDPolyUPP? { userRoutine }

@c @implementation
public func DisposeQDPolyUPP(_ userUPP: QDPolyUPP?) {}

@c @implementation
public func InvokeQDPolyUPP(_ verb: Int8, _ poly: PolyHandle?, _ userUPP: QDPolyUPP?) {
    invoke(userUPP, otherwise: ()) { $0(verb, poly) }
}

// MARK: QDRgn

@c @implementation
public func NewQDRgnUPP(_ userRoutine: QDRgnProcPtr?) -> QDRgnUPP? { userRoutine }

@c @implementation
public func DisposeQDRgnUPP(_ userUPP: QDRgnUPP?) {}

@c @implementation
public func InvokeQDRgnUPP(_ verb: Int8, _ rgn: RgnHandle?, _ userUPP: QDRgnUPP?) {
    invoke(userUPP, otherwise: ()) { $0(verb, rgn) }
}

// MARK: QDBits

@c @implementation
public func NewQDBitsUPP(_ userRoutine: QDBitsProcPtr?) -> QDBitsUPP? { userRoutine }

@c @implementation
public func DisposeQDBitsUPP(_ userUPP: QDBitsUPP?) {}

@c @implementation
public func InvokeQDBitsUPP(_ srcBits: UnsafePointer<CQuickDraw.BitMap>?, _ srcRect: UnsafePointer<CQuickDraw.Rect>?,
                            _ dstRect: UnsafePointer<CQuickDraw.Rect>?, _ mode: Int16, _ maskRgn: RgnHandle?,
                            _ userUPP: QDBitsUPP?) {
    invoke(userUPP, otherwise: ()) { $0(srcBits, srcRect, dstRect, mode, maskRgn) }
}

// MARK: QDComment

@c @implementation
public func NewQDCommentUPP(_ userRoutine: QDCommentProcPtr?) -> QDCommentUPP? { userRoutine }

@c @implementation
public func DisposeQDCommentUPP(_ userUPP: QDCommentUPP?) {}

@c @implementation
public func InvokeQDCommentUPP(_ kind: Int16, _ dataSize: Int16, _ dataHandle: UnsafeMutablePointer<UnsafeMutablePointer<CChar>?>?,
                               _ userUPP: QDCommentUPP?) {
    invoke(userUPP, otherwise: ()) { $0(kind, dataSize, dataHandle) }
}

// MARK: QDTxMeas

@c @implementation
public func NewQDTxMeasUPP(_ userRoutine: QDTxMeasProcPtr?) -> QDTxMeasUPP? { userRoutine.map { unsafeBitCast($0, to: QDTxMeasUPP.self) } }

@c @implementation
public func DisposeQDTxMeasUPP(_ userUPP: QDTxMeasUPP?) {}

@c @implementation
public func InvokeQDTxMeasUPP(_ byteCount: Int16, _ textAddr: UnsafeRawPointer?, _ numer: UnsafeMutablePointer<CQuickDraw.Point>?,
                              _ denom: UnsafeMutablePointer<CQuickDraw.Point>?,
                              _ info: UnsafeMutablePointer<CQuickDraw.FontInfo>?, _ userUPP: QDTxMeasUPP?) -> Int16 {
    invoke(userUPP, otherwise: 0) { unsafeBitCast($0, to: QDTxMeasProcPtr.self)(byteCount, textAddr, numer, denom, info) }
}

// MARK: QDGetPic

@c @implementation
public func NewQDGetPicUPP(_ userRoutine: QDGetPicProcPtr?) -> QDGetPicUPP? { userRoutine }

@c @implementation
public func DisposeQDGetPicUPP(_ userUPP: QDGetPicUPP?) {}

@c @implementation
public func InvokeQDGetPicUPP(_ dataPtr: UnsafeMutableRawPointer?, _ byteCount: Int16, _ userUPP: QDGetPicUPP?) {
    invoke(userUPP, otherwise: ()) { $0(dataPtr, byteCount) }
}

// MARK: QDPutPic

@c @implementation
public func NewQDPutPicUPP(_ userRoutine: QDPutPicProcPtr?) -> QDPutPicUPP? { userRoutine }

@c @implementation
public func DisposeQDPutPicUPP(_ userUPP: QDPutPicUPP?) {}

@c @implementation
public func InvokeQDPutPicUPP(_ dataPtr: UnsafeRawPointer?, _ byteCount: Int16, _ userUPP: QDPutPicUPP?) {
    invoke(userUPP, otherwise: ()) { $0(dataPtr, byteCount) }
}

// MARK: QDOpcode

@c @implementation
public func NewQDOpcodeUPP(_ userRoutine: QDOpcodeProcPtr?) -> QDOpcodeUPP? { userRoutine }

@c @implementation
public func DisposeQDOpcodeUPP(_ userUPP: QDOpcodeUPP?) {}

@c @implementation
public func InvokeQDOpcodeUPP(_ fromRect: UnsafePointer<CQuickDraw.Rect>?, _ toRect: UnsafePointer<CQuickDraw.Rect>?,
                              _ opcode: UInt16, _ version: Int16, _ userUPP: QDOpcodeUPP?) {
    invoke(userUPP, otherwise: ()) { $0(fromRect, toRect, opcode, version) }
}

// MARK: ColorSearch

@c @implementation
public func NewColorSearchUPP(_ userRoutine: ColorSearchProcPtr?) -> ColorSearchUPP? { userRoutine.map { unsafeBitCast($0, to: ColorSearchUPP.self) } }

@c @implementation
public func DisposeColorSearchUPP(_ userUPP: ColorSearchUPP?) {}

@c @implementation
public func InvokeColorSearchUPP(_ rgb: UnsafeMutablePointer<CQuickDraw.RGBColor>?, _ position: UnsafeMutablePointer<Int32>?,
                                 _ userUPP: ColorSearchUPP?) -> QDBoolean {
    invoke(userUPP, otherwise: boolean(false)) { boolean(unsafeBitCast($0, to: ColorSearchProcPtr.self)(rgb, position)) }
}

// MARK: ColorComplement

@c @implementation
public func NewColorComplementUPP(_ userRoutine: ColorComplementProcPtr?) -> ColorComplementUPP? { userRoutine.map { unsafeBitCast($0, to: ColorComplementUPP.self) } }

@c @implementation
public func DisposeColorComplementUPP(_ userUPP: ColorComplementUPP?) {}

@c @implementation
public func InvokeColorComplementUPP(_ rgb: UnsafeMutablePointer<CQuickDraw.RGBColor>?, _ userUPP: ColorComplementUPP?) -> QDBoolean {
    invoke(userUPP, otherwise: boolean(false)) { boolean(unsafeBitCast($0, to: ColorComplementProcPtr.self)(rgb)) }
}

// MARK: DeviceLoopDrawing

@c @implementation
public func NewDeviceLoopDrawingUPP(_ userRoutine: DeviceLoopDrawingProcPtr?) -> DeviceLoopDrawingUPP? { userRoutine }

@c @implementation
public func DisposeDeviceLoopDrawingUPP(_ userUPP: DeviceLoopDrawingUPP?) {}

@c @implementation
public func InvokeDeviceLoopDrawingUPP(_ depth: Int16, _ deviceFlags: Int16, _ targetDevice: GDHandle?, _ userData: Int32,
                                       _ userUPP: DeviceLoopDrawingUPP?) {
    invoke(userUPP, otherwise: ()) { $0(depth, deviceFlags, targetDevice, userData) }
}

// MARK: RegionToRects

@c @implementation
public func NewRegionToRectsUPP(_ userRoutine: RegionToRectsProcPtr?) -> RegionToRectsUPP? { userRoutine }

@c @implementation
public func DisposeRegionToRectsUPP(_ userUPP: RegionToRectsUPP?) {}

@c @implementation
public func InvokeRegionToRectsUPP(_ message: UInt16, _ rgn: RgnHandle?, _ rect: UnsafePointer<CQuickDraw.Rect>?,
                                   _ refCon: UnsafeMutableRawPointer?, _ userUPP: RegionToRectsUPP?) -> OSStatus {
    invoke(userUPP, otherwise: 0) { $0(message, rgn, rect, refCon) }
}

// MARK: StyleRunDirection

@c @implementation
public func NewStyleRunDirectionUPP(_ userRoutine: StyleRunDirectionProcPtr?) -> StyleRunDirectionUPP? { userRoutine }

@c @implementation
public func DisposeStyleRunDirectionUPP(_ userUPP: StyleRunDirectionUPP?) {}

@c @implementation
public func InvokeStyleRunDirectionUPP(_ styleRunIndex: Int16, _ dirParam: UnsafeMutableRawPointer?, _ userUPP: StyleRunDirectionUPP?) ->
                                       QDBoolean {
    invoke(userUPP, otherwise: boolean(false)) { boolean($0(styleRunIndex, dirParam)) }
}

// MARK: InitPickMethod

@c @implementation
public func NewInitPickMethodUPP(_ userRoutine: InitPickMethodProcPtr?) -> InitPickMethodUPP? { userRoutine }

@c @implementation
public func DisposeInitPickMethodUPP(_ userUPP: InitPickMethodUPP?) {}

@c @implementation
public func InvokeInitPickMethodUPP(_ colorsRequested: Int16, _ dataRef: UnsafeMutablePointer<UInt32>?,
                                    _ colorBankType: UnsafeMutablePointer<Int16>?, _ userUPP: InitPickMethodUPP?) -> Int16 {
    invoke(userUPP, otherwise: 0) { $0(colorsRequested, dataRef, colorBankType) }
}

// MARK: RecordColors

@c @implementation
public func NewRecordColorsUPP(_ userRoutine: RecordColorsProcPtr?) -> RecordColorsUPP? { userRoutine }

@c @implementation
public func DisposeRecordColorsUPP(_ userUPP: RecordColorsUPP?) {}

@c @implementation
public func InvokeRecordColorsUPP(_ dataRef: UInt32, _ colorsArray: UnsafeMutablePointer<CQuickDraw.RGBColor>?, _ colorCount: Int32,
                                  _ uniqueColors: UnsafeMutablePointer<Int32>?, _ userUPP: RecordColorsUPP?) -> Int16 {
    invoke(userUPP, otherwise: 0) { $0(dataRef, colorsArray, colorCount, uniqueColors) }
}

// MARK: CalcColorTable

@c @implementation
public func NewCalcColorTableUPP(_ userRoutine: CalcColorTableProcPtr?) -> CalcColorTableUPP? { userRoutine }

@c @implementation
public func DisposeCalcColorTableUPP(_ userUPP: CalcColorTableUPP?) {}

@c @implementation
public func InvokeCalcColorTableUPP(_ dataRef: UInt32, _ colorsRequested: Int16, _ colorBankPtr: UnsafeMutableRawPointer?,
                                    _ resultPtr: UnsafeMutablePointer<CQuickDraw.ColorSpec>?, _ userUPP: CalcColorTableUPP?) -> Int16 {
    invoke(userUPP, otherwise: 0) { $0(dataRef, colorsRequested, colorBankPtr, resultPtr) }
}

// MARK: DisposeColorPickMethod

@c @implementation
public func NewDisposeColorPickMethodUPP(_ userRoutine: DisposeColorPickMethodProcPtr?) -> DisposeColorPickMethodUPP? { userRoutine }

@c @implementation
public func DisposeDisposeColorPickMethodUPP(_ userUPP: DisposeColorPickMethodUPP?) {}

@c @implementation
public func InvokeDisposeColorPickMethodUPP(_ dataRef: UInt32, _ userUPP: DisposeColorPickMethodUPP?) -> Int16 {
    invoke(userUPP, otherwise: 0) { $0(dataRef) }
}
