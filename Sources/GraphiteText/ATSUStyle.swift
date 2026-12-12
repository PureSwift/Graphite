// An ATSUStyle: attributes, font features and font variations, and a
// reference constant, as Mac OS X 10.5.8 keeps them
// (ReferenceTests/Carbon/ATSUI-macos-10.5.8-ppc.txt).

import GraphiteCore

public struct ATSUStyle: Sendable {

    public var attributes = ATSUAttributes()

    /// Feature settings, in order of type and then selector, each once.
    public private(set) var features: [Feature] = []

    /// Variation values by axis.
    public private(set) var variations: [UInt32: Int32] = [:]

    /// ATSUSetStyleRefCon. Not part of what a style is: it isn't copied,
    /// compared or cleared.
    public var refCon: UInt = 0

    public init() {}

    public struct Feature: Hashable, Comparable, Sendable {
        public var type: UInt16
        public var selector: UInt16

        public init(type: UInt16, selector: UInt16) {
            self.type = type
            self.selector = selector
        }

        public static func < (left: Feature, right: Feature) -> Bool {
            (left.type, left.selector) < (right.type, right.selector)
        }
    }

    // MARK: Tags

    public enum Tag {
        public static let boldface: UInt32 = 256
        public static let italic: UInt32 = 257
        public static let underline: UInt32 = 258
        public static let condensed: UInt32 = 259
        public static let extended: UInt32 = 260
        public static let font: UInt32 = 261
        public static let size: UInt32 = 262
        public static let color: UInt32 = 263
        public static let imposeWidth: UInt32 = 266
        public static let beforeWithStreamShift: UInt32 = 267
        public static let afterWithStreamShift: UInt32 = 268
        public static let tracking: UInt32 = 270
        public static let ascent: UInt32 = 284
        public static let descent: UInt32 = 285
        public static let leading: UInt32 = 286
        public static let rgbAlphaColor: UInt32 = 288
        public static let fontMatrix: UInt32 = 289
        public static let strikeThrough: UInt32 = 292
    }

    /// A style's tags, 256 to 298, and each one's value before it is set.
    public static let kinds: [UInt32: ATSUValueKind] = [
        256: .boolean(false), 257: .boolean(false), 258: .boolean(false), 259: .boolean(false), 260: .boolean(false),
        261: .font,
        262: .int32(13 << 16),                          // 13 points
        263: .color(red: 0, green: 0, blue: 0),
        264: .int16(-128),                              // kTextRegionDontCare
        265: .uint16(0),
        266: .int32(0x7FFF_FFFF),                       // no width imposed
        267: .int32(0), 268: .int32(0), 269: .int32(0),
        270: .int32(Int32.min),                         // kATSNoTracking
        271: .int32(0), 272: .int32(0), 273: .int32(0),
        274: .uint32(0),
        275: .record(bytes: 80, pointers: 0),           // ATSJustPriorityWidthDeltaOverrides
        276: .boolean(false), 277: .boolean(false), 278: .boolean(false), 279: .boolean(false), 280: .boolean(false), 281: .boolean(false),
        282: .pointer,
        283: .uint32(0),
        284: .int32(13 << 16), 285: .int32(4 << 16), 286: .int32(0),
        287: .uint32(0),
        288: .floats([0, 0, 0, 1]),
        289: .graphicsFloats([1, 0, 0, 1, 0, 0]),
        290: .uint16(1),
        291: .pointer,
        292: .boolean(false),
        293: .uint16(1),
        294: .pointer,
        295: .boolean(false),
        296: .floats([0]),
        297: .graphicsFloats([3, -3]),
        298: .pointer,
    ]

    // MARK: Attributes

    /// ATSUSetAttributes for one tag.
    public mutating func set(_ tag: UInt32, to bytes: [UInt8], format: ATSUValueFormat) throws(ATSUError) {
        try attributes.set(tag, to: bytes, kinds: Self.kinds, format: format)
    }

    /// ATSUGetAttribute. A tag that isn't set answers kATSUNotSetErr with
    /// its default, and one whose buffer is too small still says its size.
    /// The RGB-and-alpha color follows the RGB one while it isn't set
    /// itself. `font` is the default font's ID.
    public func read(_ tag: UInt32, capacity: Int?, format: ATSUValueFormat, font: UInt32) -> ATSUReading {
        var inherited: [UInt8]?
        if tag == Tag.rgbAlphaColor, let color = attributes[Tag.color], color.count == 6 {
            func component(_ index: Int) -> Float {
                let high = color[index * 2 + (format.bigEndian ? 0 : 1)], low = color[index * 2 + (format.bigEndian ? 1 : 0)]
                return Float(UInt16(high) << 8 | UInt16(low)) / 65535
            }
            inherited = ATSUValueKind.floats([component(0), component(1), component(2), 1]).defaultBytes(in: format)
        }
        return attributes.read(tag, kinds: Self.kinds, capacity: capacity, format: format, inherited: inherited, font: font)
    }

