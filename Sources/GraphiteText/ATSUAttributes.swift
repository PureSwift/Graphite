// ATSUI's attributes: the tagged values a style, a layout and a line hold
// (ATSUSetAttributes, ATSUSetLayoutControls, ATSUSetLineControls). A value is
// the bytes its caller gave, in the caller's byte order; what a tag's value
// is, how big, and what it is before it is set, are Mac OS X 10.5.8's
// (ReferenceTests/Carbon/ATSUI-macos-10.5.8-ppc.txt).

import GraphiteCore

/// An ATSUI result code.
public struct ATSUError: Error, Hashable, Sendable {

    public var status: Int32

    public init(status: Int32) {
        self.status = status
    }

    /// paramErr: a style or layout that is none, or nothing to do.
    public static var parameter: ATSUError { ATSUError(status: -50) }
    /// kATSUInvalidTextLayoutErr: also a layout with no text yet.
    public static var invalidTextLayout: ATSUError { ATSUError(status: -8790) }
    /// kATSUInvalidStyleErr.
    public static var invalidStyle: ATSUError { ATSUError(status: -8791) }
    /// kATSUInvalidTextRangeErr: characters outside the layout's text.
    public static var invalidTextRange: ATSUError { ATSUError(status: -8792) }
    /// kATSUInvalidFontErr.
    public static var invalidFont: ATSUError { ATSUError(status: -8796) }
    /// kATSUInvalidAttributeValueErr: no value given for a tag.
    public static var invalidAttributeValue: ATSUError { ATSUError(status: -8797) }
    /// kATSUInvalidAttributeSizeErr.
    public static var invalidAttributeSize: ATSUError { ATSUError(status: -8798) }
    /// kATSUInvalidAttributeTagErr: a tag that isn't one of ATSUI's for the
    /// object. Mac OS X 10.5 takes none of a program's own.
    public static var invalidAttributeTag: ATSUError { ATSUError(status: -8799) }
    /// kATSUNotSetErr: the value given back is the default.
    public static var notSet: ATSUError { ATSUError(status: -8801) }
}

/// How the program that reads the values lays out its data.
public struct ATSUValueFormat: Hashable, Sendable {

    /// The size of a pointer: a CGColorRef, a CGContextRef, a fallbacks
    /// object.
    public var pointerSize: Int
    /// The size of a CGFloat, in a font matrix or a shadow's offset.
    public var floatSize: Int
    public var bigEndian: Bool

    public init(pointerSize: Int, floatSize: Int, bigEndian: Bool) {
        self.pointerSize = pointerSize
        self.floatSize = floatSize
        self.bigEndian = bigEndian
    }

    /// A PowerPC program's.
    public static var classic: ATSUValueFormat { ATSUValueFormat(pointerSize: 4, floatSize: 4, bigEndian: true) }

    /// The running program's.
    public static var native: ATSUValueFormat {
        ATSUValueFormat(pointerSize: MemoryLayout<Int>.size, floatSize: MemoryLayout<Int>.size, bigEndian: 1.bigEndian == 1)
    }

    func bytes<Value: FixedWidthInteger>(_ value: Value) -> [UInt8] {
        withUnsafeBytes(of: bigEndian ? value.bigEndian : value.littleEndian) { Array($0) }
    }

    func bytes(float value: Double, size: Int) -> [UInt8] {
        size == 8 ? bytes(value.bitPattern) : bytes(Float(value).bitPattern)
    }
}

/// What a tag's value is, and what it is before it is set.
public enum ATSUValueKind: Hashable, Sendable {
    case boolean(Bool)
    case int16(Int16)
    case uint16(UInt16)
    case int32(Int32)
    case uint32(UInt32)
    /// The style's font: the system's, until set.
    case font
    /// An RGBColor.
    case color(red: UInt16, green: UInt16, blue: UInt16)
    /// Floats: an ATSURGBAlphaColor.
    case floats([Float])
    /// CGFloats: a CGAffineTransform, a CGSize.
    case graphicsFloats([Double])
    /// A pointer, nil until set.
    case pointer
    /// Bytes of a fixed size, and pointers after them; zero until set.
    case record(bytes: Int, pointers: Int)

    public func size(in format: ATSUValueFormat) -> Int {
        switch self {
        case .boolean: 1
        case .int16, .uint16: 2
        case .int32, .uint32, .font: 4
        case .color: 6
        case .floats(let values): values.count * 4
        case .graphicsFloats(let values): values.count * format.floatSize
        case .pointer: format.pointerSize
        case .record(let bytes, let pointers): bytes + pointers * format.pointerSize
        }
    }

