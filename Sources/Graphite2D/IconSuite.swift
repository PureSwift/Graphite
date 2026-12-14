// Icon Utilities' icon suites: one icon's images of each size and depth, kept
// by type ('ICN#', 'icl8', 'ics#'…), with a Finder label. What a suite holds
// is the caller's (Carbon keeps handles), so the suite is generic over it.
// The types, their selector bits and their order are Mac OS X 10.5.8's.

import GraphiteCore

/// IconSelectorValue: which of a family's or a suite's members a call takes.
public struct IconSelector: OptionSet, Hashable, Sendable {

    public var rawValue: UInt32

    public init(rawValue: UInt32) {
        self.rawValue = rawValue
    }

    public static var large1Bit: IconSelector { IconSelector(rawValue: 0x0000_0001) }
    public static var large4Bit: IconSelector { IconSelector(rawValue: 0x0000_0002) }
    public static var large8Bit: IconSelector { IconSelector(rawValue: 0x0000_0004) }
    public static var large32Bit: IconSelector { IconSelector(rawValue: 0x0000_0008) }
    public static var large8BitMask: IconSelector { IconSelector(rawValue: 0x0000_0010) }
    public static var small1Bit: IconSelector { IconSelector(rawValue: 0x0000_0100) }
    public static var small4Bit: IconSelector { IconSelector(rawValue: 0x0000_0200) }
    public static var small8Bit: IconSelector { IconSelector(rawValue: 0x0000_0400) }
    public static var small32Bit: IconSelector { IconSelector(rawValue: 0x0000_0800) }
    public static var small8BitMask: IconSelector { IconSelector(rawValue: 0x0000_1000) }
    public static var mini1Bit: IconSelector { IconSelector(rawValue: 0x0001_0000) }
    public static var mini4Bit: IconSelector { IconSelector(rawValue: 0x0002_0000) }
    public static var mini8Bit: IconSelector { IconSelector(rawValue: 0x0004_0000) }
    public static var huge1Bit: IconSelector { IconSelector(rawValue: 0x0100_0000) }
    public static var huge4Bit: IconSelector { IconSelector(rawValue: 0x0200_0000) }
    public static var huge8Bit: IconSelector { IconSelector(rawValue: 0x0400_0000) }
    public static var huge32Bit: IconSelector { IconSelector(rawValue: 0x0800_0000) }
    public static var huge8BitMask: IconSelector { IconSelector(rawValue: 0x1000_0000) }
    public static var allLarge: IconSelector { IconSelector(rawValue: 0x0000_00FF) }
    public static var allSmall: IconSelector { IconSelector(rawValue: 0x0000_FF00) }
    public static var allMini: IconSelector { IconSelector(rawValue: 0x00FF_0000) }
    public static var allHuge: IconSelector { IconSelector(rawValue: 0xFF00_0000) }
    public static var allAvailable: IconSelector { IconSelector(rawValue: 0xFFFF_FFFF) }
}

/// The kinds of icon data Icon Utilities knows.
public enum IconKind {

    /// The types an icon suite holds, in the order ForEachIconDo visits
    /// them, with each one's selector bit.
    public static let suiteTypes: [(type: FourCharCode, selector: IconSelector)] = [
        ("ICN#", .large1Bit), ("icl4", .large4Bit), ("icl8", .large8Bit),
        ("ics#", .small1Bit), ("ics4", .small4Bit), ("ics8", .small8Bit),
        ("icm#", .mini1Bit), ("icm4", .mini4Bit), ("icm8", .mini8Bit),
        ("il32", .large32Bit), ("l8mk", .large8BitMask),
        ("is32", .small32Bit), ("s8mk", .small8BitMask),
        ("ich#", .huge1Bit), ("ich4", .huge4Bit), ("ich8", .huge8Bit),
        ("ih32", .huge32Bit), ("h8mk", .huge8BitMask),
    ]

    /// A type's selector bit, or nil if a suite can't hold it.
    public static func selector(of type: FourCharCode) -> IconSelector? {
        suiteTypes.first { $0.type == type }?.selector
    }

    /// The members of each size: (size, 1-bit image and mask, 4-bit, 8-bit,
    /// 32-bit, 8-bit mask). 128 is the thumbnail, which has only the last two.
    static let sizes: [(size: Int, bitmap: FourCharCode, indexed4: FourCharCode, indexed8: FourCharCode, rgb: FourCharCode, mask8: FourCharCode)] = [
        (16, "ics#", "ics4", "ics8", "is32", "s8mk"),
        (32, "ICN#", "icl4", "icl8", "il32", "l8mk"),
        (48, "ich#", "ich4", "ich8", "ih32", "h8mk"),
        (128, "it3#", "it34", "it38", "it32", "t8mk"),
    ]

