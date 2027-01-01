import GraphiteCore

// A compressed resource ("extended resource") has resCompressed set in its
// attributes and starts with a header:
//   signature 0xA89F6572, header length (2, 18), version (1, 8 or 9),
//   attributes (1), decompressed length (4),
//   then for version 8: working buffer size (1, 256ths of the length),
//   expansion buffer size (1), decompressor 'dcmp' ID (2), reserved (2).
// The Resource Manager hands the rest to the 'dcmp' resource of that ID and
// gives the caller the result, so GetResource never shows the packed bytes.
//
// 'dcmp' 0 is the System file's decompressor for code and other data made of
// 16-bit words. Its stream is a run of one-byte codes:
//   0x00-0x0F  n words follow as they are (n is the low four bits; zero
//              means a variable-length count follows)
//   0x10-0x1F  the same, and the words are remembered for a later reference
//   0x20       a remembered run: the next byte, plus 0x28, is its index
//   0x21       the same, the next byte plus 0x128
//   0x22       the same, the next two bytes plus 0x28
//   0x23-0x4A  the remembered run of index code - 0x23
//   0x4B-0xFD  one constant word, from the table below
//   0xFE       an extended code, by the next byte (see `extended`)
//   0xFF       the end
// A variable-length number is one byte below 0x80 as it is; or two bytes,
// the first from 0x80 to 0xFE, worth (first - 0xC0) * 256 + second; or 0xFF
// and four bytes, signed.

extension ResourceAttributes {
    /// resCompressed: the data is packed and starts with an extended resource header.
    public static var compressed: ResourceAttributes { ResourceAttributes(rawValue: 0x01) }
}

extension MacError {
    /// badExtResource: a compressed resource's header isn't one.
    public static var badExtendedResource: MacError { MacError(-185) }
    /// CantDecompress: no decompressor for a compressed resource, or its data is damaged.
    public static var cannotDecompress: MacError { MacError(-186) }
}

/// The Resource Manager's decompression of compressed resources.
public enum ResourceCompression {

    /// The four bytes every compressed resource starts with.
    public static let signature: [UInt8] = [0xA8, 0x9F, 0x65, 0x72]

    /// The length of a version 8 header.
    static let headerLength = 18

    /// Whether bytes start as a compressed resource does. A resource with resCompressed set and no
    /// such start is taken as it is, as the Resource Manager takes it.
    public static func isCompressed(_ bytes: some Collection<UInt8>) -> Bool {
        bytes.count >= headerLength && bytes.prefix(4).elementsEqual(signature)
    }

    /// The length a compressed resource has once unpacked, from its header: badExtResource if the
    /// bytes don't start with one.
    public static func decompressedLength(_ bytes: [UInt8]) throws(MacError) -> Int {
        guard isCompressed(bytes), word(bytes, 4) == headerLength else { throw .badExtendedResource }
        return Int(UInt32(word(bytes, 8)) << 16 | UInt32(word(bytes, 10)))
    }

    /// Unpacks a compressed resource: badExtResource if its header isn't one, CantDecompress if it
    /// names a decompressor other than 'dcmp' 0 or its data runs out or refers to nothing.
    public static func decompress(_ bytes: [UInt8]) throws(MacError) -> [UInt8] {
        let length = try decompressedLength(bytes)
        // Version 8 names the 'dcmp' where version 9 keeps its own parameters.
        guard bytes[6] == 8, word(bytes, 14) == 0 else { throw .cannotDecompress }
        var stream = Stream(bytes: bytes, position: headerLength)
        var output: [UInt8] = []
        output.reserveCapacity(length + 1)
        var remembered: [Range<Int>] = []
        while true {
            let code = try stream.byte()
            switch code {
            case 0x00 ... 0x1F:
                var count = Int(code & 0x0F)
                if count == 0 { count = try stream.number() }
                guard count >= 0 else { throw .cannotDecompress }
                let start = output.count
                output += try stream.bytes(count * 2)
                if code >= 0x10 { remembered.append(start ..< output.count) }
            case 0x20 ... 0x4A:
                let index: Int
                switch code {
                case 0x20: index = Int(try stream.byte()) + 0x28
                case 0x21: index = Int(try stream.byte()) + 0x128
                case 0x22: index = Int(try stream.byte()) << 8 + Int(try stream.byte()) + 0x28
                default: index = Int(code) - 0x23
                }
                guard remembered.indices.contains(index) else { throw .cannotDecompress }
                output += output[remembered[index]]
            case 0x4B ... 0xFD:
                append(constants[Int(code) - 0x4B], to: &output)
            case 0xFE:
                try extended(&stream, &output)
            default:
                // The words of an odd length end with a byte too many.
                guard output.count == length || output.count == length + 1 else { throw .cannotDecompress }
                return Array(output.prefix(length))
            }
            guard output.count <= length + 1 else { throw .cannotDecompress }
        }
    }

