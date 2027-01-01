// Carbon's accessors of a port, whose record its programs couldn't see. Here
// they read and write the same record a program may, so they and the fields
// agree. They take GrafPorts too, cast to CGrafPtr. A NULL port sets paramErr.

import CQuickDraw
import GraphiteCore
import Graphite2D

// MARK: Making and choosing ports

/// The ports CreateNewPort made, which DisposePort frees.
private enum MadePorts {
    nonisolated(unsafe) static var all: Set<UnsafeMutableRawPointer> = []
}

/// A new color port over the screen, which is made current as OpenCPort's is.
@c @implementation
public func CreateNewPort() -> CGrafPtr? {
    let port = CGrafPtr.allocate(capacity: 1)
    port.initialize(to: CQuickDraw.CGrafPort())
    OpenCPort(port)
    MadePorts.all.insert(UnsafeMutableRawPointer(port))
    return port
}

/// The screen's number as a CGDirectDisplayID: it is the only display.
private let screenDisplay: UInt32 = 1

/// CreateNewPort over a display's device. There is one, which is also what an
/// unknown number gives.
@c @implementation
public func CreateNewPortForCGDisplayID(_ inCGDisplayID: UInt32) -> CGrafPtr? {
    let device = Devices.current
    Devices.current = Devices.main
    defer { Devices.current = device }
    return CreateNewPort()
}

/// 0 for a device that isn't a display.
@c @implementation
public func QDGetCGDirectDisplayID(_ inGDevice: GDHandle?) -> UInt32 { inGDevice == Devices.main ? screenDisplay : 0 }

/// The procedure is kept for the port and given back; drawing in the
/// customXFer mode doesn't call it.
@c @implementation
public func SetPortCustomXFerProc(_ port: CGrafPtr?, _ proc: CustomXFerProcPtr?, _ flags: UInt32, _ refCon: UInt32) -> Int16 {
    guard let port else { return QuickDrawError.parameter }
    PortExtras[GrafPtr(OpaquePointer(port))].transfer = (proc, flags, refCon)
    return QuickDrawError.none
}

@c @implementation
public func GetPortCustomXFerProc(_ port: CGrafPtr?, _ proc: UnsafeMutablePointer<CustomXFerProcPtr?>?,
                                  _ flags: UnsafeMutablePointer<UInt32>?, _ refCon: UnsafeMutablePointer<UInt32>?) -> Int16 {
    guard let port else { return QuickDrawError.parameter }
    let transfer = PortExtras[GrafPtr(OpaquePointer(port))].transfer
    proc?.pointee = transfer.proc
    flags?.pointee = transfer.flags
    refCon?.pointee = transfer.refCon
    return QuickDrawError.none
}

/// Only a port CreateNewPort made.
@c @implementation
public func DisposePort(_ port: CGrafPtr?) {
    guard let port, MadePorts.all.remove(UnsafeMutableRawPointer(port)) != nil else { return fail() }
    CloseCPort(port)
    port.deallocate()
    succeed()
}

/// Whether it is a color port of the library's making, or a GrafPort, which is
/// known by its regions.
@c @implementation
public func IsValidPort(_ port: CGrafPtr?) -> QDBoolean {
    guard let port else { return boolean(false) }
    let record = PortRef(GrafPtr(OpaquePointer(port)))
    return boolean(record.isColor || record.visRgn != nil && record.clipRgn != nil)
}

/// Makes a port current, and says whether another was.
@c @implementation
public func QDSwapPort(_ inNewPort: CGrafPtr?, _ outOldPort: UnsafeMutablePointer<CGrafPtr?>?) -> QDBoolean {
    let old = CurrentPort.port.map { PortRef($0).color }
    outOldPort?.pointee = old
    guard let inNewPort else {
        fail()
        return boolean(false)
    }
    CurrentPort.port = GrafPtr(OpaquePointer(inNewPort))
    succeed()
    return boolean(inNewPort != old)
}

// MARK: Reading

