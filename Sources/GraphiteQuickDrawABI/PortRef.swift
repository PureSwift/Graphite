// A port a program names by a GrafPtr: a GrafPort of its own, or the color
// port of a graphics world. Their records differ, so what a call reads or
// writes of a port goes through here.

import CQuickDraw
import Graphite2D

typealias CHandle = UnsafeMutablePointer<UnsafeMutablePointer<CChar>?>

struct PortRef {

    let pointer: GrafPtr

    init(_ pointer: GrafPtr) { self.pointer = pointer }

    /// What the library gave the port, if it is a color port: one OpenCPort
    /// or NewGWorld made.
    var owned: ColorPorts.Owned? { ColorPorts.owned(UnsafeMutableRawPointer(pointer)) }

    var isColor: Bool { owned != nil }

    /// The variables of a color port.
    var variables: UnsafeMutablePointer<CGrafVariables>? {
        guard isColor, let block = color.pointee.grafVars?.pointee else { return nil }
        return UnsafeMutableRawPointer(block).assumingMemoryBound(to: CGrafVariables.self)
    }

    /// A color port's fgColor and bkColor are the pixel values of its colors.
    func colorsChanged() {
        guard isColor, let map = color.pointee.portPixMap?.pointee, let buffer = pixels(ofMap: map) else { return }
        color.pointee.fgColor = .init(truncatingIfNeeded: buffer.value(for: Graphite2D.RGBColor(color.pointee.rgbFgColor)))
        color.pointee.bkColor = .init(truncatingIfNeeded: buffer.value(for: Graphite2D.RGBColor(color.pointee.rgbBkColor)))
    }

    var color: CGrafPtr { UnsafeMutableRawPointer(pointer).assumingMemoryBound(to: CQuickDraw.CGrafPort.self) }

    private func field<T>(_ mono: WritableKeyPath<CGrafPortRecord, T>, _ colored: WritableKeyPath<CQuickDraw.CGrafPort, T>) -> T {
        isColor ? color.pointee[keyPath: colored] : pointer.pointee[keyPath: mono]
    }

    private func set<T>(_ mono: WritableKeyPath<CGrafPortRecord, T>, _ colored: WritableKeyPath<CQuickDraw.CGrafPort, T>, _ value: T) {
        if isColor { color.pointee[keyPath: colored] = value } else { pointer.pointee[keyPath: mono] = value }
    }

    /// The bounds of the port's pixels: its bitmap's or its pixel map's.
    var bounds: CRect {
        get { isColor ? color.pointee.portPixMap.pointee!.pointee.bounds : pointer.pointee.portBits.bounds }
        nonmutating set {
            if isColor { color.pointee.portPixMap.pointee!.pointee.bounds = newValue } else { pointer.pointee.portBits.bounds = newValue }
        }
    }

    var portRect: CRect {
        get { field(\.portRect, \.portRect) }
        nonmutating set { set(\.portRect, \.portRect, newValue) }
    }

    var visRgn: RgnHandle? {
        get { field(\.visRgn, \.visRgn) }
        nonmutating set { set(\.visRgn, \.visRgn, newValue) }
    }

    var clipRgn: RgnHandle? {
        get { field(\.clipRgn, \.clipRgn) }
        nonmutating set { set(\.clipRgn, \.clipRgn, newValue) }
    }

    // A color port keeps each of its patterns in a PixPat. Setting one of
    // bits puts the port's own back.

    var bkPat: CPattern {
        get { isColor ? color.pointee.bkPixPat.pointee!.pointee.pat1Data : pointer.pointee.bkPat }
        nonmutating set {
            if let own = owned?.background {
                PixPats.set(own, newValue)
                color.pointee.bkPixPat = own
            } else {
                pointer.pointee.bkPat = newValue
            }
        }
    }

    /// The background pattern as the engine draws it.
    var backgroundPattern: Graphite2D.Pattern {
        isColor ? PixPats.pattern(color.pointee.bkPixPat) : Graphite2D.Pattern(pointer.pointee.bkPat)
    }

    var pnPat: CPattern {
        get { isColor ? color.pointee.pnPixPat.pointee!.pointee.pat1Data : pointer.pointee.pnPat }
        nonmutating set {
            if let own = owned?.pen {
                PixPats.set(own, newValue)
                color.pointee.pnPixPat = own
            } else {
                pointer.pointee.pnPat = newValue
            }
        }
    }

