// OpenPicture to ClosePicture: what the standard procedures are asked to draw,
// written as picture opcodes as Mac OS 9.2.2 wrote them. A black and white
// port records a version 1 picture and a color port a version 2 one; the port's
// state is written only when what it is about to draw needs it and it has
// changed.

import CQuickDraw
import GraphiteCore
import Graphite2D

typealias CPicHandle = UnsafeMutablePointer<UnsafeMutablePointer<CQuickDraw.Picture>?>

/// The pictures the library made, which KillPicture frees. picSize and
/// picFrame are in the host's byte order, as a program reads them; the opcodes
/// after them are a picture's bytes, big-endian.
enum Pictures {

    nonisolated(unsafe) private static var open: Set<UnsafeMutableRawPointer> = []

    static func make(size: Int, frame: GraphiteCore.Rect, data: [UInt8]) -> CPicHandle {
        let handle = CPicHandle.allocate(capacity: 1)
        handle.initialize(to: block(size, frame, data))
        open.insert(UnsafeMutableRawPointer(handle))
        return handle
    }

    private static func block(_ size: Int, _ frame: GraphiteCore.Rect, _ data: [UInt8]) -> UnsafeMutablePointer<CQuickDraw.Picture> {
        let memory = UnsafeMutableRawPointer.allocate(byteCount: 10 + data.count, alignment: 8)
        memory.storeBytes(of: Int16(truncatingIfNeeded: size), as: Int16.self)
        memory.storeBytes(of: frame.c, toByteOffset: 2, as: CRect.self)
        data.withUnsafeBytes { if let from = $0.baseAddress { (memory + 10).copyMemory(from: from, byteCount: $0.count) } }
        return memory.assumingMemoryBound(to: CQuickDraw.Picture.self)
    }

    static func store(size: Int, frame: GraphiteCore.Rect, data: [UInt8], in handle: CPicHandle) {
        guard open.contains(UnsafeMutableRawPointer(handle)) else { return }
        if let old = handle.pointee { UnsafeMutableRawPointer(old).deallocate() }
        handle.pointee = block(size, frame, data)
    }

    static func dispose(_ handle: CPicHandle) {
        guard open.remove(UnsafeMutableRawPointer(handle)) != nil else { return }
        if let old = handle.pointee { UnsafeMutableRawPointer(old).deallocate() }
        handle.deallocate()
    }
}

extension PixelBuffer {
    /// Whether these are a bitmap's pixels: 1 bit, white and black.
    var isBitMap: Bool { format.depth == 1 && color(for: 0) == .white && color(for: 1) == .black }
}

/// The recording of the current port that takes what is drawn: none while the
/// pen is hidden more than OpenPicture hid it.
func recording(_ record: PortRef) -> PictureRecording? {
    record.pnVis >= -1 ? Recordings[record.pointer].picture : nil
}

private func words(_ values: [Int16]) -> [UInt8] {
    values.flatMap { [UInt8(truncatingIfNeeded: $0 >> 8), UInt8(truncatingIfNeeded: $0)] }
}

private func word(_ value: Int16) -> [UInt8] { words([value]) }

private func long(_ value: Int32) -> [UInt8] {
    words([Int16(truncatingIfNeeded: value >> 16), Int16(truncatingIfNeeded: value)])
}

private func bytes(_ point: GraphiteCore.Point) -> [UInt8] { words([point.v, point.h]) }

private func bytes(_ rect: GraphiteCore.Rect) -> [UInt8] { words([rect.top, rect.left, rect.bottom, rect.right]) }

private func bytes(_ color: Graphite2D.RGBColor) -> [UInt8] {
    [color.red, color.green, color.blue].flatMap { [UInt8(truncatingIfNeeded: $0 >> 8), UInt8(truncatingIfNeeded: $0)] }
}

private func bytes(_ pattern: CPattern) -> [UInt8] { withUnsafeBytes(of: pattern.pat) { Array($0) } }

