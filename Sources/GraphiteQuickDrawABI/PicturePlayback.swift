// DrawPicture: a picture's operations put into the current port and drawn
// through its procedures, so that a program's own see them, and the picture
// read through its getPicProc, so that one can be spooled from a file. The
// port's state is put back afterwards.

import CQuickDraw
import GraphiteCore
import Graphite2D

/// Where StdGetPic reads from: the picture DrawPicture is drawing.
private enum Playback {
    nonisolated(unsafe) static var cursor: UnsafeRawPointer?
}

@c @implementation
public func StdGetPic(_ dp: UnsafeMutableRawPointer?, _ bc: Int16) {
    guard let dp, bc > 0, let cursor = Playback.cursor else { return fail() }
    dp.copyMemory(from: cursor, byteCount: Int(bc))
    Playback.cursor = cursor + Int(bc)
}

/// The next `count` bytes of the picture, from the port's getPicProc.
private func read(_ count: Int) -> [UInt8]? {
    guard let record = currentPort() else { return nil }
    let proc = record.procs?.getPicProc
    var bytes = [UInt8](repeating: 0, count: count)
    bytes.withUnsafeMutableBytes { buffer in
        var start = 0
        while start < buffer.count {
            let part = min(0x7FFE, buffer.count - start)
            let to = buffer.baseAddress! + start
            if let proc { proc(to, Int16(part)) } else { StdGetPic(to, Int16(part)) }
            start += part
        }
    }
    return bytes
}

/// What DrawPicture changes in the port.
private struct SavedState {
    let pnLoc, pnSize: CPoint
    let pnMode: Int16
    let pnPat, bkPat, fillPat: CPattern
    let txFont, txMode, txSize: Int16
    let txFace: UInt8
    let fgColor, bkColor: Int32
    let colors: (CQuickDraw.RGBColor, CQuickDraw.RGBColor)?
    let clip: Graphite2D.Region

    init(_ record: PortRef) {
        pnLoc = record.pnLoc
        pnSize = record.pnSize
        pnMode = record.pnMode
        pnPat = record.pnPat
        bkPat = record.bkPat
        fillPat = record.fillPat
        txFont = record.txFont
        txMode = record.txMode
        txSize = record.txSize
        txFace = record.txFace
        fgColor = record.fgColor
        bkColor = record.bkColor
        colors = record.isColor ? (record.color.pointee.rgbFgColor, record.color.pointee.rgbBkColor) : nil
        clip = record.clipRgn.flatMap(RegionStorage.load) ?? Graphite2D.Region()
    }

    func restore(_ record: PortRef) {
        record.pnLoc = pnLoc
        record.pnSize = pnSize
        record.pnMode = pnMode
        record.pnPat = pnPat
        record.bkPat = bkPat
        record.fillPat = fillPat
        record.txFont = txFont
        record.txMode = txMode
        record.txSize = txSize
        record.txFace = txFace
        record.fgColor = fgColor
        record.bkColor = bkColor
        if let colors {
            record.color.pointee.rgbFgColor = colors.0
            record.color.pointee.rgbBkColor = colors.1
        }
        if let handle = record.clipRgn { RegionStorage.store(clip, in: handle) }
    }
}

/// The state a picture starts from.
private func reset(_ record: PortRef) {
    record.pnSize = CPoint(v: 1, h: 1)
    record.pnMode = TransferMode.patCopy.rawValue
    record.pnPat = Graphite2D.Pattern.black.c
    record.bkPat = Graphite2D.Pattern.white.c
    record.fillPat = Graphite2D.Pattern.black.c
    record.txFont = 0
    record.txFace = 0
    record.txMode = 1
    record.txSize = 0
    var black = Graphite2D.RGBColor.black.c, white = Graphite2D.RGBColor.white.c
    RGBForeColor(&black)
    RGBBackColor(&white)
}

