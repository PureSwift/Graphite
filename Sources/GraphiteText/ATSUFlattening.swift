// Styles as bytes, as Mac OS X 10.5.8 writes them
// (ReferenceTests/Carbon/ATSUI2-macos-10.5.8-ppc.txt): style runs and their
// styles in the 'ustl' stream ATSUFlattenStyleRunsToStream writes, and a
// style alone in the handle ATSUCopyToHandle fills. Both are big-endian
// whatever the program's byte order, and name a font by its full name, as
// the font's number is this system's alone. Attributes whose values hold
// pointers (CGColorRefs, font fallbacks) are left out.

import GraphiteCore

extension ATSUError {

    /// What 10.5 answers for a stream of a format other than 'ustl'.
    public static var unsupportedStreamFormat: ATSUError { ATSUError(status: -8901) }
    /// For a stream or handle cut short or malformed.
    public static var badStreamData: ATSUError { ATSUError(status: -8902) }
    /// For a buffer too small for the stream.
    public static var streamBufferTooSmall: ATSUError { ATSUError(status: -8903) }
    /// For a name the font hasn't (ATSUFindFontName, ATSUGetIndFontName).
    public static var noFontName: ATSUError { ATSUError(status: -8905) }
    /// kATSULineBreakInWord: a line that breaks inside a word.
    public static var lineBreakInWord: ATSUError { ATSUError(status: -8808) }
    /// For a glyph info buffer too small (ATSUGetGlyphInfo).
    public static var bufferTooSmall: ATSUError { ATSUError(status: -210) }
}

extension ATSUValueKind {

    /// A value's bytes in another format: nil for one holding pointers,
    /// which mean nothing elsewhere.
    public func convert(_ bytes: [UInt8], from source: ATSUValueFormat, to target: ATSUValueFormat) -> [UInt8]? {
        func swapped(_ width: Int) -> [UInt8] {
            guard source.bigEndian != target.bigEndian, width > 1 else { return bytes }
            return stride(from: 0, to: bytes.count, by: width).flatMap { bytes[$0 ..< min($0 + width, bytes.count)].reversed() }
        }
        switch self {
        case .boolean: return bytes
        case .int16, .uint16, .color: return swapped(2)
        case .int32, .uint32, .font, .floats: return swapped(4)
        case .graphicsFloats:
            let width = source.floatSize
            return stride(from: 0, to: bytes.count - width + 1, by: width).flatMap { at -> [UInt8] in
                var raw = UInt64(0)
                for index in 0 ..< width {
                    let byte = bytes[at + (source.bigEndian ? index : width - 1 - index)]
                    raw = raw << 8 | UInt64(byte)
                }
                let value = width == 8 ? Double(bitPattern: raw) : Double(Float(bitPattern: UInt32(truncatingIfNeeded: raw)))
                return target.bytes(float: value, size: target.floatSize)
            }
        case .pointer: return nil
        case .record(_, let pointers): return pointers == 0 ? bytes : nil
        }
    }
}

/// Big-endian fields written and read.
private struct StreamWriter {
    var bytes: [UInt8] = []
    mutating func u16(_ value: UInt16) { bytes += [UInt8(value >> 8), UInt8(value & 0xFF)] }
    mutating func u32(_ value: UInt32) { bytes += [UInt8(value >> 24), UInt8(value >> 16 & 0xFF), UInt8(value >> 8 & 0xFF), UInt8(value & 0xFF)] }
    mutating func pad() { while bytes.count % 4 != 0 { bytes.append(0) } }
}

private struct StreamReader {
    let bytes: SfntBytes
    var at: Int
    init(_ bytes: [UInt8], at: Int = 0) {
        self.bytes = SfntBytes(bytes: bytes)
        self.at = at
    }
    mutating func u16() throws(ATSUError) -> UInt16 {
        guard let value = bytes.u16(at) else { throw .badStreamData }
        at += 2
        return value
    }
    mutating func u32() throws(ATSUError) -> UInt32 {
        guard let value = bytes.u32(at) else { throw .badStreamData }
        at += 4
        return value
    }
    mutating func take(_ count: Int) throws(ATSUError) -> [UInt8] {
        guard count >= 0, at + count <= bytes.bytes.count else { throw .badStreamData }
        defer { at += count }
        return Array(bytes.bytes[at ..< at + count])
    }
}

/// A font's full name, Macintosh platform, as a stream names it.
public struct ATSUFlattenedFontName: Hashable, Sendable {
    public var code: UInt32 = 4
    public var platform: UInt32 = 1
    public var script: UInt32 = 0
    public var language: UInt32 = 0
    public var name: [UInt8]

    public init(name: [UInt8]) {
        self.name = name
    }
}

public enum ATSUStyledText {

    /// kATSUDataStreamUnicodeStyledText.
    public static var format: UInt32 { 0x7573_746C }