/// The names a version 2 picture gives the fonts it uses.
private let fontNames: [Int16: String] = [
    1: "Geneva", 2: "New York", 3: "Geneva", 4: "Monaco", 20: "Times", 21: "Helvetica", 22: "Courier", 23: "Symbol",
]

final class PictureRecording {

    let handle: CPicHandle
    let frame: GraphiteCore.Rect
    let version: Int

    /// What StdPutPic has kept, after the picture's size and frame.
    var data: [UInt8] = []

    /// The picture's length, whoever keeps its bytes.
    private var length = 10

    // The state as the picture has it so far.
    private var hasDefaultHilite = false
    private var foreColor = Graphite2D.RGBColor.black
    private var backColor = Graphite2D.RGBColor.white
    private var opColor = Graphite2D.RGBColor.black
    private var foreConstant: Int32 = 33
    private var backConstant: Int32 = 30
    private var origin: GraphiteCore.Point
    private var clip: Graphite2D.Region?
    private var penSize = GraphiteCore.Point(v: 1, h: 1)
    private var penMode: Int16 = 8
    private var penPattern = Graphite2D.Pattern.black.c
    private var fillPattern = Graphite2D.Pattern.black.c
    private var backPattern = Graphite2D.Pattern.white.c
    private var ovalSize = GraphiteCore.Point(v: 0, h: 0)
    private var lineEnd: GraphiteCore.Point?
    private var lastRects: [UInt8: GraphiteCore.Rect] = [:]
    private var lastRect: GraphiteCore.Rect?
    private var textLocation = GraphiteCore.Point(v: 0, h: 0)
    private var hasText = false
    private var font: Int16 = 0
    private var face: UInt8 = 0
    private var textMode: Int16 = 1
    private var textSize: Int16 = 0

    init(handle: CPicHandle, frame: GraphiteCore.Rect, version: Int, origin: GraphiteCore.Point) {
        self.handle = handle
        self.frame = frame
        self.version = version
        self.origin = origin
    }

    // MARK: Writing

    /// Hands one field to the port's putPicProc.
    private func put(_ field: [UInt8]) {
        guard !field.isEmpty, let record = currentPort() else { return }
        length += field.count
        var start = 0
        while start < field.count {
            let count = min(0x7FFE, field.count - start)
            field.withUnsafeBytes { buffer in
                let from = buffer.baseAddress! + start
                if let proc = record.procs?.putPicProc { proc(from, Int16(count)) } else { StdPutPic(from, Int16(count)) }
            }
            start += count
        }
    }

    /// An opcode and its fields. A version 2 picture's data is padded to a
    /// word.
    private func write(_ opcode: UInt16, _ fields: [UInt8]...) {
        put(version == 1 ? [UInt8(truncatingIfNeeded: opcode)] : word(Int16(bitPattern: opcode)))
        for field in fields { put(field) }
        if version == 2, length % 2 == 1 { put([0]) }
    }

    func begin(hRes: Int32?, vRes: Int32?, source: GraphiteCore.Rect) {
        if version == 1 {
            put([0x11])
            put([0x01])
            return
        }
        write(0x0011, [0x02, 0xFF])
        if let hRes, let vRes {
            write(0x0C00, word(-2), word(0), long(hRes), long(vRes), bytes(source), long(0))
        } else {
            let edges = [frame.left, frame.top, frame.right, frame.bottom].flatMap { long(Int32($0) << 16) }
            write(0x0C00, long(-1), edges, long(0))
        }
    }

    func end() {
        write(0x00FF)
        Pictures.store(size: length, frame: frame, data: data, in: handle)
    }

    // MARK: State

