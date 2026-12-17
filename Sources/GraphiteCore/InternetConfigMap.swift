// Internet Config's table of file mappings, the value of its "Mapping"
// preference: which type, creator and MIME type go with a file's extension.
// The answers are macOS 27's (ReferenceTests/Carbon/
// InternetConfig-macos-27.0.1-arm64.txt).

/// ICMapEntry: one kind of file.
public struct InternetConfigMapEntry: Hashable, Sendable {

    /// ICMapEntryFlags.
    public struct Flags: OptionSet, Hashable, Sendable {
        public let rawValue: UInt32
        public init(rawValue: UInt32) { self.rawValue = rawValue }

        public static var binary: Flags { Flags(rawValue: 1 << 0) }
        public static var resourceFork: Flags { Flags(rawValue: 1 << 1) }
        public static var dataFork: Flags { Flags(rawValue: 1 << 2) }
        public static var post: Flags { Flags(rawValue: 1 << 3) }
        /// Not for files that arrive, which are looked up by name.
        public static var notIncoming: Flags { Flags(rawValue: 1 << 4) }
        /// Not for files that are sent, which are looked up by type.
        public static var notOutgoing: Flags { Flags(rawValue: 1 << 5) }
    }

    public var version: Int16
    public var fileType: FourCharCode
    public var fileCreator: FourCharCode
    public var postCreator: FourCharCode
    public var flags: Flags
    /// With its period: ".txt".
    public var fileExtension: PascalString
    public var creatorName: PascalString
    public var postName: PascalString
    public var mimeType: PascalString
    public var name: PascalString

    public init(version: Int16 = 0, fileType: FourCharCode, fileCreator: FourCharCode, postCreator: FourCharCode = FourCharCode(0),
                flags: Flags = [], fileExtension: PascalString, creatorName: PascalString = PascalString(),
                postName: PascalString = PascalString(), mimeType: PascalString = PascalString(), name: PascalString = PascalString()) {
        self.version = version
        self.fileType = fileType
        self.fileCreator = fileCreator
        self.postCreator = postCreator
        self.flags = flags
        self.fileExtension = fileExtension
        self.creatorName = creatorName
        self.postName = postName
        self.mimeType = mimeType
        self.name = name
    }

    /// kICMapFixedLength: the bytes before the strings.
    public static var fixedLength: Int { 22 }

    /// The entry's totalLength: its size in a table.
    public var totalLength: Int {
        Self.fixedLength + [fileExtension, creatorName, postName, mimeType, name].reduce(0) { $0 + $1.count + 1 }
    }
}

/// A table: entries one after another, each with its strings packed. An
/// entry is known by its position, the offset of its first byte. Numbers are
/// in the program's own byte order, as the record in its memory is.
public struct InternetConfigMap: Hashable, Sendable {

    /// The preference the user's table is in (kICMapping).
    public static var key: PascalString { PascalString(bytes: "Mapping".utf8) }

    public private(set) var bytes: [UInt8]
    public let isBigEndian: Bool

    public init(bytes: [UInt8] = [], isBigEndian: Bool) {
        self.bytes = bytes
        self.isBigEndian = isBigEndian
    }

    // MARK: Entries by position

    /// Each entry's position, then icPrefDataErr if what follows them isn't
    /// an entry. (macOS counts an entry cut short; here it is bad data, as
    /// reading it would pass the table's end.)
    public func positions() throws(MacError) -> [Int] {
        let (positions, error) = walk()
        if let error { throw error }
        return positions
    }

    /// ICCountMapEntries: how many entries are whole, with the error, if any,
    /// that stopped the count.
    public var count: (entries: Int, error: MacError?) {
        let (positions, error) = walk()
        return (positions.count, error)
    }

    /// ICGetIndMapEntry's position, the first entry at 1; paramErr for an
    /// index the table doesn't have.
    public func position(at index: Int) throws(MacError) -> Int {
        let positions = walk().positions
        guard index > 0, index <= positions.count else { throw .parameter }
        return positions[index - 1]
    }

    /// ICGetMapEntry: paramErr for a position outside the table,
    /// icPrefDataErr where there is no whole entry.
    public func entry(at position: Int) throws(MacError) -> InternetConfigMapEntry {
        let range = try range(at: position)
        var offset = position + Int(Int16(truncatingIfNeeded: number(at: position + 2, count: 2)))
        guard offset >= position + InternetConfigMapEntry.fixedLength else { throw .preferenceData }
        var strings: [PascalString] = []
        for _ in 0..<5 {
            guard offset < range.upperBound, offset + 1 + Int(bytes[offset]) <= range.upperBound else { throw .preferenceData }
            strings.append(PascalString(lengthPrefixed: bytes[offset...]))
            offset += 1 + Int(bytes[offset])
        }
        return InternetConfigMapEntry(version: Int16(truncatingIfNeeded: number(at: position + 4, count: 2)),
                                      fileType: FourCharCode(number(at: position + 6, count: 4)),
                                      fileCreator: FourCharCode(number(at: position + 10, count: 4)),
                                      postCreator: FourCharCode(number(at: position + 14, count: 4)),
                                      flags: .init(rawValue: number(at: position + 18, count: 4)),
                                      fileExtension: strings[0], creatorName: strings[1], postName: strings[2],
                                      mimeType: strings[3], name: strings[4])
    }

