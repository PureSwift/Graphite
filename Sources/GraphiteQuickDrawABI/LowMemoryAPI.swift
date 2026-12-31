// QuickDraw's and the Font Manager's low-memory globals, which Carbon gives
// through functions. Those that something here goes by read and change that
// thing; the rest are kept for the program that sets them.

import CQuickDraw
import GraphiteCore
import Graphite2D

enum LowMemory {

    /// HiliteMode, whose high bit a program clears before a drawing call that
    /// is to highlight instead of inverting.
    nonisolated(unsafe) static var hiliteMode: UInt8 = 0xFF
    static let highlightBit: UInt8 = 0x80

    static var isHighlighting: Bool { hiliteMode & highlightBit == 0 }

    /// Color QuickDraw sets the bit again after each drawing operation.
    static func endHighlighting() { hiliteMode |= highlightBit }

    /// HiliteRGB, the highlight color of a new color port.
    nonisolated(unsafe) static var hiliteColor = Graphite2D.RGBColor(red: 0xCCCC, green: 0xCCCC, blue: 0xFFFF).c

    /// The screen's dots an inch, as its pixel map says.
    nonisolated(unsafe) static var verticalResolution: Int16 = 72
    nonisolated(unsafe) static var horizontalResolution: Int16 = 72

    /// Set by a program; nil for the screen's.
    nonisolated(unsafe) static var mainDevice: GDHandle?
    nonisolated(unsafe) static var deviceList: GDHandle?

    nonisolated(unsafe) static var colors: CHandle?
    nonisolated(unsafe) static var widthList: CHandle?
    nonisolated(unsafe) static var widthPointer: UnsafeMutablePointer<CChar>?
    nonisolated(unsafe) static var lastSpaceExtra: Int32 = -1
    nonisolated(unsafe) static var lastFamily: CHandle?
    nonisolated(unsafe) static var hasNewCursor = boolean(false)
}

// MARK: Highlighting

@c @implementation
public func LMGetHiliteMode() -> UInt8 { LowMemory.hiliteMode }

@c @implementation
public func LMSetHiliteMode(_ value: UInt8) { LowMemory.hiliteMode = value }

@c @implementation
public func LMGetHiliteRGB(_ hiliteRGBValue: UnsafeMutablePointer<CQuickDraw.RGBColor>?) {
    hiliteRGBValue?.pointee = LowMemory.hiliteColor
}

@c @implementation
public func LMSetHiliteRGB(_ hiliteRGBValue: UnsafePointer<CQuickDraw.RGBColor>?) {
    if let color = hiliteRGBValue?.pointee { LowMemory.hiliteColor = color }
}

// MARK: Devices

@c @implementation
public func LMGetScrVRes() -> Int16 { LowMemory.verticalResolution }

@c @implementation
public func LMSetScrVRes(_ value: Int16) { LowMemory.verticalResolution = value }

@c @implementation
public func LMGetScrHRes() -> Int16 { LowMemory.horizontalResolution }

@c @implementation
public func LMSetScrHRes(_ value: Int16) { LowMemory.horizontalResolution = value }

/// The screen stays the main device whatever is set here.
@c @implementation
public func LMGetMainDevice() -> GDHandle? { LowMemory.mainDevice ?? Devices.main }

@c @implementation
public func LMSetMainDevice(_ value: GDHandle?) { LowMemory.mainDevice = value }

@c @implementation
public func LMGetDeviceList() -> GDHandle? { LowMemory.deviceList ?? Devices.main }

@c @implementation
public func LMSetDeviceList(_ value: GDHandle?) { LowMemory.deviceList = value }

/// The current device, which SetGDevice sets too.
@c @implementation
public func LMGetTheGDevice() -> GDHandle? { Devices.current }

@c @implementation
public func LMSetTheGDevice(_ value: GDHandle?) { Devices.current = value ?? Devices.main }

/// The colors ForeColor's constants stand for are built in, so there is no
/// table until a program sets one.
@c @implementation
public func LMGetQDColors() -> UnsafeMutablePointer<UnsafeMutablePointer<CChar>?>? { LowMemory.colors }

@c @implementation
public func LMSetQDColors(_ value: UnsafeMutablePointer<UnsafeMutablePointer<CChar>?>?) { LowMemory.colors = value }

@c @implementation
public func LMGetCursorNew() -> QDBoolean { LowMemory.hasNewCursor }

@c @implementation
public func LMSetCursorNew(_ value: QDBoolean) { LowMemory.hasNewCursor = value }

// MARK: Fonts

/// The width table FontMetrics last gave.
@c @implementation
public func LMGetWidthTabHandle() -> UnsafeMutablePointer<UnsafeMutablePointer<CChar>?>? { FontCalls.widths }

@c @implementation
public func LMSetWidthTabHandle(_ value: UnsafeMutablePointer<UnsafeMutablePointer<CChar>?>?) { FontCalls.widths = value }

/// Where that table is, unless a program set another place.
@c @implementation
public func LMGetWidthPtr() -> UnsafeMutablePointer<CChar>? { LowMemory.widthPointer ?? FontCalls.widths?.pointee }

@c @implementation
public func LMSetWidthPtr(_ value: UnsafeMutablePointer<CChar>?) { LowMemory.widthPointer = value }

@c @implementation
public func LMGetWidthListHand() -> UnsafeMutablePointer<UnsafeMutablePointer<CChar>?>? { LowMemory.widthList }

@c @implementation
public func LMSetWidthListHand(_ value: UnsafeMutablePointer<UnsafeMutablePointer<CChar>?>?) { LowMemory.widthList = value }

@c @implementation
public func LMGetLastSPExtra() -> Int32 { LowMemory.lastSpaceExtra }

@c @implementation
public func LMSetLastSPExtra(_ value: Int32) { LowMemory.lastSpaceExtra = value }

@c @implementation
public func LMGetLastFOND() -> UnsafeMutablePointer<UnsafeMutablePointer<CChar>?>? { LowMemory.lastFamily }

@c @implementation
public func LMSetLastFOND(_ value: UnsafeMutablePointer<UnsafeMutablePointer<CChar>?>?) { LowMemory.lastFamily = value }

/// SetFractEnable's setting.
@c @implementation
public func LMGetFractEnable() -> UInt8 { FontCalls.manager.fractionalWidths ? 1 : 0 }

@c @implementation
public func LMSetFractEnable(_ value: UInt8) { FontCalls.manager.fractionalWidths = value != 0 }
