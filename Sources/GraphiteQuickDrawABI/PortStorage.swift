// A GrafPort belongs to the program: it declares the record, reads its fields
// and writes them. So the record is the port, and a call makes a Graphite2D
// Port from it, over the same pixels, for as long as the call takes.
//
// QuickDraw's globals are the program's too; InitGraf says where. The one
// thing here is the screen: there is no display, so it is 640 by 480 pixels of
// memory, 1 bit deep, as qd.screenBits says.

import CQuickDraw
import GraphiteCore
import Graphite2D

typealias CGrafPortRecord = CQuickDraw.GrafPort
typealias CBitMap = CQuickDraw.BitMap
typealias CPattern = CQuickDraw.Pattern

enum Screen {
    static let rowBytes: Int16 = 80
    static let bounds = CRect(top: 0, left: 0, bottom: 480, right: 640)

    /// White until something draws.
    nonisolated(unsafe) static let pixels: UnsafeMutablePointer<CChar> = {
        let count = Int(rowBytes) * 480
        let memory = UnsafeMutablePointer<CChar>.allocate(capacity: count)
        memory.initialize(repeating: 0, count: count)
        return memory
    }()

    static var bitMap: CBitMap { CBitMap(baseAddr: pixels, rowBytes: rowBytes, bounds: bounds) }
}

enum CurrentPort {
    /// thePort before InitGraf, so SetPort and OpenPort work without it.
    nonisolated(unsafe) private static var unbound: GrafPtr?

    /// qd.thePort, once InitGraf has given it. The program may read and write
    /// it itself.
    nonisolated(unsafe) static var global: UnsafeMutablePointer<GrafPtr?>?

    static var port: GrafPtr? {
        get { global.map(\.pointee) ?? unbound }
        set {
            if let global { global.pointee = newValue } else { unbound = newValue }
        }
    }
}

/// The current port, or nil with QDError set.
func currentPort() -> GrafPtr? {
    guard let port = CurrentPort.port else {
        fail()
        return nil
    }
    succeed()
    return port
}

extension Graphite2D.Pattern {
    init(_ pattern: CPattern) {
        self.init(withUnsafeBytes(of: pattern.pat) { Array($0) })
    }

    var c: CPattern {
        var pattern = CPattern()
        withUnsafeMutableBytes(of: &pattern.pat) { $0.copyBytes(from: rows) }
        return pattern
    }
}

/// The region a port's handle holds; an empty one, which nothing is drawn
/// through, for a closed port's NULL.
private func region(of handle: RgnHandle?) -> Graphite2D.Region {
    handle.flatMap(RegionStorage.load) ?? Graphite2D.Region()
}

/// The record's bitmap as pixels; nil if it has no memory, covers nothing, has
/// rows too short for its bounds, or has a rowBytes of 0x4000 or more, which
/// is a color port's pixel map or not a bitmap.
func pixels(of bits: CBitMap) -> PixelBuffer? {
    let bounds = GraphiteCore.Rect(bits.bounds)
    let rowBytes = Int(bits.rowBytes)
    guard let base = bits.baseAddr, !bounds.isEmpty, rowBytes >= (bounds.width + 7) / 8, rowBytes < 0x4000 else {
        return nil
    }
    return PixelBuffer(wrapping: UnsafeMutableRawPointer(base), rowBytes: rowBytes, bounds: bounds, format: .indexed(depth: 1))
}

/// A Graphite2D port with what the record says. It draws into the record's
/// pixels.
func enginePort(_ record: CGrafPortRecord) -> Graphite2D.Port {
    let port: Graphite2D.Port
    if let pixels = pixels(of: record.portBits) {
        port = Graphite2D.Port(pixels: pixels)
        port.portRect = GraphiteCore.Rect(record.portRect)
    } else {
        port = Graphite2D.Port(portRect: GraphiteCore.Rect(record.portRect))
        port.pixelBounds = GraphiteCore.Rect(record.portBits.bounds)
    }
    port.visibleRegion = region(of: record.visRgn)
    port.clipRegion = region(of: record.clipRgn)
    port.backPattern = Graphite2D.Pattern(record.bkPat)
    port.fillPattern = Graphite2D.Pattern(record.fillPat)
    port.pen = Graphite2D.PenState(location: GraphiteCore.Point(record.pnLoc), size: GraphiteCore.Point(record.pnSize),
                                   mode: TransferMode(rawValue: record.pnMode), pattern: Graphite2D.Pattern(record.pnPat),
                                   visibility: record.pnVis)
    port.text = Graphite2D.TextSettings(font: record.txFont, face: record.txFace, size: record.txSize,
                                        mode: TransferMode(rawValue: record.txMode), spaceExtra: Fixed(rawValue: record.spExtra))
    // In a black and white port every color but white is black, as Mac OS
    // 9.2.2 copied them.
    port.foreColor = Int32(record.fgColor) == 30 ? .white : .black
    port.backColor = Int32(record.bkColor) == 30 ? .white : .black
    return port
}

/// Draws in the current port, with what is being recorded for it. The pen's
/// location and visibility are all that is left in the record.
func drawing(_ draw: (Graphite2D.Port) -> Void) {
    guard let record = currentPort() else { return }
    let port = enginePort(record.pointee)
    var recordings = Recordings[record]
    port.regionRecording = recordings.region
    port.openPolygon = recordings.polygon?.points
    draw(port)
    record.pointee.pnLoc = port.pen.location.c
    record.pointee.pnVis = port.pen.visibility
    recordings.region = port.regionRecording
    recordings.polygon = port.openPolygon.map { ($0, recordings.polygon?.handle) }
    Recordings[record] = recordings
}

/// Changes the current port's rectangles and visible region as the engine
/// does for SetOrigin, PortSize and MovePortTo.
func changingGeometry(_ change: (Graphite2D.Port) -> Void) {
    guard let record = currentPort() else { return }
    let port = enginePort(record.pointee)
    let visible = port.visibleRegion
    change(port)
    record.pointee.portBits.bounds = port.pixelBounds.c
    record.pointee.portRect = port.portRect.c
    if port.visibleRegion != visible, let handle = record.pointee.visRgn {
        RegionStorage.store(port.visibleRegion, in: handle)
    }
}
