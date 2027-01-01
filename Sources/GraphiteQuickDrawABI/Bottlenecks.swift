// The standard procedures a port's drawing goes through, and SetStdProcs. A
// drawing call hands its arguments to the procedure the port's grafProcs
// names, or to the standard one, which records into an open picture and draws.

import CQuickDraw
import GraphiteCore
import Graphite2D
import GraphiteText

/// GrafVerb.
enum Verb: Int8 {
    case frame, paint, erase, invert, fill
}

private func operation(_ verb: Verb, _ record: PortRef) -> ShapeOperation {
    switch verb {
    case .frame: return .frame
    case .paint: return .paint
    case .erase: return .erase
    case .invert: return .invert
    case .fill: return .fill(record.fillPattern)
    }
}

// MARK: Calling the port's procedures

func draw(_ verb: Verb, rect: UnsafePointer<CRect>?) {
    guard let record = currentPort() else { return }
    guard let rect else { return fail() }
    if let proc = record.procs?.rectProc { proc(verb.rawValue, rect) } else { StdRect(verb.rawValue, rect) }
}

func draw(_ verb: Verb, oval rect: UnsafePointer<CRect>?) {
    guard let record = currentPort() else { return }
    guard let rect else { return fail() }
    if let proc = record.procs?.ovalProc { proc(verb.rawValue, rect) } else { StdOval(verb.rawValue, rect) }
}

func draw(_ verb: Verb, roundRect rect: UnsafePointer<CRect>?, _ width: Int16, _ height: Int16) {
    guard let record = currentPort() else { return }
    guard let rect else { return fail() }
    if let proc = record.procs?.rRectProc {
        proc(verb.rawValue, rect, width, height)
    } else {
        StdRRect(verb.rawValue, rect, width, height)
    }
}

func draw(_ verb: Verb, arc rect: UnsafePointer<CRect>?, _ start: Int16, _ angle: Int16) {
    guard let record = currentPort() else { return }
    guard let rect else { return fail() }
    if let proc = record.procs?.arcProc {
        proc(verb.rawValue, rect, start, angle)
    } else {
        StdArc(verb.rawValue, rect, start, angle)
    }
}

func draw(_ verb: Verb, region: RgnHandle?) {
    guard let record = currentPort() else { return }
    guard let region else { return fail() }
    if let proc = record.procs?.rgnProc { proc(verb.rawValue, region) } else { StdRgn(verb.rawValue, region) }
}

func draw(_ verb: Verb, polygon: PolyHandle?) {
    guard let record = currentPort() else { return }
    guard let polygon else { return fail() }
    if let proc = record.procs?.polyProc { proc(verb.rawValue, polygon) } else { StdPoly(verb.rawValue, polygon) }
}

func drawLine(to point: CPoint) {
    guard let record = currentPort() else { return }
    if let proc = record.procs?.lineProc { proc(point) } else { StdLine(point) }
}

func drawText(_ count: Int16, _ text: UnsafeMutablePointer<CChar>) {
    guard let record = currentPort() else { return }
    let one = CPoint(v: 1, h: 1)
    if let proc = record.procs?.textProc { proc(count, text, one, one) } else { StdText(count, text, one, one) }
}

/// The width of text, from the port's txMeasProc.
func measuredWidth(_ count: Int16, _ text: UnsafeMutablePointer<CChar>) -> Int16 {
    guard let record = currentPort() else { return 0 }
    var numerator = CPoint(v: 256, h: 256), denominator = CPoint(v: 256, h: 256)
    var info = CQuickDraw.FontInfo()
    if let proc = record.procs?.txMeasProc { return proc(count, text, &numerator, &denominator, &info) }
    return StdTxMeas(count, text, &numerator, &denominator, &info)
}

func draw(bits: UnsafePointer<CBitMap>, _ source: UnsafePointer<CRect>, _ destination: UnsafePointer<CRect>, _ mode: Int16,
          _ mask: RgnHandle?) {
    guard let record = currentPort() else { return }
    if let proc = record.procs?.bitsProc {
        proc(bits, source, destination, mode, mask)
    } else {
        StdBits(bits, source, destination, mode, mask)
    }
}

// MARK: The standard procedures

/// The verb, and the port it draws in; nil with QDError set.
private func standard(_ verb: Int8) -> (Verb, PortRef)? {
    guard let verb = Verb(rawValue: verb), let record = currentPort() else {
        fail()
        return nil
    }
    return (verb, record)
}