    public struct Run: Hashable, Sendable {
        public var length: UInt32
        /// The index of its style.
        public var style: UInt32

        public init(length: UInt32, style: UInt32) {
            self.length = length
            self.style = style
        }
    }

    /// A style's attributes as a stream or handle holds them, in order of
    /// tag: the font's full name for the font, the others big-endian.
    fileprivate static func attributes(of style: ATSUStyle, format: ATSUValueFormat,
                                       fontName: (UInt32) -> [UInt8]?) -> [(tag: UInt32, value: [UInt8]?, font: [UInt8]?)] {
        style.attributes.all.compactMap { tag, _ in
            guard let bytes = style.attributes[tag], let kind = ATSUStyle.kinds[tag] else { return nil }
            if tag == ATSUStyle.Tag.font {
                let raw = SfntBytes(bytes: format.bigEndian ? bytes : bytes.reversed()).u32(0) ?? 0
                return fontName(raw).map { (tag, nil, $0) }
            }
            return kind.convert(bytes, from: format, to: .classic).map { (tag, $0, nil) }
        }
    }

    fileprivate static func features(_ style: ATSUStyle, into writer: inout StreamWriter) {
        for feature in style.features {
            writer.u16(feature.type)
            writer.u16(feature.selector)
        }
        for (axis, value) in style.allVariations {
            writer.u32(axis)
            writer.u32(UInt32(bitPattern: value))
        }
    }

    /// One style of a stream: its size, how many attributes, features and
    /// variations, then each attribute's tag, size and value padded to 4
    /// bytes.
    private static func flatten(_ style: ATSUStyle, format: ATSUValueFormat, fontName: (UInt32) -> [UInt8]?) -> [UInt8] {
        let attributes = attributes(of: style, format: format, fontName: fontName)
        var body = StreamWriter()
        for attribute in attributes {
            body.u32(attribute.tag)
            if let name = attribute.font {
                var block = StreamWriter()
                block.u32(1)
                for field in [ATSUFlattenedFontName(name: name)].flatMap({ [$0.code, $0.platform, $0.script, $0.language] }) { block.u32(field) }
                block.u32(UInt32(name.count))
                block.bytes += name
                block.pad()
                body.u32(UInt32(block.bytes.count + 8))
                body.u32(0x6E61_6D64)                       // 'namd'
                body.u32(UInt32(block.bytes.count))
                body.bytes += block.bytes
            } else if let value = attribute.value {
                body.u32(UInt32(value.count))
                body.bytes += value
                body.pad()
            }
        }
        features(style, into: &body)
        var header = StreamWriter()
        header.u32(UInt32(16 + body.bytes.count))
        header.u32(UInt32(attributes.count))
        header.u32(UInt32(style.features.count))
        header.u32(UInt32(style.variations.count))
        return header.bytes + body.bytes
    }

    /// ATSUFlattenStyleRunsToStream: a header (the version, 2; the size; 0;
    /// where the runs are; where the styles are), the runs (a count, then
    /// each one's length and style index), then the styles (a count, then
    /// each). `fontName` gives a font's full name; a font with none is left
    /// out.
    public static func flatten(runs: [Run], styles: [ATSUStyle], format: ATSUValueFormat, fontName: (UInt32) -> [UInt8]?) -> [UInt8] {
        var runBytes = StreamWriter()
        runBytes.u32(UInt32(runs.count))
        for run in runs {
            runBytes.u32(run.length)
            runBytes.u32(run.style)
        }
        var styleBytes = StreamWriter()
        styleBytes.u32(UInt32(styles.count))
        for style in styles { styleBytes.bytes += flatten(style, format: format, fontName: fontName) }
        var header = StreamWriter()
        header.u32(2)
        header.u32(UInt32(20 + runBytes.bytes.count + styleBytes.bytes.count))
        header.u32(0)
        header.u32(20)
        header.u32(UInt32(20 + runBytes.bytes.count))
        return header.bytes + runBytes.bytes + styleBytes.bytes
    }

    /// The features and variations after a style's attributes.
    fileprivate static func readExtras(_ reader: inout StreamReader, features: Int, variations: Int, into style: inout ATSUStyle) throws(ATSUError) {
        var settings: [ATSUStyle.Feature] = []
        for _ in 0 ..< features {
            let type = try reader.u16()
            settings.append(ATSUStyle.Feature(type: type, selector: try reader.u16()))
        }
        style.setFeatures(settings)
        for _ in 0 ..< variations {
            let axis = try reader.u32()
            style.setVariation(axis: axis, to: Int32(bitPattern: try reader.u32()))
        }
    }

