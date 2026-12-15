import GraphiteCore

/// The Resource Manager's conversion between a resource map's big-endian
/// payloads and the bytes a program sees in a loaded handle.
public enum ResourceByteOrder {
    /// An application converter takes precedence over the standard layouts.
    /// Return false when no converter is registered for this resource.
    public typealias Flipper = (UnsafeMutableRawBufferPointer, Bool) -> Bool

    public static func loaded(_ bytes: [UInt8], type: FourCharCode, flipper: Flipper? = nil) -> [UInt8] {
        convert(bytes, type: type, reading: true, flipper: flipper)
    }

    public static func stored(_ bytes: [UInt8], type: FourCharCode, flipper: Flipper? = nil) -> [UInt8] {
        convert(bytes, type: type, reading: false, flipper: flipper)
    }

    private static func convert(_ bytes: [UInt8], type: FourCharCode, reading: Bool, flipper: Flipper?) -> [UInt8] {
        #if _endian(little)
        if let flipper, !bytes.isEmpty {
            var copy = bytes
            if copy.withUnsafeMutableBytes({ flipper($0, reading) }) { return copy }
        }
        // Apple event dispatch tables contain triples of 32-bit words
        // (event class, event ID and handler reference).
        if type == "aedt", bytes.count.isMultiple(of: 12) {
            var result = bytes
            for i in stride(from: 0, to: result.count, by: 4) {
                result.swapAt(i, i + 3)
                result.swapAt(i + 1, i + 2)
            }
            return result
        }
        // MBAR: the count and that many signed menu IDs. Leave any
        // application data after the list in its original byte order.
        guard type == "MBAR", bytes.count >= 2 else { return bytes }
        let high = reading ? 0 : 1
        let count = Int(bytes[high]) << 8 | Int(bytes[1 - high])
        guard count <= (bytes.count - 2) / 2 else { return bytes }
        var result = bytes
        for i in 0...count { result.swapAt(2 * i, 2 * i + 1) }
        return result
        #else
        return bytes
        #endif
    }
}