    /// What every drawing operation needs: the colors, the origin and the
    /// clip region.
    private func prepare(_ record: PortRef) {
        if record.isColor {
            if !hasDefaultHilite {
                write(0x001E)
                hasDefaultHilite = true
            }
            if LowMemory.isHighlighting { write(0x001C) }
            let fore = Graphite2D.RGBColor(record.color.pointee.rgbFgColor)
            if fore != foreColor { write(0x001A, bytes(fore)) }
            foreColor = fore
            let back = Graphite2D.RGBColor(record.color.pointee.rgbBkColor)
            if back != backColor { write(0x001B, bytes(back)) }
            backColor = back
            if let variables = record.variables {
                let weight = Graphite2D.RGBColor(variables.pointee.opColor)
                if weight != opColor { write(0x001F, bytes(weight)) }
                opColor = weight
            }
        } else {
            if record.fgColor != foreConstant { write(0x0E, long(record.fgColor)) }
            foreConstant = record.fgColor
            if record.bkColor != backConstant { write(0x0F, long(record.bkColor)) }
            backConstant = record.bkColor
        }
        let corner = GraphiteCore.Rect(record.portRect).topLeft
        if corner != origin { write(0x0C, words([corner.h &- origin.h, corner.v &- origin.v])) }
        origin = corner
        let region = record.clipRgn.flatMap(RegionStorage.load) ?? Graphite2D.Region()
        if region != clip { write(0x01, region.record) }
        clip = region
    }

    private func preparePen(_ record: PortRef) {
        let size = GraphiteCore.Point(record.pnSize)
        if size != penSize { write(0x07, bytes(size)) }
        penSize = size
        if record.pnMode != penMode { write(0x08, word(record.pnMode)) }
        penMode = record.pnMode
        if bytes(record.pnPat) != bytes(penPattern) { write(0x09, bytes(record.pnPat)) }
        penPattern = record.pnPat
    }

    private func prepare(_ verb: Verb, _ record: PortRef) {
        prepare(record)
        preparePen(record)
        if verb != .frame, bytes(record.bkPat) != bytes(backPattern) {
            write(0x02, bytes(record.bkPat))
            backPattern = record.bkPat
        }
        if verb == .fill, bytes(record.fillPat) != bytes(fillPattern) {
            write(0x0A, bytes(record.fillPat))
            fillPattern = record.fillPat
        }
    }

    // MARK: Shapes

    /// A shape drawn in a rectangle, by its short form if the rectangle is
    /// both the last of its kind and the last of any.
    private func shape(_ base: UInt8, _ verb: Verb, _ rect: GraphiteCore.Rect, _ angles: [UInt8] = []) {
        let code = UInt16(base) + UInt16(verb.rawValue)
        if lastRects[base] == rect, lastRect == rect {
            write(code + 8, angles)
        } else {
            write(code, bytes(rect), angles)
        }
        lastRects[base] = rect
        lastRect = rect
    }

    func rect(_ verb: Verb, _ rect: GraphiteCore.Rect, _ record: PortRef) {
        prepare(verb, record)
        shape(0x30, verb, rect)
    }

    func roundRect(_ verb: Verb, _ rect: GraphiteCore.Rect, _ width: Int16, _ height: Int16, _ record: PortRef) {
        prepare(verb, record)
        let size = GraphiteCore.Point(v: height, h: width)
        if size != ovalSize { write(0x0B, bytes(size)) }
        ovalSize = size
        shape(0x40, verb, rect)
    }

    func oval(_ verb: Verb, _ rect: GraphiteCore.Rect, _ record: PortRef) {
        prepare(verb, record)
        shape(0x50, verb, rect)
    }

    func arc(_ verb: Verb, _ rect: GraphiteCore.Rect, _ start: Int16, _ angle: Int16, _ record: PortRef) {
        prepare(verb, record)
        shape(0x60, verb, rect, words([start, angle]))
    }

    func polygon(_ verb: Verb, _ polygon: Graphite2D.Polygon, _ record: PortRef) {
        prepare(verb, record)
        write(0x70 + UInt16(verb.rawValue), polygon.record)
    }

