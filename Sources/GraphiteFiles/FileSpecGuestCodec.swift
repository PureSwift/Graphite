import GraphiteBase

/// The 70-byte Classic guest representation of an FSSpec. Numeric fields are
/// big-endian and the 32-bit parent ID begins at byte 2, not a 4-byte boundary.
public enum FileSpecGuestCodec {
    public static let byteCount = 70

    /// Rejects truncated records and malformed Str63 lengths. Trailing bytes
    /// are ignored so a record can be decoded from a larger guest buffer.
    public static func decode(_ bytes: some Collection<UInt8>) throws(MacError) -> FileSpec {
        let data = Array(bytes.prefix(byteCount))
        guard data.count == byteCount, data[6] <= 63 else { throw .parameter }
        let volume = UInt16(data[0]) << 8 | UInt16(data[1])
        let parent = UInt32(data[2]) << 24 | UInt32(data[3]) << 16 | UInt32(data[4]) << 8 | UInt32(data[5])
        let length = Int(data[6])
        return FileSpec(volume: Int16(bitPattern: volume), parent: DirectoryID(parent),
                        name: PascalString(bytes: data[7 ..< 7 + length]))
    }

    /// Encodes a complete record and zero-fills unused Str63 storage.
    public static func encode(_ spec: FileSpec) throws(MacError) -> [UInt8] {
        let name = spec.name.bytes
        guard name.count <= 63 else { throw .parameter }
        let volume = UInt16(bitPattern: spec.volume)
        let parent = spec.parent.rawValue
        var result: [UInt8] = [UInt8(truncatingIfNeeded: volume >> 8), UInt8(truncatingIfNeeded: volume),
                               UInt8(truncatingIfNeeded: parent >> 24), UInt8(truncatingIfNeeded: parent >> 16),
                               UInt8(truncatingIfNeeded: parent >> 8), UInt8(truncatingIfNeeded: parent), UInt8(name.count)]
        result.append(contentsOf: name)
        result.append(contentsOf: repeatElement(0, count: 63 - name.count))
        return result
    }
}