    /// ATSUUnflattenStyleRunsFromStream: the runs and styles of a stream, in
    /// the program's format; `font` finds a font by the name a stream gives
    /// it (a font it finds none for is left unset).
    public static func unflatten(_ bytes: [UInt8], format: ATSUValueFormat,
                                 font: (ATSUFlattenedFontName) -> UInt32?) throws(ATSUError) -> (runs: [Run], styles: [ATSUStyle]) {
        var header = StreamReader(bytes)
        guard try header.u32() == 2 else { throw .badStreamData }
        let size = Int(try header.u32())
        _ = try header.u32()
        let runAt = Int(try header.u32()), styleAt = Int(try header.u32())
        guard size <= bytes.count else { throw .badStreamData }
        let bytes = Array(bytes.prefix(size))
        var reader = StreamReader(bytes, at: runAt)
        var runs: [Run] = []
        for _ in 0 ..< Int(try reader.u32()) {
            let length = try reader.u32()
            runs.append(Run(length: length, style: try reader.u32()))
        }
        reader = StreamReader(bytes, at: styleAt)
        var styles: [ATSUStyle] = []
        for _ in 0 ..< Int(try reader.u32()) {
            let start = reader.at
            let styleSize = Int(try reader.u32())
            let attributes = Int(try reader.u32()), features = Int(try reader.u32()), variations = Int(try reader.u32())
            var style = ATSUStyle()
            for _ in 0 ..< attributes {
                let tag = try reader.u32(), length = Int(try reader.u32())
                let value = try reader.take(length)
                reader.at += (4 - length % 4) % 4
                if tag == ATSUStyle.Tag.font {
                    var block = StreamReader(value)
                    guard try block.u32() == 0x6E61_6D64 else { throw .badStreamData }
                    _ = try block.u32()
                    _ = try block.u32()
                    var name = ATSUFlattenedFontName(name: [])
                    name.code = try block.u32()
                    name.platform = try block.u32()
                    name.script = try block.u32()
                    name.language = try block.u32()
                    name.name = try block.take(Int(try block.u32()))
                    if let found = font(name) { try? style.set(tag, to: format.bytes(found), format: format) }
                } else if let kind = ATSUStyle.kinds[tag], let converted = kind.convert(value, from: .classic, to: format) {
                    try? style.set(tag, to: converted, format: format)
                }
            }
            try readExtras(&reader, features: features, variations: variations, into: &style)
            guard reader.at <= start + styleSize else { throw .badStreamData }
            reader.at = start + styleSize
            styles.append(style)
        }
        return (runs, styles)
    }
}

extension ATSUStyle {

    /// ATSUCopyToHandle: a header (the version, 1; the size; how many
    /// attributes, features and variations), then each attribute's tag,
    /// size and value, unpadded: the font as four bytes of 8, its full
    /// name's length (16 bits), the name and two bytes of 0.
    public func handleBytes(format: ATSUValueFormat, fontName: (UInt32) -> [UInt8]?) -> [UInt8] {
        let attributes = ATSUStyledText.attributes(of: self, format: format, fontName: fontName)
        var body = StreamWriter()
        for attribute in attributes {
            body.u32(attribute.tag)
            if let name = attribute.font {
                body.u32(UInt32(name.count + 8))
                body.bytes += [8, 8, 8, 8]
                body.u16(UInt16(name.count))
                body.bytes += name + [0, 0]
            } else if let value = attribute.value {
                body.u32(UInt32(value.count))
                body.bytes += value
            }
        }
        ATSUStyledText.features(self, into: &body)
        var header = StreamWriter()
        header.u32(1)
        header.u32(UInt32(20 + body.bytes.count))
        header.u32(UInt32(attributes.count))
        header.u32(UInt32(features.count))
        header.u32(UInt32(variations.count))
        return header.bytes + body.bytes
    }

    /// ATSUPasteFromHandle: the style a handle holds becomes this one.
    public mutating func paste(handle bytes: [UInt8], format: ATSUValueFormat, font: (ATSUFlattenedFontName) -> UInt32?) throws(ATSUError) {
        var reader = StreamReader(bytes)
        guard try reader.u32() == 1 else { throw .badStreamData }
        guard Int(try reader.u32()) <= bytes.count else { throw .badStreamData }
        let attributes = Int(try reader.u32()), features = Int(try reader.u32()), variations = Int(try reader.u32())
        var style = ATSUStyle()
        for _ in 0 ..< attributes {
            let tag = try reader.u32(), length = Int(try reader.u32())
            let value = try reader.take(length)
            if tag == Tag.font {
                var block = StreamReader(value, at: 4)
                let count = Int(try block.u16())
                if let found = font(ATSUFlattenedFontName(name: try block.take(count))) { try? style.set(tag, to: format.bytes(found), format: format) }
            } else if let kind = Self.kinds[tag], let converted = kind.convert(value, from: .classic, to: format) {
                try? style.set(tag, to: converted, format: format)
            }
        }
        try ATSUStyledText.readExtras(&reader, features: features, variations: variations, into: &style)
        style.refCon = refCon
        self = style
    }
}