/// Calls `body` with a pixel map or bitmap of the pixels.
private func withBitMap(_ pixels: PixelBuffer, _ body: (UnsafePointer<CBitMap>) -> Void) {
    let depth = pixels.format.depth
    if pixels.isBitMap {
        var map = CBitMap(baseAddr: pixels.baseAddress.assumingMemoryBound(to: CChar.self),
                          rowBytes: Int16(pixels.rowBytes), bounds: pixels.bounds.c)
        return body(&map)
    }
    var map = CPixMap()
    map.baseAddr = pixels.baseAddress.assumingMemoryBound(to: CChar.self)
    map.rowBytes = Int16(bitPattern: UInt16(pixels.rowBytes) | 0x8000)
    map.bounds = pixels.bounds.c
    map.hRes = 72 << 16
    map.vRes = 72 << 16
    map.pixelSize = Int16(depth)
    map.pixelType = depth > 8 ? 16 : 0
    map.cmpCount = depth > 8 ? 3 : 1
    map.cmpSize = Int16(depth == 16 ? 5 : (depth == 32 ? 8 : depth))
    let table = depth > 8 ? nil : newTable((0 ..< 1 << depth).map { pixels.color(for: UInt32($0)) }, flags: 0, seed: Int32(depth))
    map.pmTable = table
    withUnsafeBytes(of: &map) { body($0.baseAddress!.assumingMemoryBound(to: CBitMap.self)) }
    if let table { disposeHandle(table) }
}

/// Calls `body` with a handle holding the region.
private func withRegion(_ region: Graphite2D.Region, _ body: (RgnHandle) -> Void) {
    let handle = RegionStorage.make()
    RegionStorage.store(region, in: handle)
    body(handle)
    RegionStorage.dispose(handle)
}

private struct Player {

    let destination: GraphiteCore.Rect
    var map: Graphite2D.Picture.Mapping
    let saved: SavedState
    var ovalSize = GraphiteCore.Point(v: 0, h: 0)

    func draw(_ verb: PictureVerb, _ shape: PictureShape) {
        guard let verb = Verb(rawValue: Int8(verb.rawValue)) else { return }
        switch shape {
        case .rect(let rect):
            var mapped = map.rect(rect).c
            GraphiteQuickDrawABI.draw(verb, rect: &mapped)
        case .roundRect(let rect, let width, let height):
            var mapped = map.rect(rect).c
            let size = map.size(GraphiteCore.Point(v: height, h: width))
            GraphiteQuickDrawABI.draw(verb, roundRect: &mapped, size.h, size.v)
        case .oval(let rect):
            var mapped = map.rect(rect).c
            GraphiteQuickDrawABI.draw(verb, oval: &mapped)
        case .arc(let rect, let start, let angle):
            var mapped = map.rect(rect).c
            GraphiteQuickDrawABI.draw(verb, arc: &mapped, start, angle)
        case .polygon(let polygon):
            let handle = PolygonStorage.make()
            PolygonStorage.store(Graphite2D.Polygon(points: polygon.points.map(map.point)), in: handle)
            GraphiteQuickDrawABI.draw(verb, polygon: handle)
            PolygonStorage.dispose(handle)
        case .region(let region):
            withRegion(map.region(region)) { GraphiteQuickDrawABI.draw(verb, region: $0) }
        }
    }

    private func copy(_ pixels: PixelBuffer, _ source: GraphiteCore.Rect, _ target: GraphiteCore.Rect, _ mode: TransferMode,
                      _ mask: Graphite2D.Region?) {
        var from = source.c, to = map.rect(target).c
        withBitMap(pixels) { bits in
            if let mask {
                withRegion(map.region(mask)) { GraphiteQuickDrawABI.draw(bits: bits, &from, &to, mode.rawValue, $0) }
            } else {
                GraphiteQuickDrawABI.draw(bits: bits, &from, &to, mode.rawValue, nil)
            }
        }
    }

