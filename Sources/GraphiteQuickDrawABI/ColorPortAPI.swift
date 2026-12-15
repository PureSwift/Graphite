// OpenCPort and the calls on color ports, pixel maps and pixel patterns.

import CQuickDraw
import GraphiteCore
import Graphite2D

/// The screen's pixel map as a port's own: the same pixels and color table.
private func screenMap() -> PixMapHandle {
    let map = PixMaps.make()
    var record = Devices.main.pointee!.pointee.gdPMap.pointee!.pointee
    record.pmVersion = 0
    map.pointee!.pointee = record
    return map
}

/// Makes a record that holds nothing a color port over the screen, and
/// current.
@c @implementation
public func OpenCPort(_ p0: CGrafPtr?) {
    guard let p0, Worlds.world(UnsafeMutableRawPointer(p0)) == nil else { return fail() }
    ColorPorts.forget(UnsafeMutableRawPointer(p0))
    let port = GrafPtr(OpaquePointer(p0))
    Recordings.forget(port)
    ColorPorts.initialize(p0, map: screenMap(), version: 0xC000, ownsMap: true)
    CurrentPort.port = port
    succeed()
}

/// Sets an open color port's fields again.
@c @implementation
public func InitCPort(_ p0: CGrafPtr?) {
    guard let p0, Worlds.world(UnsafeMutableRawPointer(p0)) == nil,
          ColorPorts.owned(UnsafeMutableRawPointer(p0)) != nil else { return fail() }
    ColorPorts.close(p0)
    OpenCPort(p0)
}

/// Frees what OpenCPort made. There is no current port afterwards if it was
/// this one.
@c @implementation
public func CloseCPort(_ p0: CGrafPtr?) {
    guard let p0, Worlds.world(UnsafeMutableRawPointer(p0)) == nil,
          ColorPorts.owned(UnsafeMutableRawPointer(p0)) != nil else { return fail() }
    let port = GrafPtr(OpaquePointer(p0))
    if CurrentPort.port == port { CurrentPort.port = nil }
    Recordings.forget(port)
    ColorPorts.close(p0)
    succeed()
}

@c @implementation
public func SetPortPix(_ p0: PixMapHandle?) {
    guard let p0, let port = currentPort(), port.isColor else { return fail() }
    port.color.pointee.portPixMap = p0
    port.colorsChanged()
}

/// A GrafPort takes the pattern's bits.
private func use(_ pattern: PixPatHandle?, _ own: WritableKeyPath<CQuickDraw.CGrafPort, PixPatHandle?>,
                 _ bits: (PortRef, CPattern) -> Void) {
    guard let port = currentPort() else { return }
    use(pattern, in: port, own, bits)
}

func use(_ pattern: PixPatHandle?, in port: PortRef, _ own: WritableKeyPath<CQuickDraw.CGrafPort, PixPatHandle?>,
         _ bits: (PortRef, CPattern) -> Void) {
    guard let pattern, pattern.pointee != nil else { return fail() }
    if port.isColor {
        port.color.pointee[keyPath: own] = pattern
    } else {
        bits(port, pattern.pointee!.pointee.pat1Data)
    }
}

@c @implementation
public func PenPixPat(_ p0: PixPatHandle?) {
    use(p0, \.pnPixPat) { $0.pnPat = $1 }
}

@c @implementation
public func BackPixPat(_ p0: PixPatHandle?) {
    use(p0, \.bkPixPat) { $0.bkPat = $1 }
}

/// Puts a pixel pattern in the port to fill with; false without one or a port.
private func filling(_ pattern: PixPatHandle?) -> Bool {
    guard let pattern, pattern.pointee != nil, currentPort() != nil else {
        fail()
        return false
    }
    use(pattern, \.fillPixPat) { $0.fillPat = $1 }
    return true
}

@c @implementation
public func FillCRect(_ p0: UnsafePointer<CQuickDraw.Rect>?, _ p1: PixPatHandle?) {
    guard filling(p1) else { return }
    draw(.fill, rect: p0)
}

@c @implementation
public func FillCOval(_ p0: UnsafePointer<CQuickDraw.Rect>?, _ p1: PixPatHandle?) {
    guard filling(p1) else { return }
    draw(.fill, oval: p0)
}

@c @implementation
public func FillCRoundRect(_ p0: UnsafePointer<CQuickDraw.Rect>?, _ p1: Int16, _ p2: Int16, _ p3: PixPatHandle?) {
    guard filling(p3) else { return }
    draw(.fill, roundRect: p0, p1, p2)
}

@c @implementation
public func FillCArc(_ p0: UnsafePointer<CQuickDraw.Rect>?, _ p1: Int16, _ p2: Int16, _ p3: PixPatHandle?) {
    guard filling(p3) else { return }
    draw(.fill, arc: p0, p1, p2)
}

@c @implementation
public func FillCRgn(_ p0: RgnHandle?, _ p1: PixPatHandle?) {
    guard filling(p1) else { return }
    draw(.fill, region: p0)
}

@c @implementation
public func FillCPoly(_ p0: PolyHandle?, _ p1: PixPatHandle?) {
    guard filling(p1) else { return }
    draw(.fill, polygon: p0)
}

