// The Picture Utilities: what a picture or a pixel map holds. A survey counts
// the operations, and gathers the colors, comments and fonts in the order they
// come. What is reported is as Mac OS 9.2.2 reported it
// (ReferenceTests/Retro68/PictInfo-macos-9.2.2-ppc.txt).

import CQuickDraw
import GraphiteCore
import Graphite2D

private enum PictInfoError {
    static let version: Int16 = -11000
    static let identifier: Int16 = -11001
    static let data: Int16 = -11005
}

private enum Verbs {
    static let colorTable: Int16 = 1
    static let palette: Int16 = 2
    static let comments: Int16 = 4
    static let fonts: Int16 = 8
    static let suppressBlackAndWhite: Int16 = 16
}

/// The usage the Picture Utilities give a palette's entries.
private let paletteUsage: Int16 = 0x1502

private struct Font {
    let id: Int16
    /// Bit `size` from the top of these 128.
    var sizes: [UInt32] = [0, 0, 0, 0]
    var style: UInt8 = 0
    var name: [UInt8] = []
}

private struct Survey {

    let verb: Int16
    var text = 0, line = 0, rect = 0, roundRect = 0, oval = 0, arc = 0, polygon = 0, region = 0
    var bitMap = 0, pixMap = 0, comment = 0
    var depth = 0
    var resolution = (Fixed(72), Fixed(72))
    var source = GraphiteCore.Rect.zero
    /// The colors in the order they were met, and how often.
    var colors: [Graphite2D.RGBColor] = []
    var uses: [Graphite2D.RGBColor: Int] = [:]
    var comments: [(id: Int16, count: Int16)] = []
    var fonts: [Font] = []
    var fontNames: [Int16: [UInt8]] = [:]

    init(verb: Int16) { self.verb = verb }

    private var wantsColors: Bool { verb & (Verbs.colorTable | Verbs.palette) != 0 }

    private mutating func add(_ color: Graphite2D.RGBColor, _ times: Int = 1) {
        guard wantsColors else { return }
        if verb & Verbs.suppressBlackAndWhite != 0, color == .black || color == .white { return }
        if uses[color] == nil { colors.append(color) }
        uses[color, default: 0] += times
    }

    mutating func add(pixels: PixelBuffer) {
        depth = max(depth, pixels.format.depth)
        if pixels.isBitMap { bitMap += 1 } else { pixMap += 1 }
        guard wantsColors else { return }
        var values: [UInt32] = []
        var counts: [UInt32: Int] = [:]
        let bounds = pixels.bounds
        for v in bounds.top ..< max(bounds.top, bounds.bottom) {
            for h in bounds.left ..< max(bounds.left, bounds.right) {
                guard let value = pixels.value(at: GraphiteCore.Point(v: v, h: h)) else { continue }
                if counts[value] == nil { values.append(value) }
                counts[value, default: 0] += 1
            }
        }
        for value in values { add(pixels.color(for: value), counts[value]!) }
    }

    private mutating func addComment(_ id: Int16) {
        comment += 1
        guard verb & Verbs.comments != 0 else { return }
        if let index = comments.firstIndex(where: { $0.id == id }) {
            comments[index].count &+= 1
        } else {
            comments.append((id, 1))
        }
    }

    private mutating func addText(font: Int16, face: UInt8, size: Int16) {
        text += 1
        guard verb & Verbs.fonts != 0 else { return }
        let index = fonts.firstIndex { $0.id == font } ?? fonts.count
        if index == fonts.count { fonts.append(Font(id: font)) }
        let points = Int(size == 0 ? 12 : size)
        if points > 0, points < 128 { fonts[index].sizes[points / 32] |= 0x8000_0000 >> (points % 32) }
        fonts[index].style |= face
        fonts[index].name = fontNames[font] ?? []
    }

    private mutating func add(_ shape: PictureShape) {
        switch shape {
        case .rect: rect += 1
        case .roundRect: roundRect += 1
        case .oval: oval += 1
        case .arc: arc += 1
        case .polygon: polygon += 1
        case .region: region += 1
        }
    }