@c @implementation
public func GetPortPixMap(_ port: CGrafPtr?) -> PixMapHandle? {
    guard let record = read(port, { $0 }), record.isColor else {
        fail()
        return nil
    }
    return record.color.pointee.portPixMap
}

@c @implementation
public func GetPortClipRegion(_ port: CGrafPtr?, _ clipRgn: RgnHandle?) -> RgnHandle? { give(port, clipRgn) { $0.clipRgn } }

@c @implementation
public func GetPortForeColor(_ port: CGrafPtr?, _ foreColor: UnsafeMutablePointer<CQuickDraw.RGBColor>?)
    -> UnsafeMutablePointer<CQuickDraw.RGBColor>? {
    give(port, foreColor) { enginePort($0).foreColor.c }
}

@c @implementation
public func GetPortBackColor(_ port: CGrafPtr?, _ backColor: UnsafeMutablePointer<CQuickDraw.RGBColor>?)
    -> UnsafeMutablePointer<CQuickDraw.RGBColor>? {
    give(port, backColor) { enginePort($0).backColor.c }
}

/// A GrafPort has no such color: it is left as it was, with paramErr.
@c @implementation
public func GetPortOpColor(_ port: CGrafPtr?, _ opColor: UnsafeMutablePointer<CQuickDraw.RGBColor>?)
    -> UnsafeMutablePointer<CQuickDraw.RGBColor>? {
    give(port, opColor) { $0.variables?.pointee.opColor }
}

@c @implementation
public func GetPortHiliteColor(_ port: CGrafPtr?, _ hiliteColor: UnsafeMutablePointer<CQuickDraw.RGBColor>?)
    -> UnsafeMutablePointer<CQuickDraw.RGBColor>? {
    give(port, hiliteColor) { $0.variables?.pointee.hiliteColor }
}

@c @implementation
public func GetPortGrafProcs(_ port: CGrafPtr?) -> UnsafeMutablePointer<CQuickDraw.CQDProcs>? { read(port) { $0.grafProcs } ?? nil }

@c @implementation
public func GetPortTextMode(_ port: CGrafPtr?) -> Int16 { read(port) { $0.txMode } ?? 0 }

@c @implementation
public func GetPortChExtra(_ port: CGrafPtr?) -> Int16 { read(port) { $0.isColor ? $0.color.pointee.chExtra : 0 } ?? 0 }

@c @implementation
public func GetPortFracHPenLocation(_ port: CGrafPtr?) -> Int16 {
    read(port) { $0.isColor ? $0.color.pointee.pnLocHFrac : 0 } ?? 0
}

@c @implementation
public func GetPortSpExtra(_ port: CGrafPtr?) -> Int32 { read(port) { $0.spExtra } ?? 0 }

@c @implementation
public func GetPortPenVisibility(_ port: CGrafPtr?) -> Int16 { read(port) { $0.pnVis } ?? 0 }

@c @implementation
public func GetPortPenSize(_ port: CGrafPtr?, _ penSize: UnsafeMutablePointer<CQuickDraw.Point>?)
    -> UnsafeMutablePointer<CQuickDraw.Point>? {
    give(port, penSize) { $0.pnSize }
}

@c @implementation
public func GetPortPenMode(_ port: CGrafPtr?) -> Int32 { read(port) { Int32($0.pnMode) } ?? 0 }

@c @implementation
public func GetPortPenLocation(_ port: CGrafPtr?, _ penLocation: UnsafeMutablePointer<CQuickDraw.Point>?)
    -> UnsafeMutablePointer<CQuickDraw.Point>? {
    give(port, penLocation) { $0.pnLoc }
}

// MARK: Pixel patterns

/// Copies one of the port's patterns into the program's, as CopyPixPat does.
/// A GrafPort's is one of bits.
private func give(_ port: CGrafPtr?, _ result: PixPatHandle?, _ own: KeyPath<CQuickDraw.CGrafPort, PixPatHandle?>,
                  _ bits: (PortRef) -> CPattern) -> PixPatHandle? {
    guard let result, result.pointee != nil, let record = read(port, { $0 }) else {
        fail()
        return result
    }
    if record.isColor {
        CopyPixPat(record.color.pointee[keyPath: own], result)
    } else {
        let pattern = PixPats.bits(Graphite2D.Pattern(bits(record)))
        CopyPixPat(pattern, result)
        PixPats.dispose(pattern)
    }
    return result
}

