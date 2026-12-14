// Icon families as Icon Services builds them on Mac OS X 10.5.8: the order
// its members are kept in, SetIconFamilyData's packing of 32-bit images and
// GetIconFamilyData's unpacking, and the 'icns' bytes.

import GraphiteCore

extension IconFamily {

    /// The order 10.5.8 keeps a family's members in, whatever order they
    /// were set in: small, large, huge, then thumbnail; within a size the
    /// 1-bit, 4-bit, 8-bit and 32-bit images and the 8-bit mask. Others
    /// follow, by type.
    public static let memberOrder: [FourCharCode] = [
        "icm#", "icm4", "icm8",
        "ics#", "ics4", "ics8", "is32", "s8mk",
        "ICN#", "icl4", "icl8", "il32", "l8mk",
        "ich#", "ich4", "ich8", "ih32", "h8mk",
        "it32", "t8mk",
    ]

    /// The members in the order they are kept.
    public var orderedTypes: [FourCharCode] {
        let known = Self.memberOrder.filter { members[$0] != nil }
        let others = members.keys.filter { !Self.memberOrder.contains($0) }.sorted { $0.rawValue < $1.rawValue }
        return known + others
    }

    /// The 'icns' resource or file: its header, then each member's type,
    /// length (with its 8-byte header) and bytes.
    public var icnsBytes: [UInt8] {
        var body: [UInt8] = []
        for type in orderedTypes {
            let bytes = members[type]!
            body += Self.bigEndian(type.rawValue) + Self.bigEndian(UInt32(bytes.count + 8)) + bytes
        }
        return Self.bigEndian(FourCharCode("icns").rawValue) + Self.bigEndian(UInt32(body.count + 8)) + body
    }

    /// SetIconFamilyData: a member's data as the caller has it. 32-bit images
    /// (four bytes a pixel, the first unused) are packed; bytes they lack
    /// count as zero. No data, or none at all, removes the member.
    public mutating func setData(_ bytes: [UInt8]?, for type: FourCharCode) {
        guard let bytes, !bytes.isEmpty else {
            members[type] = nil
            return
        }
        if let size = Self.rgbSize(of: type) {
            members[type] = (type == "it32" ? [0, 0, 0, 0] : []) + Self.packRGB(bytes, size: size)
        } else {
            members[type] = bytes
        }
    }

    /// GetIconFamilyData: a member's data, 32-bit images unpacked to four
    /// bytes a pixel (the first zero). A member the family lacks is
    /// paramErr.
    public func data(for type: FourCharCode) throws(MacError) -> [UInt8] {
        guard let bytes = members[type] else { throw .parameter }
        guard let size = Self.rgbSize(of: type) else { return bytes }
        guard let pixels = Self.unpackRGB(bytes, size: size, isThumbnail: type == "it32") else { throw .parameter }
        return pixels.flatMap { [0, UInt8($0 >> 16 & 0xFF), UInt8($0 >> 8 & 0xFF), UInt8($0 & 0xFF)] }
    }

    /// The width of a 32-bit image's type.
    static func rgbSize(of type: FourCharCode) -> Int? {
        switch type {
        case "is32": 16
        case "il32": 32
        case "ih32": 48
        case "it32": 128
        default: nil
        }
    }

    /// Packs a 32-bit image: its red, green and blue planes, each as runs (a
    /// byte n - 125 and the byte repeated, for 3 to 130 alike) and literals
    /// (a byte n - 1 and up to 128 bytes).
    public static func packRGB(_ argb: [UInt8], size: Int) -> [UInt8] {
        let count = size * size
        var packed: [UInt8] = []
        for channel in 1 ... 3 {
            let plane = (0 ..< count).map { $0 * 4 + channel < argb.count ? argb[$0 * 4 + channel] : 0 }
            packed += packPlane(plane)
        }
        return packed
    }

    static func packPlane(_ plane: [UInt8]) -> [UInt8] {
        var out: [UInt8] = []
        var literal: [UInt8] = []
        func flush() {
            guard !literal.isEmpty else { return }
            out.append(UInt8(literal.count - 1))
            out += literal
            literal = []
        }
        var index = 0
        while index < plane.count {
            var run = 1
            while index + run < plane.count, run < 130, plane[index + run] == plane[index] { run += 1 }
            if run >= 3 {
                flush()
                out += [UInt8(run + 125), plane[index]]
                index += run
            } else {
                literal.append(plane[index])
                index += 1
                if literal.count == 128 { flush() }
            }
        }
        flush()
        return out
    }

    private static func bigEndian(_ value: UInt32) -> [UInt8] {
        [UInt8(value >> 24), UInt8(value >> 16 & 0xFF), UInt8(value >> 8 & 0xFF), UInt8(value & 0xFF)]
    }
}