    mutating func add(_ picture: UnsafeMutablePointer<CQuickDraw.Picture>) throws(MacError) {
        let frame = GraphiteCore.Rect(picture.pointee.picFrame)
        var cursor = UnsafeRawPointer(picture) + 10
        var stream = try PictureStream(frame: frame) { count in
            defer { cursor += count }
            return Array(UnsafeRawBufferPointer(start: cursor, count: count))
        }
        var font: Int16 = 0, face: UInt8 = 0, size: Int16 = 0
        while let operation = try stream.next() {
            switch operation {
            case .foreColor(let color), .backColor(let color): add(color)
            case .textFont(let new): font = new
            case .textFace(let new): face = new
            case .textSize(let new): size = new
            case .fontName(let id, let name): fontNames[id] = name.bytes
            case .text: addText(font: font, face: face, size: size)
            case .line: line += 1
            case .shape(_, let shape): add(shape)
            case .pixels(let pixels, _, _, _, _): add(pixels: pixels)
            case .comment(let kind, _): addComment(kind)
            default: break
            }
        }
        source = frame
        if let header = stream.header, header.isExtended {
            resolution = (header.hRes, header.vRes)
            source = header.sourceRect ?? frame
        }
    }

    mutating func add(_ map: PixMapHandle) -> Bool {
        guard let record = map.pointee, let pixels = pixels(ofMap: record) else { return false }
        add(pixels: pixels)
        resolution = (Fixed(rawValue: Int32(truncatingIfNeeded: record.pointee.hRes)),
                      Fixed(rawValue: Int32(truncatingIfNeeded: record.pointee.vRes)))
        source = pixels.bounds
        return true
    }

    /// Writes the report, with `requested` colors at most. Colors past that
    /// many are left out, the least used first.
    func report(into info: UnsafeMutablePointer<CQuickDraw.PictInfo>, requested: Int16) {
        var record = CQuickDraw.PictInfo()
        record.uniqueColors = Int32(colors.count)
        record.hRes = .init(truncatingIfNeeded: resolution.0.rawValue)
        record.vRes = .init(truncatingIfNeeded: resolution.1.rawValue)
        record.depth = Int16(depth)
        record.sourceRect = source.c
        record.textCount = Int32(text)
        record.lineCount = Int32(line)
        record.rectCount = Int32(rect)
        record.rRectCount = Int32(roundRect)
        record.ovalCount = Int32(oval)
        record.arcCount = Int32(arc)
        record.polyCount = Int32(polygon)
        record.regionCount = Int32(region)
        record.bitMapCount = Int32(bitMap)
        record.pixMapCount = Int32(pixMap)
        record.commentCount = Int32(comment)

        let count = max(0, min(256, Int(requested)))
        var chosen = colors
        if chosen.count > count {
            let kept = Set(colors.enumerated().sorted { (uses[$0.element]!, $1.offset) > (uses[$1.element]!, $0.offset) }
                .prefix(count).map(\.element))
            chosen = colors.filter(kept.contains)
        }
        if verb & Verbs.colorTable != 0, count > 0 {
            let padded = chosen + Array(repeating: .black, count: count - chosen.count)
            let table = newTable(padded, flags: 0, seed: ColorSeeds.next())
            for index in 0 ..< count { entries(table.pointee!)[index].value = Int16(index) }
            record.theColorTable = table
        }
        if verb & Verbs.palette != 0 {
            record.thePalette = NewPalette(Int16(chosen.count), nil, paletteUsage, 0)
            for (index, color) in chosen.enumerated() {
                func rounded(_ component: UInt16) -> UInt16 { (component & 0xFF00) | (component >> 8) }
                var entry = CQuickDraw.RGBColor(red: rounded(color.red), green: rounded(color.green), blue: rounded(color.blue))
                SetEntryColor(record.thePalette, Int16(index), &entry)
            }
        }

        if !comments.isEmpty {
            record.uniqueComments = Int32(comments.count)
            let block = UnsafeMutablePointer<CQuickDraw.CommentSpec>.allocate(capacity: comments.count)
            for (index, spec) in comments.enumerated() {
                block[index] = CQuickDraw.CommentSpec(count: spec.count, ID: spec.id)
            }
            let handle = UnsafeMutablePointer<UnsafeMutablePointer<CQuickDraw.CommentSpec>?>.allocate(capacity: 1)
            handle.initialize(to: block)
            record.commentHandle = handle
        }

        if !fonts.isEmpty {
            record.uniqueFonts = Int32(fonts.count)
            var names: [UInt8] = []
            let block = UnsafeMutablePointer<CQuickDraw.FontSpec>.allocate(capacity: fonts.count)
            for (index, font) in fonts.enumerated() {
                var spec = CQuickDraw.FontSpec()
                spec.pictFontID = font.id
                spec.sysFontID = font.id
                spec.size = (Int32(bitPattern: font.sizes[0]), Int32(bitPattern: font.sizes[1]),
                             Int32(bitPattern: font.sizes[2]), Int32(bitPattern: font.sizes[3]))
                spec.style = Int16(font.style)
                spec.nameOffset = Int32(names.count)
                block[index] = spec
                names.append(UInt8(truncatingIfNeeded: font.name.count))
                names += font.name
            }
            let handle = UnsafeMutablePointer<UnsafeMutablePointer<CQuickDraw.FontSpec>?>.allocate(capacity: 1)
            handle.initialize(to: block)
            record.fontHandle = handle
            // Mac OS 9.2.2 gave the names 256 bytes.
            names += Array(repeating: 0, count: max(0, 256 - names.count))
            record.fontNamesHandle = newByteHandle(names)
        }
        info.pointee = record
    }
}