    /// The pen pattern as the engine draws it.
    var penPattern: Graphite2D.Pattern {
        isColor ? PixPats.pattern(color.pointee.pnPixPat) : Graphite2D.Pattern(pointer.pointee.pnPat)
    }

    var fillPat: CPattern {
        get { isColor ? color.pointee.fillPixPat.pointee!.pointee.pat1Data : pointer.pointee.fillPat }
        nonmutating set {
            if let own = owned?.fill {
                PixPats.set(own, newValue)
                color.pointee.fillPixPat = own
            } else {
                pointer.pointee.fillPat = newValue
            }
        }
    }

    /// The fill pattern as the engine draws it.
    var fillPattern: Graphite2D.Pattern {
        isColor ? PixPats.pattern(color.pointee.fillPixPat) : Graphite2D.Pattern(pointer.pointee.fillPat)
    }

    var pnLoc: CPoint {
        get { field(\.pnLoc, \.pnLoc) }
        nonmutating set { set(\.pnLoc, \.pnLoc, newValue) }
    }

    var pnSize: CPoint {
        get { field(\.pnSize, \.pnSize) }
        nonmutating set { set(\.pnSize, \.pnSize, newValue) }
    }

    var pnMode: Int16 {
        get { field(\.pnMode, \.pnMode) }
        nonmutating set { set(\.pnMode, \.pnMode, newValue) }
    }

    var pnVis: Int16 {
        get { field(\.pnVis, \.pnVis) }
        nonmutating set { set(\.pnVis, \.pnVis, newValue) }
    }

    var txFont: Int16 {
        get { field(\.txFont, \.txFont) }
        nonmutating set { set(\.txFont, \.txFont, newValue) }
    }

    var txFace: UInt8 {
        get { field(\.txFace, \.txFace) }
        nonmutating set { set(\.txFace, \.txFace, newValue) }
    }

    var txMode: Int16 {
        get { field(\.txMode, \.txMode) }
        nonmutating set { set(\.txMode, \.txMode, newValue) }
    }

    var txSize: Int16 {
        get { field(\.txSize, \.txSize) }
        nonmutating set { set(\.txSize, \.txSize, newValue) }
    }

    var spExtra: Int32 {
        get { field(\.spExtra, \.spExtra) }
        nonmutating set { set(\.spExtra, \.spExtra, newValue) }
    }

    /// In a GrafPort, one of the old color constants; in a color port, the
    /// pixel value of its color.
    var fgColor: Int32 {
        get { Int32(truncatingIfNeeded: field(\.fgColor, \.fgColor)) }
        nonmutating set { set(\.fgColor, \.fgColor, .init(truncatingIfNeeded: newValue)) }
    }

    var bkColor: Int32 {
        get { Int32(truncatingIfNeeded: field(\.bkColor, \.bkColor)) }
        nonmutating set { set(\.bkColor, \.bkColor, .init(truncatingIfNeeded: newValue)) }
    }

    var rgnSave: CHandle? {
        get { field(\.rgnSave, \.rgnSave) }
        nonmutating set { set(\.rgnSave, \.rgnSave, newValue) }
    }

    var picSave: CHandle? {
        get { field(\.picSave, \.picSave) }
        nonmutating set { set(\.picSave, \.picSave, newValue) }
    }

    /// The procedures a program installed; a CQDProcs starts as a QDProcs
    /// does.
    var procs: CQuickDraw.QDProcs? {
        grafProcs.map { UnsafeMutableRawPointer($0).load(as: CQuickDraw.QDProcs.self) }
    }

    /// Where they are. A GrafPort's are only a QDProcs.
    var grafProcs: UnsafeMutablePointer<CQuickDraw.CQDProcs>? {
        get {
            isColor ? color.pointee.grafProcs
                : pointer.pointee.grafProcs.map { UnsafeMutableRawPointer($0).assumingMemoryBound(to: CQuickDraw.CQDProcs.self) }
        }
        nonmutating set {
            if isColor {
                color.pointee.grafProcs = newValue
            } else {
                pointer.pointee.grafProcs = newValue.map {
                    UnsafeMutableRawPointer($0).assumingMemoryBound(to: CQuickDraw.QDProcs.self)
                }
            }
        }
    }

    var polySave: CHandle? {
        get { field(\.polySave, \.polySave) }
        nonmutating set { set(\.polySave, \.polySave, newValue) }
    }
}
