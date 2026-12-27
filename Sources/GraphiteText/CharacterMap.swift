// A font's 'cmap' table: the glyph of each character. The subtable read is
// the one covering the most of Unicode; a font with none for Unicode is read
// through its Macintosh Roman one.

import GraphiteCore

public struct CharacterMap: Sendable {

    private enum Format: Sendable {
        case bytes, segments, trimmed, groups
    }

    private let bytes: SfntBytes
    private let start: Int
    private let format: Format
    private let isMacRoman: Bool

    /// A 'cmap' table's characters; nil for a table with no subtable that
    /// can be read.
    public init?(table: [UInt8]) {
        let bytes = SfntBytes(bytes: table)
        guard let count = bytes.u16(2) else { return nil }
        var best: (rank: Int, start: Int, format: Format, isMacRoman: Bool)?
        for index in 0 ..< Int(count) {
            let record = 4 + index * 8
            guard let platform = bytes.u16(record), let encoding = bytes.u16(record + 2),
                  let offset = bytes.u32(record + 4), offset < UInt32(table.count),
                  let format = Self.format(bytes.u16(Int(offset))) else { continue }
            let rank = Self.rank(platform: platform, encoding: encoding, format: format)
            if rank > best?.rank ?? 0 { best = (rank, Int(offset), format, platform == 1) }
        }
        guard let best else { return nil }
        self.bytes = bytes
        start = best.start
        format = best.format
        isMacRoman = best.isMacRoman
    }

    private static func format(_ number: UInt16?) -> Format? {
        switch number {
        case 0: .bytes
        case 4: .segments
        case 6: .trimmed
        case 12: .groups
        default: nil
        }
    }

    /// How good a subtable is to read: the whole of Unicode, then its first
    /// plane, then a symbol font's own characters, then Mac Roman; 0 for one
    /// that says nothing of these.
    private static func rank(platform: UInt16, encoding: UInt16, format: Format) -> Int {
        switch (platform, encoding) {
        case (3, 10), (0, _): format == .groups ? 4 : 3
        case (3, 1): 3
        case (3, 0): 2
        case (1, 0): 1
        default: 0
        }
    }

    /// The glyph of a character; 0 for one the font hasn't.
    public func glyph(for character: Unicode.Scalar) -> UInt16 {
        if isMacRoman {
            guard let code = MacRoman.encode(String(character))?.first else { return 0 }
            return glyph(code: UInt32(code))
        }
        let found = glyph(code: character.value)
        // A symbol font has its characters at U+F000 on.
        return found == 0 && character.value < 0x100 ? glyph(code: 0xF000 + character.value) : found
    }

    private func glyph(code: UInt32) -> UInt16 {
        switch format {
        case .bytes: code < 256 ? bytes.u8(start + 6 + Int(code)).map(UInt16.init) ?? 0 : 0
        case .segments: code <= 0xFFFF ? segmentGlyph(Int(code)) : 0
        case .trimmed: trimmedGlyph(code)
        case .groups: groupGlyph(code)
        }
    }

    private func trimmedGlyph(_ code: UInt32) -> UInt16 {
        guard let first = bytes.u16(start + 6), let count = bytes.u16(start + 8),
              code >= UInt32(first), code - UInt32(first) < UInt32(count) else { return 0 }
        return bytes.u16(start + 10 + Int(code - UInt32(first)) * 2) ?? 0
    }

    /// The first index in `0 ..< count` whose end is not before a code, by
    /// halves: the ends are in order.
    private func search(_ count: Int, _ code: UInt32, end: (Int) -> UInt32?) -> Int? {
        var low = 0, high = count
        while low < high {
            let middle = (low + high) / 2
            guard let value = end(middle) else { return nil }
            if value < code { low = middle + 1 } else { high = middle }
        }
        return low < count ? low : nil
    }

    private func segmentGlyph(_ code: Int) -> UInt16 {
        guard let doubled = bytes.u16(start + 6) else { return 0 }
        let count = Int(doubled) / 2
        let ends = start + 14, starts = ends + count * 2 + 2, deltas = starts + count * 2, offsets = deltas + count * 2
        guard let segment = search(count, UInt32(code), end: { bytes.u16(ends + $0 * 2).map(UInt32.init) }),
              let first = bytes.u16(starts + segment * 2), code >= Int(first),
              let delta = bytes.u16(deltas + segment * 2), let offset = bytes.u16(offsets + segment * 2) else { return 0 }
        guard offset != 0 else { return UInt16(truncatingIfNeeded: code) &+ delta }
        // The offset is from its own place in the table.
        guard let glyph = bytes.u16(offsets + segment * 2 + Int(offset) + (code - Int(first)) * 2), glyph != 0 else { return 0 }
        return glyph &+ delta
    }

    private func groupGlyph(_ code: UInt32) -> UInt16 {
        guard let count = bytes.u32(start + 12), count <= UInt32(bytes.bytes.count / 12) else { return 0 }
        guard let group = search(Int(count), code, end: { bytes.u32(start + 16 + $0 * 12 + 4) }),
              let first = bytes.u32(start + 16 + group * 12), code >= first,
              let glyph = bytes.u32(start + 16 + group * 12 + 8) else { return 0 }
        return UInt16(truncatingIfNeeded: glyph &+ (code - first))
    }
}