/// The surveys NewPictInfo started.
private enum Surveys {
    nonisolated(unsafe) static var open: [Int32: (survey: Survey, requested: Int16)] = [:]
    nonisolated(unsafe) static var last: Int32 = 0
}

private func result(_ code: Int16) -> Int16 {
    if code == 0 { succeed() } else { fail(code) }
    return code
}

private func record(_ picture: CPicHandle?, into survey: inout Survey) -> Int16 {
    guard let block = picture?.pointee else { return QuickDrawError.parameter }
    do throws(MacError) {
        var counted = survey
        try counted.add(block)
        survey = counted
        return 0
    } catch {
        return PictInfoError.data
    }
}

@c @implementation
public func GetPictInfo(_ p0: UnsafeMutablePointer<UnsafeMutablePointer<CQuickDraw.Picture>?>?,
                        _ p1: UnsafeMutablePointer<CQuickDraw.PictInfo>?, _ p2: Int16, _ p3: Int16, _ p4: Int16, _ p5: Int16) -> Int16 {
    guard p5 == 0 else { return result(PictInfoError.version) }
    guard let p1 else { return result(QuickDrawError.parameter) }
    var survey = Survey(verb: p2)
    let code = record(p0, into: &survey)
    if code == 0 { survey.report(into: p1, requested: p3) }
    return result(code)
}

@c @implementation
public func GetPixMapInfo(_ p0: PixMapHandle?, _ p1: UnsafeMutablePointer<CQuickDraw.PictInfo>?, _ p2: Int16, _ p3: Int16,
                          _ p4: Int16, _ p5: Int16) -> Int16 {
    guard p5 == 0 else { return result(PictInfoError.version) }
    guard let p0, let p1 else { return result(QuickDrawError.parameter) }
    var survey = Survey(verb: p2)
    guard survey.add(p0) else { return result(QuickDrawError.parameter) }
    survey.report(into: p1, requested: p3)
    return result(0)
}

@c @implementation
public func NewPictInfo(_ p0: UnsafeMutablePointer<Int32>?, _ p1: Int16, _ p2: Int16, _ p3: Int16, _ p4: Int16) -> Int16 {
    guard p4 == 0 else { return result(PictInfoError.version) }
    guard let p0 else { return result(QuickDrawError.parameter) }
    Surveys.last &+= 1
    Surveys.open[Surveys.last] = (Survey(verb: p1), p2)
    p0.pointee = Surveys.last
    return result(0)
}

@c @implementation
public func RecordPictInfo(_ p0: Int32, _ p1: UnsafeMutablePointer<UnsafeMutablePointer<CQuickDraw.Picture>?>?) -> Int16 {
    guard var open = Surveys.open[p0] else { return result(PictInfoError.identifier) }
    let code = record(p1, into: &open.survey)
    Surveys.open[p0] = open
    return result(code)
}

@c @implementation
public func RecordPixMapInfo(_ p0: Int32, _ p1: PixMapHandle?) -> Int16 {
    guard var open = Surveys.open[p0] else { return result(PictInfoError.identifier) }
    guard let p1, open.survey.add(p1) else { return result(QuickDrawError.parameter) }
    Surveys.open[p0] = open
    return result(0)
}

@c @implementation
public func RetrievePictInfo(_ p0: Int32, _ p1: UnsafeMutablePointer<CQuickDraw.PictInfo>?, _ p2: Int16) -> Int16 {
    guard let open = Surveys.open[p0] else { return result(PictInfoError.identifier) }
    guard let p1 else { return result(QuickDrawError.parameter) }
    open.survey.report(into: p1, requested: p2)
    return result(0)
}

@c @implementation
public func DisposePictInfo(_ p0: Int32) -> Int16 {
    guard Surveys.open.removeValue(forKey: p0) != nil else { return result(PictInfoError.identifier) }
    return result(0)
}