@c @implementation
public func StdRect(_ v: Int8, _ rp: UnsafePointer<CQuickDraw.Rect>?) {
    guard let (verb, record) = standard(v), let rp else { return fail() }
    let rect = GraphiteCore.Rect(rp.pointee)
    recording(record)?.rect(verb, rect, record)
    painting { $0.perform(operation(verb, record), rect: rect) }
}

@c @implementation
public func StdRRect(_ verb: Int8, _ r: UnsafePointer<CQuickDraw.Rect>?, _ width: Int16, _ height: Int16) {
    guard let (verb, record) = standard(verb), let r else { return fail() }
    let rect = GraphiteCore.Rect(r.pointee)
    recording(record)?.roundRect(verb, rect, width, height, record)
    painting { $0.perform(operation(verb, record), roundRect: rect, ovalWidth: width, ovalHeight: height) }
}

@c @implementation
public func StdOval(_ v: Int8, _ rp: UnsafePointer<CQuickDraw.Rect>?) {
    guard let (verb, record) = standard(v), let rp else { return fail() }
    let rect = GraphiteCore.Rect(rp.pointee)
    recording(record)?.oval(verb, rect, record)
    painting { $0.perform(operation(verb, record), oval: rect) }
}

@c @implementation
public func StdArc(_ verb: Int8, _ r: UnsafePointer<CQuickDraw.Rect>?, _ starta: Int16, _ arca: Int16) {
    guard let (verb, record) = standard(verb), let r else { return fail() }
    let rect = GraphiteCore.Rect(r.pointee)
    recording(record)?.arc(verb, rect, starta, arca, record)
    painting { $0.perform(operation(verb, record), arc: rect, startAngle: starta, arcAngle: arca) }
}

@c @implementation
public func StdPoly(_ verb: Int8, _ ph: PolyHandle?) {
    guard let (verb, record) = standard(verb), let ph, let polygon = PolygonStorage.load(ph) else { return fail() }
    recording(record)?.polygon(verb, polygon, record)
    painting { $0.perform(operation(verb, record), polygon: polygon) }
}

@c @implementation
public func StdRgn(_ verb: Int8, _ rgn: RgnHandle?) {
    guard let (verb, record) = standard(verb), let rgn, let region = RegionStorage.load(rgn) else { return fail() }
    recording(record)?.region(verb, region, record)
    painting { $0.perform(operation(verb, record), region: region) }
}

@c @implementation
public func StdLine(_ p: CQuickDraw.Point) {
    guard let record = currentPort() else { return }
    let end = GraphiteCore.Point(p)
    recording(record)?.line(from: GraphiteCore.Point(record.pnLoc), to: end, record)
    painting { $0.line(to: end) }
}

/// A size of zero is the system font's 12 points.
private func scaled(_ size: Int16, _ numerator: Int16, _ denominator: Int16) -> Int16 {
    guard numerator != denominator, numerator > 0, denominator > 0 else { return size }
    return Int16(clamping: (Int(size == 0 ? 12 : size) * Int(numerator) + Int(denominator) / 2) / Int(denominator))
}

private func text(_ bytes: UnsafeMutablePointer<CChar>, _ count: Int16) -> [UInt8] {
    Array(UnsafeRawBufferPointer(start: bytes, count: max(0, Int(count))))
}

@c @implementation
public func StdText(_ n: Int16, _ textbufp: UnsafeMutablePointer<CChar>?, _ num: CQuickDraw.Point, _ den: CQuickDraw.Point) {
    guard let record = currentPort(), let textbufp else { return fail() }
    let characters = text(textbufp, n)
    recording(record)?.text(characters, record)
    let size = record.txSize
    record.txSize = scaled(size, num.v, den.v)
    // The width comes from the measuring procedure, as the program's own may
    // want to see it.
    _ = measuredWidth(n, textbufp)
    painting { $0.drawText(macRoman: characters, fonts: Fonts.registry) }
    record.txSize = size
}