    func region(_ verb: Verb, _ region: Graphite2D.Region, _ record: PortRef) {
        prepare(verb, record)
        write(0x80 + UInt16(verb.rawValue), region.record)
    }

    func line(from: GraphiteCore.Point, to: GraphiteCore.Point, _ record: PortRef) {
        prepare(record)
        preparePen(record)
        let dh = Int(to.h) - Int(from.h), dv = Int(to.v) - Int(from.v)
        let isShort = Int8(exactly: dh) != nil && Int8(exactly: dv) != nil
        let distance = [UInt8(truncatingIfNeeded: dh), UInt8(truncatingIfNeeded: dv)]
        switch (from == lineEnd, isShort) {
        case (true, true): write(0x23, [distance[0]], [distance[1]])
        case (true, false): write(0x21, bytes(to))
        case (false, true): write(0x22, bytes(from), [distance[0]], [distance[1]])
        case (false, false): write(0x20, bytes(from), bytes(to))
        }
        lineEnd = to
    }

    // MARK: Text, comments and pixels

    func text(_ characters: [UInt8], _ record: PortRef) {
        prepare(record)
        if version == 2, !hasText { write(0x002E, word(4), long(0)) }
        hasText = true
        if record.txFont != font {
            if version == 2, let name = fontNames[record.txFont] {
                let name = Array(name.utf8)
                write(0x002C, word(Int16(3 + name.count)), word(record.txFont), [UInt8(name.count)], name)
            }
            write(0x03, word(record.txFont))
            font = record.txFont
        }
        if record.txFace != face { write(0x04, [record.txFace]) }
        face = record.txFace
        if record.txMode != textMode { write(0x05, word(record.txMode)) }
        textMode = record.txMode
        if record.txSize != textSize { write(0x0D, word(record.txSize)) }
        textSize = record.txSize

        let characters = Array(characters.prefix(255)), count = [UInt8(characters.count)]
        let at = GraphiteCore.Point(record.pnLoc)
        let dh = Int(at.h) - Int(textLocation.h), dv = Int(at.v) - Int(textLocation.v)
        if let across = UInt8(exactly: dh), let down = UInt8(exactly: dv) {
            if down == 0 {
                write(0x29, [across], count, characters)
            } else if across == 0 {
                write(0x2A, [down], count, characters)
            } else {
                write(0x2B, [across], [down], count, characters)
            }
        } else {
            write(0x28, bytes(at), count, characters)
        }
        textLocation = at
    }

    func comment(_ kind: Int16, _ data: [UInt8], _ record: PortRef) {
        if data.isEmpty {
            write(0xA0, word(kind))
        } else {
            write(0xA1, word(kind), word(Int16(data.count)), data)
        }
    }

