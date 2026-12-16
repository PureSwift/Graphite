// Reading and writing the fields of one atom. A read past the atom's end
// says which atom was cut short.

import struct Foundation.Data
import GraphiteCore

struct FieldReader {

    let type: FourCharCode
    var reader: BigEndianReader

    init(_ atom: Atom) {
        type = atom.type
        reader = BigEndianReader(atom.data)
    }

    mutating func read<T: FixedWidthInteger>(_ kind: T.Type = T.self) throws(MovieFileError) -> T {
        do { return try reader.read(T.self) } catch { throw .truncated(type) }
    }

    mutating func code() throws(MovieFileError) -> FourCharCode {
        FourCharCode(rawValue: try read(UInt32.self))
    }

    mutating func bytes(_ count: Int) throws(MovieFileError) -> Data {
        do { return try reader.readBytes(count) } catch { throw .truncated(type) }
    }

    mutating func skip(_ count: Int) throws(MovieFileError) {
        _ = try bytes(count)
    }

    mutating func rest() -> Data {
        (try? reader.readBytes(reader.remaining)) ?? Data()
    }

    /// The version and flags that start most of a movie's atoms.
    mutating func versionAndFlags() throws(MovieFileError) -> (version: UInt8, flags: UInt32) {
        let word = try read(UInt32.self)
        return (UInt8(word >> 24), word & 0xFF_FFFF)
    }

    /// A time or duration: 64 bits in version 1 of an atom, else 32.
    mutating func time(_ version: UInt8) throws(MovieFileError) -> UInt64 {
        version == 1 ? try read(UInt64.self) : UInt64(try read(UInt32.self))
    }

    /// A table's count, checked against the bytes there are for entries of `size` bytes, so that a count
    /// that lies can't ask for memory.
    mutating func count(entrySize size: Int) throws(MovieFileError) -> Int {
        let count = try read(UInt32.self)
        guard UInt64(count) * UInt64(size) <= UInt64(reader.remaining) else { throw .truncated(type) }
        return Int(count)
    }

    mutating func matrix() throws(MovieFileError) -> MovieMatrix {
        var values: [Int32] = []
        for _ in 0 ..< 9 { values.append(try read(Int32.self)) }
        return MovieMatrix(values: values)
    }
}

extension BigEndianWriter {

    mutating func write(versionAndFlags version: UInt8, _ flags: UInt32 = 0) {
        write(UInt32(version) << 24 | flags & 0xFF_FFFF)
    }

    mutating func write(time: UInt64, version: UInt8) {
        if version == 1 { write(time) } else { write(UInt32(truncatingIfNeeded: time)) }
    }

    mutating func write(_ matrix: MovieMatrix) {
        for value in matrix.values { write(value) }
    }
}

/// An atom of the fields `body` writes.
func atom(_ type: FourCharCode, _ body: (inout BigEndianWriter) -> Void) -> Atom {
    var writer = BigEndianWriter()
    body(&writer)
    return Atom(type, data: Data(writer.bytes))
}