    /// The bytes a member of a type has when it is whole: each image's
    /// pixels, and a '#' member's mask after its image.
    public static func expectedSize(of type: FourCharCode) -> Int? {
        for entry in sizes {
            let pixels = entry.size * entry.size
            switch type {
            case entry.bitmap: return pixels / 4
            case entry.indexed4: return pixels / 2
            case entry.indexed8, entry.mask8: return pixels
            case entry.rgb: return pixels * 4
            default: continue
            }
        }
        switch type {
        case "icm#": return 48
        case "icm4": return 96
        case "icm8": return 192
        default: return nil
        }
    }
}

/// An icon suite: the members of one icon the program has, and its label.
public struct IconSuite<Member> {

    /// The members added, by type. A type added with no data has nil.
    public private(set) var members: [FourCharCode: Member?] = [:]

    /// The Finder label the suite draws with when a plot asks for none: 0
    /// to 7.
    public private(set) var label: Int16 = 0

    public init() {}

    /// AddIconToSuite: replaces the member of a type. Types a suite doesn't
    /// hold are paramErr.
    public mutating func add(_ member: Member?, type: FourCharCode) throws(MacError) {
        guard IconKind.selector(of: type) != nil else { throw .parameter }
        members[type] = .some(member)
    }

    /// GetIconFromSuite: the member of a type, nil if there is none.
    public func member(_ type: FourCharCode) throws(MacError) -> Member? {
        guard IconKind.selector(of: type) != nil else { throw .parameter }
        return members[type] ?? nil
    }

    /// ForEachIconDo's visits: every type the selector takes, in order,
    /// with its member or nil, whether or not the suite has it.
    public func visits(_ selector: IconSelector) -> [(type: FourCharCode, member: Member?)] {
        IconKind.suiteTypes.filter { selector.contains($0.selector) }.map { ($0.type, members[$0.type] ?? nil) }
    }

    /// SetSuiteLabel: 0 to 7.
    public mutating func setLabel(_ label: Int16) throws(MacError) {
        guard (0 ... 7).contains(label) else { throw .parameter }
        self.label = label
    }

    /// Removes every member (DisposeIconSuite), returning them.
    public mutating func removeAll() -> [Member] {
        let all = members.values.compactMap { $0 }
        members = [:]
        return all
    }
}

/// The Finder's labels, as GetLabel gives them on Mac OS X 10.5.8, and the
/// tints PlotIconSuite colors an icon with for each.
public enum IconLabel {

    /// GetLabel: label 0 to 7's color and name. Others are paramErr.
    public static func label(_ number: Int16) throws(MacError) -> (color: RGBColor, name: String) {
        guard (0 ... 7).contains(number) else { throw .parameter }
        return entries[Int(number)]
    }

    private static let entries: [(color: RGBColor, name: String)] = [
        (RGBColor(red: 0x0000, green: 0x0000, blue: 0x0000), "None"),
        (RGBColor(red: 0x5600, green: 0x2C9D, blue: 0x0524), "Gray"),
        (RGBColor(red: 0x0000, green: 0x64AF, blue: 0x11B0), "Green"),
        (RGBColor(red: 0x0000, green: 0x0000, blue: 0xD400), "Purple"),
        (RGBColor(red: 0x0241, green: 0xAB54, blue: 0xEAFF), "Blue"),
        (RGBColor(red: 0xF2D7, green: 0x0856, blue: 0x84EC), "Yellow"),
        (RGBColor(red: 0xDD6B, green: 0x08C2, blue: 0x06A2), "Red"),
        (RGBColor(red: 0xFFFF, green: 0x648A, blue: 0x028C), "Orange"),
    ]

    /// The tint a label multiplies an icon's colors by, a channel at a
    /// time (not GetLabel's color). Fitted to 10.5.8's plots: each value
    /// reproduces every one captured.
    static let tints: [(UInt32, UInt32, UInt32)] = [
        (0xFFFF, 0xFFFF, 0xFFFF),
        (0xFFFF, 0xC1E0, 0x8680),
        (0x7B40, 0xFFFF, 0x9280),
        (0x8F80, 0x8F80, 0xFFFF),
        (0x52C0, 0xD090, 0xFFFF),
        (0xFFFF, 0x6880, 0xB980),
        (0xFFFF, 0x76E0, 0x7580),
        (0xFFFF, 0x91B0, 0x4C40),
    ]
}