    /// The codes after 0xFE:
    ///   0  a jump table: a segment number, a count and the first offset, then each next offset's
    ///      distance less six; every entry is the offset, 0x3F3C, the segment and 0xA9F0
    ///   2  a byte repeated: its value, then one less than how many
    ///   3  a word repeated, the same way
    ///   4  words that differ by a signed byte: the first, how many more, and each one's difference
    ///   5  words that differ by a number: the same, each difference a variable-length number
    ///   6  long words that differ by a number, the same way
    private static func extended(_ stream: inout Stream, _ output: inout [UInt8]) throws(MacError) {
        switch try stream.byte() {
        case 0:
            let segment = UInt16(truncatingIfNeeded: try stream.number())
            let count = try stream.number()
            var offset = try stream.number()
            for entry in 0 ..< max(count, 1) {
                if entry > 0 { offset += try stream.number() + 6 }
                append(UInt16(truncatingIfNeeded: offset), to: &output)
                append(UInt16(0x3F3C), to: &output)
                append(segment, to: &output)
                append(UInt16(0xA9F0), to: &output)
            }
        case 2:
            let value = UInt8(truncatingIfNeeded: try stream.number())
            let count = try stream.number() + 1
            guard count > 0 else { throw .cannotDecompress }
            output += [UInt8](repeating: value, count: count)
        case 3:
            let value = UInt16(truncatingIfNeeded: try stream.number())
            let count = try stream.number() + 1
            guard count > 0 else { throw .cannotDecompress }
            for _ in 0 ..< count { append(value, to: &output) }
        case 4:
            var value = try stream.number()
            let count = try stream.number()
            append(UInt16(truncatingIfNeeded: value), to: &output)
            for _ in 0 ..< max(count, 0) {
                value += Int(Int8(bitPattern: try stream.byte()))
                append(UInt16(truncatingIfNeeded: value), to: &output)
            }
        case 5:
            var value = try stream.number()
            let count = try stream.number()
            append(UInt16(truncatingIfNeeded: value), to: &output)
            for _ in 0 ..< max(count, 0) {
                value += try stream.number()
                append(UInt16(truncatingIfNeeded: value), to: &output)
            }
        case 6:
            var value = try stream.number()
            let count = try stream.number()
            append(UInt32(truncatingIfNeeded: value), to: &output)
            for _ in 0 ..< max(count, 0) {
                value += try stream.number()
                append(UInt32(truncatingIfNeeded: value), to: &output)
            }
        default:
            throw .cannotDecompress
        }
    }

    private struct Stream {
        let bytes: [UInt8]
        var position: Int

        mutating func byte() throws(MacError) -> UInt8 {
            guard position < bytes.count else { throw .cannotDecompress }
            defer { position += 1 }
            return bytes[position]
        }

        mutating func bytes(_ count: Int) throws(MacError) -> ArraySlice<UInt8> {
            guard count >= 0, bytes.count - position >= count else { throw .cannotDecompress }
            defer { position += count }
            return bytes[position ..< position + count]
        }