    public func defaultBytes(in format: ATSUValueFormat, font: UInt32 = 0) -> [UInt8] {
        switch self {
        case .boolean(let value): [value ? 1 : 0]
        case .int16(let value): format.bytes(value)
        case .uint16(let value): format.bytes(value)
        case .int32(let value): format.bytes(value)
        case .uint32(let value): format.bytes(value)
        case .font: format.bytes(font)
        case .color(let red, let green, let blue): format.bytes(red) + format.bytes(green) + format.bytes(blue)
        case .floats(let values): values.flatMap { format.bytes($0.bitPattern) }
        case .graphicsFloats(let values): values.flatMap { format.bytes(float: $0, size: format.floatSize) }
        case .pointer, .record: [UInt8](repeating: 0, count: size(in: format))
        }
    }
}

/// Tags and their values, as an object holds them.
public struct ATSUAttributes: Hashable, Sendable {

    /// The values set, by tag.
    public private(set) var values: [UInt32: [UInt8]] = [:]

    public init() {}

    public var isEmpty: Bool { values.isEmpty }

    /// The tags set and their values' sizes, in the tags' order, as
    /// ATSUGetAllAttributes lists them.
    public var all: [(tag: UInt32, size: Int)] {
        values.keys.sorted().map { ($0, values[$0]!.count) }
    }

    public subscript(tag: UInt32) -> [UInt8]? { values[tag] }

    /// Sets a tag's value: the tag must be one of `kinds`, and the value
    /// the size its kind has.
    public mutating func set(_ tag: UInt32, to bytes: [UInt8], kinds: [UInt32: ATSUValueKind], format: ATSUValueFormat) throws(ATSUError) {
        guard let kind = kinds[tag] else { throw .invalidAttributeTag }
        guard bytes.count == kind.size(in: format) else { throw .invalidAttributeSize }
        values[tag] = bytes
    }

    /// Clears tags. One that isn't set is no error; one that isn't ATSUI's
    /// is, and nothing is cleared.
    public mutating func clear(_ tags: [UInt32], kinds: [UInt32: ATSUValueKind]) throws(ATSUError) {
        guard tags.allSatisfy({ kinds[$0] != nil }) else { throw .invalidAttributeTag }
        for tag in tags { values[tag] = nil }
    }

    public mutating func clearAll() {
        values = [:]
    }

    /// ATSUOverwriteAttributes: every value the other has set.
    public mutating func overwrite(with other: ATSUAttributes) {
        values.merge(other.values) { $1 }
    }

    /// ATSUUnderwriteAttributes: the other's values for tags not set here.
    public mutating func underwrite(with other: ATSUAttributes) {
        values.merge(other.values) { mine, _ in mine }
    }

    /// Reads a tag's value into a buffer of `capacity` bytes (none, to ask
    /// the size). A tag that isn't set answers kATSUNotSetErr with
    /// `inherited`, or else its default. A buffer too small for a value
    /// that isn't set still learns the size; `strict` makes that the size
    /// error a layout answers.
    public func read(_ tag: UInt32, kinds: [UInt32: ATSUValueKind], capacity: Int?, format: ATSUValueFormat, inherited: [UInt8]? = nil, font: UInt32 = 0, strict: Bool = false) -> ATSUReading {
        guard let kind = kinds[tag] else { return ATSUReading(status: ATSUError.invalidAttributeTag.status) }
        let size = kind.size(in: format)
        let fits = capacity.map { $0 >= size } ?? false
        if let bytes = values[tag] {
            guard capacity != nil else { return ATSUReading(status: 0, size: size) }
            guard fits else { return ATSUReading(status: ATSUError.invalidAttributeSize.status, size: size) }
            return ATSUReading(status: 0, size: size, bytes: bytes)
        }
        if strict, capacity != nil, !fits { return ATSUReading(status: ATSUError.invalidAttributeSize.status, size: size) }
        return ATSUReading(status: ATSUError.notSet.status, size: size, bytes: fits ? inherited ?? kind.defaultBytes(in: format, font: font) : nil)
    }

    /// The tags set in both to the same value.
    public func intersection(_ other: ATSUAttributes) -> ATSUAttributes {
        var common = ATSUAttributes()
        common.values = values.filter { other.values[$0.key] == $0.value }
        return common
    }

    /// Whether every value set here is set the same in the other.
    public func isSubset(of other: ATSUAttributes) -> Bool {
        values.allSatisfy { other.values[$0.key] == $0.value }
    }
}

/// What reading a tag's value answers: the status (0, kATSUNotSetErr with
/// the default, or an error), the value's size where the tag is known, and
/// the bytes to copy out, if any.
public struct ATSUReading: Hashable, Sendable {
    public var status: Int32
    public var size: Int?
    public var bytes: [UInt8]?

    public init(status: Int32, size: Int? = nil, bytes: [UInt8]? = nil) {
        self.status = status
        self.size = size
        self.bytes = bytes
    }
}
