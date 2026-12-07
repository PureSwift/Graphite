// The bytes a picture is parsed from: all of them at hand, or pulled as they
// are wanted, for a picture a program reads from a file a piece at a time, or
// holds where its length is not known.

import struct Foundation.Data
import GraphiteCore

struct PictureReader {

    /// What has been pulled so far, from the picture's first byte.
    private var bytes: [UInt8]

    /// The next `count` bytes, or nil when there are no more.
    private let pull: ((_ count: Int) -> [UInt8]?)?

    private(set) var offset = 0

    /// The most a picture is read to, so that a malformed one ends.
    private static let limit = 1 << 26

    init(_ bytes: [UInt8]) {
        self.bytes = bytes
        pull = nil
    }

    init(pulling pull: @escaping (_ count: Int) -> [UInt8]?) {
        bytes = []
        self.pull = pull
    }

    mutating func readBytes(_ count: Int) throws(MacError) -> [UInt8] {
        guard count >= 0, count <= Self.limit - offset else { throw .parameter }
        let end = offset + count
        if end > bytes.count {
            guard let pull, let more = pull(end - bytes.count), more.count == end - bytes.count else { throw .parameter }
            bytes += more
        }
        defer { offset = end }
        return Array(bytes[offset ..< end])
    }

    mutating func read<T: FixedWidthInteger>(_ type: T.Type = T.self) throws(MacError) -> T {
        try readBytes(MemoryLayout<T>.size).reduce(0) { $0 << 8 | T(truncatingIfNeeded: $1) }
    }

    mutating func skip(_ count: Int) throws(MacError) {
        _ = try readBytes(count)
    }

    /// A reader of the next `count` bytes, which this one moves past.
    mutating func subreader(_ count: Int) throws(MacError) -> BigEndianReader {
        BigEndianReader(Data(try readBytes(count)))
    }

    /// A record which starts with its own size, of at least `minimum` bytes.
    mutating func sizedRecord(minimum: Int) throws(MacError) -> [UInt8] {
        let head = try readBytes(2)
        let size = Int(head[0]) << 8 | Int(head[1])
        return head + (try readBytes(max(minimum, size) - 2))
    }
}