@c @implementation
public func GetPortBackPixPat(_ port: CGrafPtr?, _ backPattern: PixPatHandle?) -> PixPatHandle? {
    give(port, backPattern, \.bkPixPat) { $0.bkPat }
}

@c @implementation
public func GetPortPenPixPat(_ port: CGrafPtr?, _ penPattern: PixPatHandle?) -> PixPatHandle? {
    give(port, penPattern, \.pnPixPat) { $0.pnPat }
}

@c @implementation
public func GetPortFillPixPat(_ port: CGrafPtr?, _ fillPattern: PixPatHandle?) -> PixPatHandle? {
    give(port, fillPattern, \.fillPixPat) { $0.fillPat }
}

@c @implementation
public func SetPortBackPixPat(_ port: CGrafPtr?, _ backPattern: PixPatHandle?) {
    change(port) { use(backPattern, in: $0, \.bkPixPat) { $0.bkPat = $1 } }
}

@c @implementation
public func SetPortPenPixPat(_ port: CGrafPtr?, _ penPattern: PixPatHandle?) {
    change(port) { use(penPattern, in: $0, \.pnPixPat) { $0.pnPat = $1 } }
}

@c @implementation
public func SetPortFillPixPat(_ port: CGrafPtr?, _ fillPattern: PixPatHandle?) {
    change(port) { use(fillPattern, in: $0, \.fillPixPat) { $0.fillPat = $1 } }
}

// MARK: Writing

private func change(_ port: CGrafPtr?, _ change: (PortRef) -> Void) {
    guard let port else { return fail() }
    succeed()
    change(PortRef(GrafPtr(OpaquePointer(port))))
}

/// The port's rectangle alone, not where its pixels are.
@c @implementation
public func SetPortBounds(_ port: CGrafPtr?, _ rect: UnsafePointer<CQuickDraw.Rect>?) {
    guard let rect else { return fail() }
    change(port) { $0.portRect = rect.pointee }
}

@c @implementation
public func SetPortVisibleRegion(_ port: CGrafPtr?, _ visRgn: RgnHandle?) {
    change(port) { CopyRgn(visRgn, $0.visRgn) }
}

@c @implementation
public func SetPortClipRegion(_ port: CGrafPtr?, _ clipRgn: RgnHandle?) {
    change(port) { CopyRgn(clipRgn, $0.clipRgn) }
}

@c @implementation
public func SetPortOpColor(_ port: CGrafPtr?, _ opColor: UnsafePointer<CQuickDraw.RGBColor>?) {
    guard let opColor else { return fail() }
    change(port) {
        guard let variables = $0.variables else { return fail() }
        variables.pointee.opColor = opColor.pointee
    }
}

@c @implementation
public func SetPortGrafProcs(_ port: CGrafPtr?, _ procs: UnsafeMutablePointer<CQuickDraw.CQDProcs>?) {
    change(port) { $0.grafProcs = procs }
}

@c @implementation
public func SetPortTextFont(_ port: CGrafPtr?, _ txFont: Int16) { change(port) { $0.txFont = txFont } }

@c @implementation
public func SetPortTextSize(_ port: CGrafPtr?, _ txSize: Int16) { change(port) { $0.txSize = txSize } }

@c @implementation
public func SetPortTextFace(_ port: CGrafPtr?, _ face: Int16) { change(port) { $0.txFace = UInt8(truncatingIfNeeded: face) } }

@c @implementation
public func SetPortTextMode(_ port: CGrafPtr?, _ mode: Int16) { change(port) { $0.txMode = mode } }

@c @implementation
public func SetPortPenSize(_ port: CGrafPtr?, _ penSize: CQuickDraw.Point) { change(port) { $0.pnSize = penSize } }

