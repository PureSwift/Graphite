// What a font offers beyond its glyphs, from its AAT tables: its features
// and their selectors ('feat'), its tracking settings ('trak'), and its
// variation axes and named instances ('fvar'), each with the code of its
// name in 'name'. ATSUI lists them (ATSUCountFontFeatureTypes,
// ATSUGetFontFeatureSelectors, ATSUCountFontTracking,
// ATSUGetIndFontVariation, ATSUGetFontInstance...).

import GraphiteCore

/// A font's 'feat' table: none for a font without one, as OpenType fonts
/// are.
public struct FontFeatures: Hashable, Sendable {

    public struct Selector: Hashable, Sendable {
        public var selector: UInt16
        public var nameCode: UInt16
        public var isDefault: Bool
    }

    public struct Feature: Hashable, Sendable {
        public var type: UInt16
        public var nameCode: UInt16
        /// Whether one selector at a time is on.
        public var isExclusive: Bool
        public var selectors: [Selector]
    }

    /// In the table's order.
    public let features: [Feature]

    public init(features: [Feature] = []) {
        self.features = features
    }

    public init(table: [UInt8]?) {
        guard let table else {
            self.init()
            return
        }
        let bytes = SfntBytes(bytes: table)
        guard let count = bytes.u16(4) else {
            self.init()
            return
        }
        var features: [Feature] = []
        for index in 0 ..< Int(count) {
            let at = 12 + index * 12
            guard let type = bytes.u16(at), let settings = bytes.u16(at + 2), let offset = bytes.u32(at + 4),
                  let flags = bytes.u16(at + 8), let name = bytes.u16(at + 10) else { break }
            let exclusive = flags & 0x8000 != 0
            // The default is the first setting, or the one the flags name.
            let defaultIndex = flags & 0x4000 != 0 ? Int(flags & 0xFF) : 0
            var selectors: [Selector] = []
            for setting in 0 ..< Int(settings) {
                let at = Int(offset) + setting * 4
                guard let selector = bytes.u16(at), let code = bytes.u16(at + 2) else { break }
                selectors.append(Selector(selector: selector, nameCode: code, isDefault: setting == defaultIndex))
            }
            features.append(Feature(type: type, nameCode: name, isExclusive: exclusive, selectors: selectors))
        }
        self.init(features: features)
    }

    public func feature(_ type: UInt16) -> Feature? {
        features.first { $0.type == type }
    }

    /// ATSUGetFontFeatureNameCode: a feature's name, or with a selector
    /// (kATSUNoSelector 0xFFFF aside) the selector's; nil for one the font
    /// hasn't.
    public func nameCode(type: UInt16, selector: UInt16) -> UInt16? {
        guard let feature = feature(type) else { return nil }
        if selector == 0xFFFF { return feature.nameCode }
        return feature.selectors.first { $0.selector == selector }?.nameCode
    }
}

/// A font's 'trak' table: the amounts it tracks by, for horizontal text and
/// for vertical.
public struct FontTracking: Hashable, Sendable {

    public struct Setting: Hashable, Sendable {
        /// The track, a Fixed: -1 tight, 0 normal, 1 loose.
        public var value: Int32
        public var nameCode: UInt16
    }

    public let horizontal: [Setting]
    public let vertical: [Setting]

    public init(table: [UInt8]?) {
        let bytes = SfntBytes(bytes: table ?? [])
        func settings(at offset: UInt16?) -> [Setting] {
            guard let offset, offset > 0, let count = bytes.u16(Int(offset)) else { return [] }
            return (0 ..< Int(count)).compactMap { index in
                let at = Int(offset) + 8 + index * 8
                guard let value = bytes.i32(at), let code = bytes.u16(at + 4) else { return nil }
                return Setting(value: value, nameCode: code)
            }
        }
        horizontal = settings(at: bytes.u16(6))
        vertical = settings(at: bytes.u16(8))
    }

    /// kATSUStronglyHorizontal 0's or kATSUStronglyVertical 1's.
    public func settings(vertical isVertical: Bool) -> [Setting] {
        isVertical ? vertical : horizontal
    }
}

/// A font's 'fvar' table: its variation axes and named instances.
public struct FontVariations: Hashable, Sendable {

    public struct Axis: Hashable, Sendable {
        public var tag: UInt32
        /// Fixed values.
        public var minimum: Int32
        public var defaultValue: Int32
        public var maximum: Int32
        public var nameCode: UInt16
    }

    public struct Instance: Hashable, Sendable {
        public var nameCode: UInt16
        /// A Fixed value for each axis, in the axes' order.
        public var values: [Int32]
    }

    public let axes: [Axis]
    public let instances: [Instance]

    public init(table: [UInt8]?) {
        let bytes = SfntBytes(bytes: table ?? [])
        guard let data = bytes.u16(4), let axisCount = bytes.u16(8), let axisSize = bytes.u16(10),
              let instanceCount = bytes.u16(12), let instanceSize = bytes.u16(14) else {
            axes = []
            instances = []
            return
        }
        axes = (0 ..< Int(axisCount)).compactMap { index in
            let at = Int(data) + index * Int(axisSize)
            guard let tag = bytes.u32(at), let minimum = bytes.i32(at + 4), let value = bytes.i32(at + 8),
                  let maximum = bytes.i32(at + 12), let name = bytes.u16(at + 18) else { return nil }
            return Axis(tag: tag, minimum: minimum, defaultValue: value, maximum: maximum, nameCode: name)
        }
        let first = Int(data) + Int(axisCount) * Int(axisSize)
        instances = (0 ..< Int(instanceCount)).compactMap { index in
            let at = first + index * Int(instanceSize)
            guard let name = bytes.u16(at) else { return nil }
            let values = (0 ..< Int(axisCount)).compactMap { bytes.i32(at + 4 + $0 * 4) }
            return values.count == Int(axisCount) ? Instance(nameCode: name, values: values) : nil
        }
    }
}