        mutating func number() throws(MacError) -> Int {
            let first = try byte()
            switch first {
            case 0xFF:
                var value: UInt32 = 0
                for _ in 0 ..< 4 { value = value << 8 | UInt32(try byte()) }
                return Int(Int32(bitPattern: value))
            case 0x80...:
                return (Int(first) - 0xC0) * 256 + Int(try byte())
            default:
                return Int(first)
            }
        }
    }

    private static func word(_ bytes: [UInt8], _ offset: Int) -> UInt16 {
        UInt16(bytes[offset]) << 8 | UInt16(bytes[offset + 1])
    }

    private static func append(_ value: UInt16, to output: inout [UInt8]) {
        output.append(UInt8(value >> 8))
        output.append(UInt8(truncatingIfNeeded: value))
    }

    private static func append(_ value: UInt32, to output: inout [UInt8]) {
        append(UInt16(value >> 16), to: &output)
        append(UInt16(truncatingIfNeeded: value), to: &output)
    }

    /// The words of codes 0x4B to 0xFD: the ones 68000 code uses most.
    static let constants: [UInt16] = [
        0x0000, 0x4EBA, 0x0008, 0x4E75, 0x000C, 0x4EAD, 0x2053, 0x2F0B, 0x6100, 0x0010, 0x7000, 0x2F00,
        0x486E, 0x2050, 0x206E, 0x2F2E, 0xFFFC, 0x48E7, 0x3F3C, 0x0004, 0xFFF8, 0x2F0C, 0x2006, 0x4EED,
        0x4E56, 0x2068, 0x4E5E, 0x0001, 0x588F, 0x4FEF, 0x0002, 0x0018, 0x6000, 0xFFFF, 0x508F, 0x4E90,
        0x0006, 0x266E, 0x0014, 0xFFF4, 0x4CEE, 0x000A, 0x000E, 0x41EE, 0x4CDF, 0x48C0, 0xFFF0, 0x2D40,
        0x0012, 0x302E, 0x7001, 0x2F28, 0x2054, 0x6700, 0x0020, 0x001C, 0x205F, 0x1800, 0x266F, 0x4878,
        0x0016, 0x41FA, 0x303C, 0x2840, 0x7200, 0x286E, 0x200C, 0x6600, 0x206B, 0x2F07, 0x558F, 0x0028,
        0xFFFE, 0xFFEC, 0x22D8, 0x200B, 0x000F, 0x598F, 0x2F3C, 0xFF00, 0x0118, 0x81E1, 0x4A00, 0x4EB0,
        0xFFE8, 0x48C7, 0x0003, 0x0022, 0x0007, 0x001A, 0x6706, 0x6708, 0x4EF9, 0x0024, 0x2078, 0x0800,
        0x6604, 0x002A, 0x4ED0, 0x3028, 0x265F, 0x6704, 0x0030, 0x43EE, 0x3F00, 0x201F, 0x001E, 0xFFF6,
        0x202E, 0x42A7, 0x2007, 0xFFFA, 0x6002, 0x3D40, 0x0C40, 0x6606, 0x0026, 0x2D48, 0x2F01, 0x70FF,
        0x6004, 0x1880, 0x4A40, 0x0040, 0x002C, 0x2F08, 0x0011, 0xFFE4, 0x2140, 0x2640, 0xFFF2, 0x426E,
        0x4EB9, 0x3D7C, 0x0038, 0x000D, 0x6006, 0x422E, 0x203C, 0x670C, 0x2D68, 0x6608, 0x4A2E, 0x4AAE,
        0x002E, 0x4840, 0x225F, 0x2200, 0x670A, 0x3007, 0x4267, 0x0032, 0x2028, 0x0009, 0x487A, 0x0200,
        0x2F2B, 0x0005, 0x226E, 0x6602, 0xE580, 0x670E, 0x660A, 0x0050, 0x3E00, 0x660C, 0x2E00, 0xFFEE,
        0x206D, 0x2040, 0xFFE0, 0x5340, 0x6008, 0x0480, 0x0068, 0x0B7C, 0x4400, 0x41E8, 0x4841,
    ]
}