    /// The pixels CopyBits took: the rows the source rectangle covers, cut to
    /// whole words.
    func bits(_ source: PixelBuffer, _ from: GraphiteCore.Rect, _ to: GraphiteCore.Rect, _ mode: Int16,
              _ mask: Graphite2D.Region?, _ record: PortRef) {
        let bounds = source.bounds, depth = source.format.depth
        let step = max(1, 16 / depth)
        let left = Int(bounds.left) + max(0, Int(from.left) - Int(bounds.left)) / step * step
        let right = min(Int(bounds.right), Int(bounds.left) + (max(0, Int(from.right) - Int(bounds.left)) + step - 1) / step * step)
        let top = max(bounds.top, from.top), bottom = min(bounds.bottom, from.bottom)
        guard right > left, bottom > top else { return }
        let area = GraphiteCore.Rect(top: top, left: Int16(left), bottom: bottom, right: Int16(right))
        let rowBytes = ((right - left) * depth + 15) / 16 * 2
        prepare(record)

        var header: [UInt8] = []
        let isMap = !source.isBitMap
        header += word(Int16(bitPattern: UInt16(rowBytes) | (isMap ? 0x8000 : 0)))
        header += bytes(area)
        if isMap {
            let direct = depth > 8
            header += words([0, direct ? (depth == 16 ? 3 : 4) : 0]) + long(0) + long(72 << 16) + long(72 << 16)
            header += words([direct ? 16 : 0, Int16(depth), direct ? 3 : 1, Int16(depth == 16 ? 5 : (depth == 32 ? 8 : depth))])
            header += long(0) + long(0) + long(0)
            if !direct {
                let colors = (0 ..< 1 << depth).map { source.color(for: UInt32($0)) }
                header += long(Int32(depth)) + words([0, Int16(colors.count - 1)])
                for (index, color) in colors.enumerated() { header += word(Int16(index)) + bytes(color) }
            }
        }

        var rows: [UInt8] = []
        for v in area.top ..< area.bottom {
            rows += row(of: source, v: v, area: area, rowBytes: rowBytes)
        }

        var fields = header + bytes(from) + bytes(to) + word(mode)
        if let mask { fields += mask.record }
        let opcode: UInt16
        switch (depth > 8, rowBytes < 8 && depth <= 8) {
        case (true, _): opcode = 0x9A
        case (false, true): opcode = 0x90
        case (false, false): opcode = 0x98
        }
        write(mask == nil ? opcode : opcode + 1, opcode == 0x9A ? long(0xFF) + fields : fields, rows)
    }

    /// One row as the picture keeps it: as it is when short, else packed after
    /// its packed length.
    private func row(of source: PixelBuffer, v: Int16, area: GraphiteCore.Rect, rowBytes: Int) -> [UInt8] {
        let depth = source.format.depth
        var plain: [UInt8]
        if depth == 32 {
            plain = [UInt8](repeating: 0, count: area.width * 3)
        } else {
            plain = [UInt8](repeating: 0, count: rowBytes)
        }
        for column in 0 ..< area.width {
            let value = source.value(at: GraphiteCore.Point(v: v, h: area.left &+ Int16(column))) ?? 0
            switch depth {
            case 32:
                for plane in 0 ..< 3 { plain[plane * area.width + column] = UInt8(truncatingIfNeeded: value >> (16 - plane * 8)) }
            case 16:
                plain[column * 2] = UInt8(truncatingIfNeeded: value >> 8)
                plain[column * 2 + 1] = UInt8(truncatingIfNeeded: value)
            default:
                let bit = column * depth
                plain[bit / 8] |= UInt8(truncatingIfNeeded: value) << (8 - depth - bit % 8)
            }
        }
        // Rows of 32-bit pixels are planes of components; rowBytes says
        // whether they are packed.
        let packedRowBytes = depth == 32 ? area.width * 4 : rowBytes
        guard packedRowBytes >= 8 else { return depth == 32 ? plain : Array(plain.prefix(rowBytes)) }
        let packed = depth == 16 ? packWords(plain) : PackBits.pack(plain)
        let count = packedRowBytes > 250 ? word(Int16(truncatingIfNeeded: packed.count)) : [UInt8(truncatingIfNeeded: packed.count)]
        return count + packed
    }

    /// PackBits two bytes at a time, as 16-bit pixels are packed.
    private func packWords(_ bytes: [UInt8]) -> [UInt8] {
        let values = stride(from: 0, to: bytes.count - 1, by: 2).map { UInt16(bytes[$0]) << 8 | UInt16(bytes[$0 + 1]) }
        var packed: [UInt8] = []
        var index = 0
        while index < values.count {
            var run = 1
            while index + run < values.count, values[index + run] == values[index], run < 128 { run += 1 }
            if run > 1 {
                packed += [UInt8(truncatingIfNeeded: 1 - run)] + word(Int16(bitPattern: values[index]))
            } else {
                while index + run < values.count, run < 128,
                      index + run + 1 >= values.count || values[index + run] != values[index + run + 1] {
                    run += 1
                }
                packed.append(UInt8(run - 1))
                for value in values[index ..< index + run] { packed += word(Int16(bitPattern: value)) }
            }
            index += run
        }
        return packed
    }
}

