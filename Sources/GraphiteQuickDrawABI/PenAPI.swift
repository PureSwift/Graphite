// The pen, the port's colors and background pattern, and its text settings:
// fields of the current port. LineTo and Line draw, through the port's lineProc.

import CQuickDraw
import GraphiteCore
import Graphite2D

private func port(_ change: (PortRef) -> Void) {
    guard let record = currentPort() else { return }
    change(record)
}

@c @implementation
public func HidePen() { port { $0.pnVis &-= 1 } }

@c @implementation
public func ShowPen() { port { $0.pnVis &+= 1 } }

@c @implementation
public func GetPen(_ ptp: UnsafeMutablePointer<CQuickDraw.Point>?) {
    guard let ptp else { return fail() }
    port { ptp.pointee = $0.pnLoc }
}

@c @implementation
public func GetPenState(_ ps: UnsafeMutablePointer<CQuickDraw.PenState>?) {
    guard let ps else { return fail() }
    port { ps.pointee = CQuickDraw.PenState(pnLoc: $0.pnLoc, pnSize: $0.pnSize, pnMode: $0.pnMode, pnPat: $0.pnPat) }
}

@c @implementation
public func SetPenState(_ ps: UnsafeMutablePointer<CQuickDraw.PenState>?) {
    guard let ps else { return fail() }
    port {
        $0.pnLoc = ps.pointee.pnLoc
        $0.pnSize = ps.pointee.pnSize
        $0.pnMode = ps.pointee.pnMode
        $0.pnPat = ps.pointee.pnPat
    }
}

@c @implementation
public func PenSize(_ w: Int16, _ h: Int16) { port { $0.pnSize = CPoint(v: h, h: w) } }

@c @implementation
public func PenMode(_ m: Int16) { port { $0.pnMode = m } }

@c @implementation
public func PenPat(_ pp: UnsafePointer<CQuickDraw.Pattern>?) {
    guard let pp else { return fail() }
    port { $0.pnPat = pp.pointee }
}

@c @implementation
public func PenNormal() {
    port {
        $0.pnSize = CPoint(v: 1, h: 1)
        $0.pnMode = TransferMode.patCopy.rawValue
        $0.pnPat = Graphite2D.Pattern.black.c
    }
}

@c @implementation
public func MoveTo(_ h: Int16, _ v: Int16) {
    port {
        $0.pnLoc = CPoint(v: v, h: h)
        // The middle of the pixel, which a color port keeps too.
        if $0.isColor { $0.color.pointee.pnLocHFrac = Int16(bitPattern: 0x8000) }
    }
}

@c @implementation
public func Move(_ dh: Int16, _ dv: Int16) {
    port { $0.pnLoc = CPoint(v: $0.pnLoc.v &+ dv, h: $0.pnLoc.h &+ dh) }
}

@c @implementation
public func LineTo(_ h: Int16, _ v: Int16) {
    drawLine(to: CPoint(v: v, h: h))
}

@c @implementation
public func Line(_ dh: Int16, _ dv: Int16) {
    guard let record = currentPort() else { return }
    drawLine(to: CPoint(v: record.pnLoc.v &+ dv, h: record.pnLoc.h &+ dh))
}

@c @implementation
public func BackPat(_ pp: UnsafePointer<CQuickDraw.Pattern>?) {
    guard let pp else { return fail() }
    port { $0.bkPat = pp.pointee }
}

@c @implementation
public func TextFont(_ f: Int16) { port { $0.txFont = f } }

@c @implementation
public func TextFace(_ thef: Int16) { port { $0.txFace = UInt8(truncatingIfNeeded: thef) } }

@c @implementation
public func TextMode(_ m: Int16) { port { $0.txMode = m } }

@c @implementation
public func TextSize(_ s: Int16) { port { $0.txSize = s } }

@c @implementation
public func SpaceExtra(_ e: Int32) { port { $0.spExtra = e } }