@c @implementation
public func StdTxMeas(_ n: Int16, _ p: UnsafeMutablePointer<CChar>?, _ nump: UnsafeMutablePointer<CQuickDraw.Point>?,
                      _ denp: UnsafeMutablePointer<CQuickDraw.Point>?, _ finfop: UnsafeMutablePointer<CQuickDraw.FontInfo>?) -> Int16 {
    guard let record = currentPort(), let p else {
        fail()
        return 0
    }
    let port = enginePort(record)
    if let nump, let denp { port.text.size = scaled(port.text.size, nump.pointee.v, denp.pointee.v) }
    if let finfop {
        let metrics = port.fontInfo(fonts: Fonts.registry)
        finfop.pointee = CQuickDraw.FontInfo(ascent: metrics.ascent, descent: metrics.descent, widMax: metrics.widMax,
                                             leading: metrics.leading)
    }
    return Int16(clamping: port.textWidth(macRoman: text(p, n), fonts: Fonts.registry))
}

/// Copies into the current port, within its clip and visible regions.
@c @implementation
public func StdBits(_ srcbmp: UnsafePointer<CQuickDraw.BitMap>?, _ srcrp: UnsafePointer<CQuickDraw.Rect>?,
                    _ dstrp: UnsafePointer<CQuickDraw.Rect>?, _ mode: Int16, _ mask: RgnHandle?) {
    guard let record = currentPort(), let srcbmp, let srcrp, let dstrp, let source = pixels(of: srcbmp) else { return fail() }
    var region: Graphite2D.Region?
    if let mask {
        guard let loaded = RegionStorage.load(mask) else { return fail() }
        region = loaded
    }
    let from = GraphiteCore.Rect(srcrp.pointee), to = GraphiteCore.Rect(dstrp.pointee)
    recording(record)?.bits(source, from, to, mode, region, record)
    // CopyBits draws nothing while the pen is hidden.
    guard record.pnVis >= 0 else { return }
    painting { $0.copyBits(from: source, sourceRect: from, destinationRect: to, mode: TransferMode(rawValue: mode), mask: region) }
}

@c @implementation
public func StdComment(_ kind: Int16, _ size: Int16, _ hand: UnsafeMutablePointer<UnsafeMutablePointer<CChar>?>?) {
    guard let record = currentPort() else { return }
    var data: [UInt8] = []
    if size > 0, let block = hand?.pointee { data = text(block, size) }
    recording(record)?.comment(kind, data, record)
}

// MARK: SetStdProcs

private func standardProcs() -> CQuickDraw.QDProcs {
    var procs = CQuickDraw.QDProcs()
    procs.textProc = { StdText($0, $1, $2, $3) }
    procs.lineProc = { StdLine($0) }
    procs.rectProc = { StdRect($0, $1) }
    procs.rRectProc = { StdRRect($0, $1, $2, $3) }
    procs.ovalProc = { StdOval($0, $1) }
    procs.arcProc = { StdArc($0, $1, $2, $3) }
    procs.polyProc = { StdPoly($0, $1) }
    procs.rgnProc = { StdRgn($0, $1) }
    procs.bitsProc = { StdBits($0, $1, $2, $3, $4) }
    procs.commentProc = { StdComment($0, $1, $2) }
    procs.txMeasProc = { StdTxMeas($0, $1, $2, $3, $4) }
    procs.getPicProc = { StdGetPic($0, $1) }
    procs.putPicProc = { StdPutPic($0, $1) }
    return procs
}

@c @implementation
public func SetStdProcs(_ procs: UnsafeMutablePointer<CQuickDraw.QDProcs>?) {
    guard let procs else { return fail() }
    procs.pointee = standardProcs()
    succeed()
}

@c @implementation
public func SetStdCProcs(_ cProcs: UnsafeMutablePointer<CQuickDraw.CQDProcs>?) {
    guard let cProcs else { return fail() }
    cProcs.pointee = CQuickDraw.CQDProcs()
    UnsafeMutableRawPointer(cProcs).storeBytes(of: standardProcs(), as: CQuickDraw.QDProcs.self)
    let opcode: QDOpcodeProcPtr = { StdOpcode($0, $1, $2, $3) }
    cProcs.pointee.opcodeProc = unsafeBitCast(opcode, to: UnsafeMutablePointer<CChar>.self)
    succeed()
}

/// What a picture's unknown opcodes do: nothing. DrawPicture skips them, and
/// doesn't ask the port's opcodeProc.
@c @implementation
public func StdOpcode(_ fromRect: UnsafePointer<CQuickDraw.Rect>?, _ toRect: UnsafePointer<CQuickDraw.Rect>?, _ opcode: UInt16,
                      _ version: Int16) {
    succeed()
}
