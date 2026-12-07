// QuickDraw's globals and its ports: black and white GrafPorts, over bitmaps.
// What a new port holds, and what each call changes, are what Mac OS 9.2.2
// gave (ReferenceTests/Retro68/GrafPort-macos-9.2.2-ppc.txt).

import CQuickDraw
import GraphiteCore
import Graphite2D

/// Fills in the globals, which lie below thePort: `gp` must be a QDGlobals'
/// thePort.
@c @implementation
public func InitGraf(_ gp: UnsafeMutablePointer<GrafPtr?>?) {
    guard let gp, let offset = MemoryLayout<CQuickDraw.QDGlobals>.offset(of: \.thePort) else { return fail() }
    let globals = (UnsafeMutableRawPointer(gp) - offset).assumingMemoryBound(to: CQuickDraw.QDGlobals.self)
    globals.pointee.randSeed = 1
    globals.pointee.screenBits = Screen.bitMap
    let arrow = Graphite2D.Cursor.arrow
    withUnsafeMutableBytes(of: &globals.pointee.arrow.data) { bytes in
        bytes.withMemoryRebound(to: UInt16.self) { _ = $0.initialize(from: arrow.data) }
    }
    withUnsafeMutableBytes(of: &globals.pointee.arrow.mask) { bytes in
        bytes.withMemoryRebound(to: UInt16.self) { _ = $0.initialize(from: arrow.mask) }
    }
    globals.pointee.arrow.hotSpot = arrow.hotSpot.c
    globals.pointee.dkGray = Graphite2D.Pattern.darkGray.c
    globals.pointee.ltGray = Graphite2D.Pattern.lightGray.c
    globals.pointee.gray = Graphite2D.Pattern.gray.c
    globals.pointee.black = Graphite2D.Pattern.black.c
    globals.pointee.white = Graphite2D.Pattern.white.c
    CurrentPort.global = gp
    gp.pointee = nil
    succeed()
}

/// Makes the port current and sets every field; the port's regions are made if
/// it has none.
@c @implementation
public func InitPort(_ p: GrafPtr?) {
    guard let p, !PortRef(p).isColor else { return fail() }
    CurrentPort.port = p
    let visible = p.pointee.visRgn ?? RegionStorage.make()
    let clip = p.pointee.clipRgn ?? RegionStorage.make()
    RegionStorage.store(Graphite2D.Region(rect: GraphiteCore.Rect(Screen.bounds)), in: visible)
    RegionStorage.store(Graphite2D.Region(rect: GraphiteCore.Rect(top: -32767, left: -32767, bottom: 32767, right: 32767)),
                        in: clip)
    var record = CGrafPortRecord()
    record.portBits = Screen.bitMap
    record.portRect = Screen.bounds
    record.visRgn = visible
    record.clipRgn = clip
    record.bkPat = Graphite2D.Pattern.white.c
    record.fillPat = Graphite2D.Pattern.black.c
    record.pnSize = CPoint(v: 1, h: 1)
    record.pnMode = TransferMode.patCopy.rawValue
    record.pnPat = Graphite2D.Pattern.black.c
    record.txMode = TransferMode.srcOr.rawValue
    record.fgColor = 33
    record.bkColor = 30
    Recordings.forget(p)
    p.pointee = record
    succeed()
}

/// InitPort on a record that holds nothing yet.
@c @implementation
public func OpenPort(_ p: GrafPtr?) {
    guard let p, Worlds.world(UnsafeMutableRawPointer(p)) == nil else { return fail() }
    // A color port that was never closed is a GrafPort from here on.
    ColorPorts.forget(UnsafeMutableRawPointer(p))
    p.pointee.visRgn = nil
    p.pointee.clipRgn = nil
    InitPort(p)
}

/// Frees the port's regions. A current port stays current, and draws nothing.
@c @implementation
public func ClosePort(_ p: GrafPtr?) {
    guard let p, !PortRef(p).isColor else { return fail() }
    Recordings.forget(p)
    p.pointee.rgnSave = nil
    p.pointee.polySave = nil
    if let visible = p.pointee.visRgn { RegionStorage.dispose(visible) }
    if let clip = p.pointee.clipRgn { RegionStorage.dispose(clip) }
    p.pointee.visRgn = nil
    p.pointee.clipRgn = nil
    succeed()
}

/// SetPort(NULL) leaves the current port.
@c @implementation
public func SetPort(_ p: GrafPtr?) {
    if let p { CurrentPort.port = p }
    succeed()
}

@c @implementation
public func GetPort(_ pp: UnsafeMutablePointer<GrafPtr?>?) {
    guard let pp else { return fail() }
    pp.pointee = CurrentPort.port
    succeed()
}

@c @implementation
public func SetPortBits(_ bm: UnsafeMutablePointer<CQuickDraw.BitMap>?) {
    // A color port's pixels are a pixel map's, which SetPortPix would change.
    guard let bm, let port = currentPort(), !port.isColor else { return fail() }
    port.pointer.pointee.portBits = bm.pointee
}

@c @implementation
public func PortSize(_ w: Int16, _ h: Int16) {
    changingGeometry { $0.resize(width: w, height: h) }
}

@c @implementation
public func MovePortTo(_ lg: Int16, _ tg: Int16) {
    changingGeometry { $0.move(toGlobalLeft: lg, top: tg) }
}

@c @implementation
public func SetOrigin(_ h: Int16, _ v: Int16) {
    changingGeometry { $0.setOrigin(h: h, v: v) }
}

@c @implementation
public func SetClip(_ r: RgnHandle?) {
    guard let port = currentPort() else { return }
    CopyRgn(r, port.clipRgn)
}

@c @implementation
public func GetClip(_ r: RgnHandle?) {
    guard let port = currentPort() else { return }
    CopyRgn(port.clipRgn, r)
}

@c @implementation
public func ClipRect(_ r: UnsafeMutablePointer<CQuickDraw.Rect>?) {
    guard let port = currentPort() else { return }
    RectRgn(port.clipRgn, r)
}

@c @implementation
public func LocalToGlobal(_ pt: UnsafeMutablePointer<CQuickDraw.Point>?) {
    guard let pt, let port = currentPort() else { return fail() }
    pt.pointee = (GraphiteCore.Point(pt.pointee) - GraphiteCore.Rect(port.bounds).topLeft).c
}

@c @implementation
public func GlobalToLocal(_ pt: UnsafeMutablePointer<CQuickDraw.Point>?) {
    guard let pt, let port = currentPort() else { return fail() }
    pt.pointee = (GraphiteCore.Point(pt.pointee) + GraphiteCore.Rect(port.bounds).topLeft).c
}

/// Whether the pixel right of and below a point, in local coordinates, is
/// black.
@c @implementation
public func GetPixel(_ h: Int16, _ v: Int16) -> QDBoolean {
    guard let port = currentPort() else { return boolean(false) }
    guard let pixels = enginePort(port).pixels, let value = pixels.value(at: GraphiteCore.Point(v: v, h: h)) else {
        return boolean(false)
    }
    // Indexed pixels but 0 count, and direct ones that are black.
    return boolean(pixels.format.isIndexed ? value != 0 : value & 0x00FF_FFFF == 0)
}
