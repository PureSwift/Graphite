// Classic atoms (QuickTime File Format, "Atoms"): a 32-bit size, a type and
// contents, which for some types are more atoms. A size of 1 is followed by
// a 64-bit size, and one of 0 runs to the end of what holds the atom.

import struct Foundation.Data
import GraphiteCore

/// What's wrong with a movie's bytes.
public enum MovieFileError: Error, Hashable, Sendable {
    /// An atom says it is smaller than its header, or larger than what holds it.
    case invalidAtom(type: FourCharCode, offset: Int)
    /// Atoms nested further than any movie's are.
    case nestedTooDeep
    /// An atom ends before the fields it has to have.
    case truncated(FourCharCode)
    /// A movie, track or media without an atom it has to have.
    case missing(FourCharCode)
    /// A table that contradicts itself or another.
    case invalidSampleTable
    /// A movie whose header is compressed ('cmov'), which isn't read yet.
    case compressedMovie

    /// The Movie Toolbox's result code nearest to it.
    public var macError: MacError {
        switch self {
        case .missing("moov"): MacError(-2048) // noMovieFound
        case .invalidSampleTable: MacError(-2011) // invalidSampleTable
        case .compressedMovie: .unimplemented
        default: MacError(-2010) // invalidMovie
        }
    }
}

/// An atom: its type, and either its bytes or the atoms it holds.
public struct Atom: Hashable, Sendable {

    public enum Content: Hashable, Sendable {
        case data(Data)
        case atoms([Atom])
    }

    public var type: FourCharCode
    public var content: Content

    public init(_ type: FourCharCode, data: Data) {
        self.type = type
        content = .data(data)
    }

    public init(_ type: FourCharCode, atoms: [Atom]) {
        self.type = type
        content = .atoms(atoms)
    }

    /// The bytes after the header, of an atom that holds no atoms.
    public var data: Data {
        if case .data(let data) = content { return data }
        return Data()
    }

    public var atoms: [Atom] {
        if case .atoms(let atoms) = content { return atoms }
        return []
    }

    /// The first atom of a type held by this one.
    public func first(_ type: FourCharCode) -> Atom? {
        atoms.first { $0.type == type }
    }

    /// The types whose contents are atoms, as far as a movie's header goes.
    static let containers: Set<FourCharCode> = [
        "moov", "trak", "mdia", "minf", "stbl", "dinf", "edts", "udta", "tref", "clip", "matt", "gmhd", "mvex",
    ]

    static var maximumDepth: Int { 16 }

    // MARK: Reading

    /// Where an atom is in a file, without reading what's in it.
    public struct Header: Hashable, Sendable {
        public var type: FourCharCode
        /// The offset of the atom's contents.
        public var contentOffset: Int
        public var contentCount: Int
        /// The offset after the atom.
        public var end: Int { contentOffset + contentCount }
    }

    /// The atoms one after another in bytes, as a file's top level: the media data is skipped, not copied.
    /// Fewer than eight bytes at the end, such as the zero that ends user data, are left over.
    public static func headers(in bytes: Data) throws(MovieFileError) -> [Header] {
        var headers: [Header] = []
        var reader = BigEndianReader(bytes)
        while reader.remaining >= 8 {
            let start = reader.offset
            guard let size32 = try? reader.read(UInt32.self), let type = try? reader.readFourCharCode() else { break }
            var size = UInt64(size32)
            if size32 == 1 {
                guard let size64 = try? reader.read(UInt64.self) else { throw .invalidAtom(type: type, offset: start) }
                size = size64
            } else if size32 == 0 {
                size = UInt64(reader.count - start)
            }
            let header = reader.offset - start
            guard size >= UInt64(header), size <= UInt64(reader.count - start) else {
                throw .invalidAtom(type: type, offset: start)
            }
            headers.append(Header(type: type, contentOffset: reader.offset, contentCount: Int(size) - header))
            try? reader.seek(to: start + Int(size))
        }
        return headers
    }

    /// The atoms in bytes, with the atoms in the ones that hold atoms.
    public static func parse(_ bytes: Data) throws(MovieFileError) -> [Atom] {
        try parse(bytes, depth: 0)
    }

    private static func parse(_ bytes: Data, depth: Int) throws(MovieFileError) -> [Atom] {
        guard depth < maximumDepth else { throw .nestedTooDeep }
        var atoms: [Atom] = []
        for header in try headers(in: bytes) {
            let content = bytes[bytes.startIndex + header.contentOffset ..< bytes.startIndex + header.end]
            atoms.append(containers.contains(header.type)
                ? Atom(header.type, atoms: try parse(content, depth: depth + 1))
                : Atom(header.type, data: content))
        }
        return atoms
    }

    // MARK: Writing

    /// The atom's bytes, header and contents, with a 64-bit size only if it needs one.
    public func serialized() -> [UInt8] {
        var writer = BigEndianWriter()
        write(to: &writer)
        return writer.bytes
    }

    func write(to writer: inout BigEndianWriter) {
        let start = writer.count
        writer.write(UInt32(0))
        writer.write(type)
        switch content {
        case .data(let data): writer.write(bytes: data)
        case .atoms(let atoms): for atom in atoms { atom.write(to: &writer) }
        }
        let size = writer.count - start
        if let size32 = UInt32(exactly: size) {
            writer.set(size32, at: start)
        } else {
            var long = BigEndianWriter(capacity: size + 8)
            long.write(UInt32(1))
            long.write(type)
            long.write(UInt64(size + 8))
            long.write(bytes: writer.bytes[(start + 8)...])
            var whole = BigEndianWriter(capacity: start + long.count)
            whole.write(bytes: writer.bytes[..<start])
            whole.write(bytes: long.bytes)
            writer = whole
        }
    }
}