    private func text(_ string: PascalString, at location: GraphiteCore.Point, _ record: PortRef) {
        record.pnLoc = map.point(location).c
        var bytes = string.bytes.map { CChar(bitPattern: $0) }
        let numerator = CPoint(v: Int16(clamping: destination.height), h: Int16(clamping: destination.width))
        let denominator = CPoint(v: Int16(clamping: map.frame.height), h: Int16(clamping: map.frame.width))
        let count = Int16(bytes.count)
        bytes.withUnsafeMutableBufferPointer { buffer in
            guard let start = buffer.baseAddress else { return }
            if let proc = record.procs?.textProc {
                proc(count, start, numerator, denominator)
            } else {
                StdText(count, start, numerator, denominator)
            }
        }
    }

    private func comment(_ kind: Int16, _ data: [UInt8]) {
        guard !data.isEmpty else { return PicComment(kind, 0, nil) }
        let handle = newByteHandle(data)
        PicComment(kind, Int16(clamping: data.count), handle)
        disposeByteHandle(handle)
    }

    mutating func play(_ operation: Graphite2D.Picture.Operation, _ record: PortRef) {
        switch operation {
        case .clip(let region):
            if let handle = record.clipRgn { RegionStorage.store(map.region(region).intersection(saved.clip), in: handle) }
        case .origin(let dh, let dv):
            map = Graphite2D.Picture.Mapping(frame: map.frame.offsetBy(dh: dh, dv: dv), destination: destination)
        case .backPattern(let pattern): record.bkPat = pattern.c
        case .penPattern(let pattern): record.pnPat = pattern.c
        case .fillPattern(let pattern): record.fillPat = pattern.c
        case .penSize(let size): record.pnSize = map.size(size).c
        case .penMode(let mode): record.pnMode = mode.rawValue
        case .ovalSize(let size): ovalSize = size
        case .foreColor(let color):
            var color = color.c
            RGBForeColor(&color)
        case .backColor(let color):
            var color = color.c
            RGBBackColor(&color)
        case .opColor(let color): record.variables?.pointee.opColor = color.c
        case .highlightColor(let color): record.variables?.pointee.hiliteColor = color.c
        case .highlightNext: LowMemory.hiliteMode &= ~LowMemory.highlightBit
        case .textFont(let font): record.txFont = font
        case .textFace(let face): record.txFace = face
        case .textSize(let size): record.txSize = size
        case .textMode(let mode): record.txMode = mode.rawValue
        case .fontName: break
        case .text(let string, let location): text(string, at: location, record)
        case .line(let from, let to):
            record.pnLoc = map.point(from).c
            drawLine(to: map.point(to).c)
        case .shape(let verb, let shape): draw(verb, shape)
        case .pixels(let pixels, let source, let target, let mode, let mask): copy(pixels, source, target, mode, mask)
        // There is no QuickTime to decode these.
        case .compressedImage: break
        case .comment(let kind, let data): comment(kind, data)
        }
    }
}

@c @implementation
public func DrawPicture(_ pic: UnsafeMutablePointer<UnsafeMutablePointer<CQuickDraw.Picture>?>?, _ destrp: UnsafePointer<CQuickDraw.Rect>?) {
    guard let record = currentPort() else { return }
    guard let picture = pic?.pointee, let destrp else { return fail() }
    let frame = GraphiteCore.Rect(picture.pointee.picFrame)
    let destination = GraphiteCore.Rect(destrp.pointee)
    let outer = Playback.cursor
    Playback.cursor = UnsafeRawPointer(picture) + 10
    defer { Playback.cursor = outer }
    let saved = SavedState(record)
    reset(record)
    defer {
        saved.restore(record)
    }
    var player = Player(destination: destination, map: Graphite2D.Picture.Mapping(frame: frame, destination: destination), saved: saved)
    do throws(MacError) {
        var stream = try PictureStream(frame: frame, source: read)
        while let operation = try stream.next() { player.play(operation, record) }
        succeed()
    } catch {
        fail()
    }
}