@c @implementation
public func SetPortPenMode(_ port: CGrafPtr?, _ penMode: Int32) { change(port) { $0.pnMode = Int16(truncatingIfNeeded: penMode) } }

@c @implementation
public func SetPortFracHPenLocation(_ port: CGrafPtr?, _ pnLocHFrac: Int16) {
    change(port) {
        guard $0.isColor else { return fail() }
        $0.color.pointee.pnLocHFrac = pnLocHFrac
    }
}

// MARK: Asking

private func ask(_ port: CGrafPtr?, _ question: (PortRef) -> Bool) -> QDBoolean { boolean(read(port, question) ?? false) }

private func isEmpty(_ handle: RgnHandle?) -> Bool { handle.flatMap(RegionStorage.load)?.isEmpty ?? true }

/// Mac OS X says so of no port too.
@c @implementation
public func IsPortColor(_ port: CGrafPtr?) -> QDBoolean { port == nil ? boolean(true) : ask(port) { $0.isColor } }

/// Whether it is a graphics world. Mac OS X says so of no port too.
@c @implementation
public func IsPortOffscreen(_ port: CGrafPtr?) -> QDBoolean {
    port == nil ? boolean(true) : ask(port) { Worlds.world(UnsafeMutableRawPointer($0.pointer)) != nil }
}

@c @implementation
public func IsPortRegionBeingDefined(_ port: CGrafPtr?) -> QDBoolean { ask(port) { Recordings[$0.pointer].region != nil } }

@c @implementation
public func IsPortPictureBeingDefined(_ port: CGrafPtr?) -> QDBoolean { ask(port) { Recordings[$0.pointer].picture != nil } }

@c @implementation
public func IsPortPolyBeingDefined(_ port: CGrafPtr?) -> QDBoolean { ask(port) { Recordings[$0.pointer].polygon != nil } }

@c @implementation
public func IsPortVisibleRegionEmpty(_ port: CGrafPtr?) -> QDBoolean { ask(port) { isEmpty($0.visRgn) } }

@c @implementation
public func IsPortClipRegionEmpty(_ port: CGrafPtr?) -> QDBoolean { ask(port) { isEmpty($0.clipRgn) } }

@c @implementation
public func SectRegionWithPortClipRegion(_ port: CGrafPtr?, _ ioRegion: RgnHandle?) {
    change(port) { SectRgn($0.clipRgn, ioRegion, ioRegion) }
}

@c @implementation
public func SectRegionWithPortVisibleRegion(_ port: CGrafPtr?, _ ioRegion: RgnHandle?) {
    change(port) { SectRgn($0.visRgn, ioRegion, ioRegion) }
}

// MARK: Recordings

@c @implementation
public func SwapPortPicSaveHandle(_ port: CGrafPtr?, _ inPicSaveHdl: UnsafeMutablePointer<UnsafeMutablePointer<CChar>?>?)
    -> UnsafeMutablePointer<UnsafeMutablePointer<CChar>?>? {
    read(port) { Recordings.swap(\.picture, of: $0.pointer, for: inPicSaveHdl) } ?? nil
}

@c @implementation
public func SwapPortPolySaveHandle(_ port: CGrafPtr?, _ inPolySaveHdl: UnsafeMutablePointer<UnsafeMutablePointer<CChar>?>?)
    -> UnsafeMutablePointer<UnsafeMutablePointer<CChar>?>? {
    read(port) { Recordings.swap(\.polygon, of: $0.pointer, for: inPolySaveHdl) } ?? nil
}

@c @implementation
public func SwapPortRegionSaveHandle(_ port: CGrafPtr?, _ inRegionSaveHdl: UnsafeMutablePointer<UnsafeMutablePointer<CChar>?>?)
    -> UnsafeMutablePointer<UnsafeMutablePointer<CChar>?>? {
    read(port) { Recordings.swap(\.region, of: $0.pointer, for: inRegionSaveHdl) } ?? nil
}