    /// ICSetMapEntry: the entry at the position becomes this one.
    public mutating func set(_ entry: InternetConfigMapEntry, at position: Int) throws(MacError) {
        bytes.replaceSubrange(try range(at: position), with: packed(entry))
    }

    /// ICDeleteMapEntry.
    public mutating func remove(at position: Int) throws(MacError) {
        bytes.removeSubrange(try range(at: position))
    }

    /// ICAddMapEntry: at the end.
    public mutating func append(_ entry: InternetConfigMapEntry) {
        bytes += packed(entry)
    }

    // MARK: Matching

    /// ICMapEntriesFilename: the entry for a file that arrives, the one with
    /// the longest extension the name ends with, in any case, and the first
    /// of those. paramErr for an empty name, icPrefNotFoundErr if none suits.
    public func position(forIncoming name: PascalString) throws(MacError) -> Int {
        guard !name.isEmpty else { throw .parameter }
        return try best { entry in
            guard !entry.flags.contains(.notIncoming), let length = Self.match(name, entry.fileExtension), length > 0 else { return nil }
            return (length, 0)
        }
    }

    /// ICMapEntriesTypeCreator: the entry for a file that is sent: one of its
    /// type, and of those the longest extension the name ends with, then the
    /// file's creator, then the first. The name may be empty.
    public func position(forOutgoing type: FourCharCode, creator: FourCharCode, name: PascalString = PascalString()) throws(MacError) -> Int {
        try best { entry in
            guard !entry.flags.contains(.notOutgoing), entry.fileType == type else { return nil }
            return (Self.match(name, entry.fileExtension) ?? 0, entry.fileCreator == creator ? 1 : 0)
        }
    }

    /// The first entry of the highest score, of those that have one.
    private func best(_ score: (InternetConfigMapEntry) -> (Int, Int)?) throws(MacError) -> Int {
        var found: (position: Int, score: (Int, Int))?
        for position in try positions() {
            guard let score = score(try entry(at: position)) else { continue }
            if let found, found.score >= score { continue }
            found = (position, score)
        }
        guard let found else { throw .preferenceNotFound }
        return found.position
    }

    /// The extension's length if the name ends with it.
    private static func match(_ name: PascalString, _ fileExtension: PascalString) -> Int? {
        guard name.count >= fileExtension.count,
              PascalString(bytes: name.bytes.suffix(fileExtension.count)).isEqualIgnoringCase(fileExtension) else { return nil }
        return fileExtension.count
    }

    // MARK: Bytes

    private func walk() -> (positions: [Int], error: MacError?) {
        var positions: [Int] = [], position = 0
        while position < bytes.count {
            do throws(MacError) {
                let range = try range(at: position)
                positions.append(position)
                position = range.upperBound
            } catch {
                return (positions, error)
            }
        }
        return (positions, nil)
    }

    private func range(at position: Int) throws(MacError) -> Range<Int> {
        guard position >= 0, position < bytes.count else { throw .parameter }
        guard bytes.count - position >= InternetConfigMapEntry.fixedLength else { throw .preferenceData }
        let length = Int(Int16(truncatingIfNeeded: number(at: position, count: 2)))
        guard length >= InternetConfigMapEntry.fixedLength, length <= bytes.count - position else { throw .preferenceData }
        return position..<position + length
    }

    private func number(at offset: Int, count: Int) -> UInt32 {
        let field = bytes[offset..<offset + count]
        return isBigEndian ? field.reduce(0) { $0 << 8 | UInt32($1) } : field.reversed().reduce(0) { $0 << 8 | UInt32($1) }
    }

    private func packed(_ entry: InternetConfigMapEntry) -> [UInt8] {
        var packed: [UInt8] = []
        func write(_ value: UInt32, _ count: Int) {
            let field = (0..<count).map { UInt8(truncatingIfNeeded: value >> UInt32(8 * $0)) }
            packed += isBigEndian ? field.reversed() : field
        }
        write(UInt32(entry.totalLength), 2)
        write(UInt32(InternetConfigMapEntry.fixedLength), 2)
        write(UInt32(UInt16(bitPattern: entry.version)), 2)
        write(entry.fileType.rawValue, 4)
        write(entry.fileCreator.rawValue, 4)
        write(entry.postCreator.rawValue, 4)
        write(entry.flags.rawValue, 4)
        for string in [entry.fileExtension, entry.creatorName, entry.postName, entry.mimeType, entry.name] { packed += string.lengthPrefixed }
        return packed
    }
}