/// The weight of blend and the pin of addPin and subPin.
@c @implementation
public func OpColor(_ p0: UnsafeMutablePointer<CQuickDraw.RGBColor>?) {
    guard let p0, let variables = currentPort()?.variables else { return fail() }
    variables.pointee.opColor = p0.pointee
}

@c @implementation
public func HiliteColor(_ p0: UnsafeMutablePointer<CQuickDraw.RGBColor>?) {
    guard let p0, let variables = currentPort()?.variables else { return fail() }
    variables.pointee.hiliteColor = p0.pointee
}

@c @implementation
public func GrafDevice(_ d: Int16) {
    guard let port = currentPort() else { return }
    if port.isColor { port.color.pointee.device = d } else { port.pointer.pointee.device = d }
}

@c @implementation
public func ColorBit(_ b: Int16) {
    guard let port = currentPort() else { return }
    if port.isColor { port.color.pointee.colrBit = b } else { port.pointer.pointee.colrBit = b }
}

// MARK: Pixel maps and patterns

@c @implementation
public func NewPixMap() -> PixMapHandle? {
    succeed()
    return PixMaps.make()
}

@c @implementation
public func DisposePixMap(_ p0: PixMapHandle?) {
    guard let p0 else { return fail() }
    PixMaps.dispose(p0)
    succeed()
}

@c @implementation
public func CopyPixMap(_ p0: PixMapHandle?, _ p1: PixMapHandle?) {
    guard let p0, let p1 else { return fail() }
    PixMaps.copy(p0, to: p1)
    succeed()
}

@c @implementation
public func NewPixPat() -> PixPatHandle? {
    succeed()
    return PixPats.empty()
}

/// Frees a pattern the library made; one a program built is its own.
@c @implementation
public func DisposePixPat(_ p0: PixPatHandle?) {
    guard let p0 else { return fail() }
    PixPats.dispose(p0)
    succeed()
}

@c @implementation
public func CopyPixPat(_ p0: PixPatHandle?, _ p1: PixPatHandle?) {
    guard let p0, let p1, let source = p0.pointee, let destination = p1.pointee else { return fail() }
    destination.pointee.patType = source.pointee.patType
    destination.pointee.pat1Data = source.pointee.pat1Data
    destination.pointee.patXValid = -1
    if let from = source.pointee.patMap, let to = destination.pointee.patMap { PixMaps.copy(from, to: to) }
    PixPats.replaceData(of: p1, with: PixPats.data(of: p0))
    succeed()
}

/// 'ppat' resources need a Resource Manager, which this library does not
/// have; a missing one is NULL with no error, as Mac OS 9.2.2 gave it.
@c @implementation
public func GetPixPat(_ p0: Int16) -> PixPatHandle? {
    succeed()
    return nil
}

/// A pattern of one RGB color: an 8 by 8 map of 2 bits whose table holds the
/// color after its four entries. The Macintosh dithers between the nearest
/// colors of an indexed device; here the nearest alone is drawn.
@c @implementation
public func MakeRGBPat(_ ph: PixPatHandle?, _ colorp: UnsafeMutablePointer<CQuickDraw.RGBColor>?) {
    guard let ph, let record = ph.pointee, let map = record.pointee.patMap, let colorp else { return fail() }
    let color = Graphite2D.RGBColor(colorp.pointee)
    let table = newTable([Graphite2D.RGBColor](repeating: color, count: 5), flags: 0, seed: ColorSeeds.next())
    var pixels = CPixMap()
    pixels.rowBytes = 2
    pixels.bounds = CRect(top: 0, left: 0, bottom: 8, right: 8)
    pixels.hRes = 72 << 16
    pixels.vRes = 72 << 16
    pixels.pixelSize = 2
    pixels.cmpCount = 1
    pixels.cmpSize = 2
    // The map keeps the table handle it has, with the new table in it.
    pixels.pmTable = map.pointee!.pointee.pmTable
    if let handle = pixels.pmTable {
        if let old = handle.pointee { UnsafeMutableRawPointer(old).deallocate() }
        handle.pointee = table.pointee
        table.deallocate()
    } else {
        pixels.pmTable = table
    }
    map.pointee!.pointee = pixels
    PixPats.replaceData(of: ph, with: (0 ..< 8).flatMap { _ -> [UInt8] in [0x11, 0x11, 0xBB, 0xBB] }.prefix(16).map { $0 })
    record.pointee.patType = 2
    record.pointee.patXValid = -1
    succeed()
}

// MARK: Changes a program makes to records itself

/// Nothing is kept from a pattern or a port between calls, so there is nothing
/// to remake.
@c @implementation
public func PixPatChanged(_ p0: PixPatHandle?) {
    p0?.pointee?.pointee.patXValid = -1
    succeed()
}

@c @implementation
public func PortChanged(_ p0: GrafPtr?) {
    succeed()
}

/// Drawing goes straight to the pixels, so there is no buffer to flush.
@c @implementation
public func QDFlushPortBuffer(_ p: CGrafPtr?, _ rgn: RgnHandle?) {
    succeed()
}