    /// ATSUStyleIsEmpty: nothing set, and no features or variations.
    public var isEmpty: Bool { attributes.isEmpty && features.isEmpty && variations.isEmpty }

    /// ATSUClearStyle: everything but the reference constant.
    public mutating func clear() {
        attributes.clearAll()
        features = []
        variations = [:]
    }

    /// ATSUCreateAndCopyStyle: the same style, with no reference constant.
    public func copy() -> ATSUStyle {
        var copy = self
        copy.refCon = 0
        return copy
    }

    /// ATSUCopyAttributes: this style's attributes become the other's.
    public mutating func copyAttributes(from other: ATSUStyle) {
        attributes = other.attributes
    }

    // MARK: Comparison

    /// ATSUStyleComparison.
    public enum Comparison: UInt16, Sendable {
        case unequal = 0
        /// This style has all the other has, and more.
        case contains = 1
        case equals = 2
        case containedBy = 3
    }

    /// ATSUCompareStyles: what is set in each, a value set to its default
    /// counting as set.
    public func compare(to other: ATSUStyle) -> Comparison {
        let inOther = attributes.isSubset(of: other.attributes) && Set(features).isSubset(of: other.features)
            && variations.allSatisfy { other.variations[$0.key] == $0.value }
        let inSelf = other.attributes.isSubset(of: attributes) && Set(other.features).isSubset(of: features)
            && other.variations.allSatisfy { variations[$0.key] == $0.value }
        switch (inOther, inSelf) {
        case (true, true): return .equals
        case (false, true): return .contains
        case (true, false): return .containedBy
        case (false, false): return .unequal
        }
    }

    // MARK: Features

    /// ATSUSetFontFeatures.
    public mutating func setFeatures(_ settings: [Feature]) {
        features = Set(features).union(settings).sorted()
    }

    /// ATSUClearFontFeatures: settings it hasn't are no error.
    public mutating func clearFeatures(_ settings: [Feature]) {
        features.removeAll { settings.contains($0) }
    }

    public mutating func clearAllFeatures() {
        features = []
    }

    /// ATSUGetFontFeature: the setting at an index; a parameter error
    /// past the last.
    public func feature(at index: Int) throws(ATSUError) -> Feature {
        guard features.indices.contains(index) else { throw .parameter }
        return features[index]
    }

    // MARK: Variations

    /// ATSUSetVariations.
    public mutating func setVariation(axis: UInt32, to value: Int32) {
        variations[axis] = value
    }

    /// ATSUGetAllFontVariations: in the axes' order.
    public var allVariations: [(axis: UInt32, value: Int32)] {
        variations.keys.sorted().map { ($0, variations[$0]!) }
    }

    /// ATSUGetFontVariationValue: kATSUNotSetErr for an axis not set.
    public func variation(axis: UInt32) throws(ATSUError) -> Int32 {
        guard let value = variations[axis] else { throw .notSet }
        return value
    }

    /// ATSUClearFontVariations: axes it hasn't are no error.
    public mutating func clearVariations(_ axes: [UInt32]) {
        for axis in axes { variations[axis] = nil }
    }

    public mutating func clearAllVariations() {
        variations = [:]
    }
}

extension ATSUStyle {

    /// What two styles have set the same: ATSUGetContinuousAttributes.
    public func intersection(_ other: ATSUStyle) -> ATSUStyle {
        var common = ATSUStyle()
        common.attributes = attributes.intersection(other.attributes)
        common.features = features.filter { other.features.contains($0) }
        common.variations = variations.filter { other.variations[$0.key] == $0.value }
        return common
    }
}

/// An ATSUFontFallbacks: the fonts to try for characters a style's font
/// hasn't, and how.
public struct ATSUFontFallbacks: Hashable, Sendable {

    public private(set) var fonts: [UInt32] = []
    /// kATSUDefaultFontFallbacks until set.
    public private(set) var method: UInt16 = 0

    public init() {}

    /// ATSUSetObjFontFallbacks: kATSUInvalidFontErr, and nothing set, if a
    /// font isn't one.
    public mutating func set(fonts: [UInt32], method: UInt16, isFont: (UInt32) -> Bool) throws(ATSUError) {
        guard fonts.allSatisfy(isFont) else { throw .invalidFont }
        self.fonts = fonts
        self.method = method
    }
}