// MARK: Calls

/// Starts a picture in the current port and hides its pen; nil if it already
/// records one.
private func open(frame: GraphiteCore.Rect, version: Int?, hRes: Int32?, vRes: Int32?, source: GraphiteCore.Rect) -> CPicHandle? {
    guard let record = currentPort() else { return nil }
    var recordings = Recordings[record.pointer]
    guard recordings.picture == nil else {
        fail()
        return nil
    }
    let handle = Pictures.make(size: 10, frame: frame, data: [])
    let picture = PictureRecording(handle: handle, frame: frame, version: version ?? (record.isColor ? 2 : 1),
                                   origin: GraphiteCore.Rect(record.portRect).topLeft)
    recordings.picture = picture
    Recordings[record.pointer] = recordings
    record.pnVis &-= 1
    picture.begin(hRes: hRes, vRes: vRes, source: source)
    succeed()
    return handle
}

@c @implementation
public func OpenPicture(_ pf: UnsafePointer<CQuickDraw.Rect>?) -> UnsafeMutablePointer<UnsafeMutablePointer<CQuickDraw.Picture>?>? {
    guard let pf else {
        fail()
        return nil
    }
    let frame = GraphiteCore.Rect(pf.pointee)
    return open(frame: frame, version: nil, hRes: nil, vRes: nil, source: frame)
}

/// An extended version 2 picture, whose frame is its source rectangle at 72
/// dots to the inch.
@c @implementation
public func OpenCPicture(_ newheaderp: UnsafeMutablePointer<CQuickDraw.OpenCPicParams>?)
    -> UnsafeMutablePointer<UnsafeMutablePointer<CQuickDraw.Picture>?>? {
    guard let params = newheaderp?.pointee else {
        fail()
        return nil
    }
    let source = GraphiteCore.Rect(params.srcRect)
    let hRes = Int32(truncatingIfNeeded: params.hRes), vRes = Int32(truncatingIfNeeded: params.vRes)
    func scaled(_ value: Int16, _ resolution: Int32) -> Int16 {
        guard resolution > 0 else { return value }
        return Int16(clamping: Int64(value) * (72 << 16) / Int64(resolution))
    }
    let frame = GraphiteCore.Rect(top: scaled(source.top, vRes), left: scaled(source.left, hRes),
                                  bottom: scaled(source.bottom, vRes), right: scaled(source.right, hRes))
    return open(frame: frame, version: 2, hRes: hRes, vRes: vRes, source: source)
}

@c @implementation
public func ClosePicture() {
    guard let record = currentPort() else { return }
    var recordings = Recordings[record.pointer]
    guard let picture = recordings.picture else { return fail() }
    picture.end()
    recordings.picture = nil
    Recordings[record.pointer] = recordings
    record.pnVis &+= 1
    succeed()
}

/// Keeps part of the picture the current port is recording.
@c @implementation
public func StdPutPic(_ sp: UnsafeRawPointer?, _ bc: Int16) {
    guard let record = currentPort(), let sp, bc > 0, let picture = Recordings[record.pointer].picture else { return fail() }
    picture.data += UnsafeRawBufferPointer(start: sp, count: Int(bc))
}

@c @implementation
public func PicComment(_ kind: Int16, _ size: Int16, _ hand: UnsafeMutablePointer<UnsafeMutablePointer<CChar>?>?) {
    guard let record = currentPort() else { return }
    if let proc = record.procs?.commentProc { proc(kind, size, hand) } else { StdComment(kind, size, hand) }
}

@c @implementation
public func KillPicture(_ pic: UnsafeMutablePointer<UnsafeMutablePointer<CQuickDraw.Picture>?>?) {
    guard let pic else { return fail() }
    Pictures.dispose(pic)
    succeed()
}
