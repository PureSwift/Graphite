// FontSync's font references and profiles (FontSync.h): a fingerprint of a
// font, to find out on another machine whether a font there is the same one,
// and a list of them.
//
// What a fingerprint is made of isn't documented beyond the names, the
// technology and checksums of the font's data for each match option. Here the
// checksums are of the font's table directory, which has each table's. A
// font that has a directory but no table for an option has no such data,
// which is the same in another font that has none; data is missing only from
// a font with no directory to tell by. A flattened reference and a profile
// are laid out as Graphite's own: those of a Mac can't be read.

import GraphiteCore

/// A FontSync result code.
public struct FontSyncError: Error, Hashable, Sendable {

    public var status: Int32

    public init(status: Int32) {
        self.status = status
    }

    public static var parameter: FontSyncError { FontSyncError(status: -50) }
    /// permErr: a profile opened only to be read.
    public static var permission: FontSyncError { FontSyncError(status: -54) }
    /// inputOutOfBounds.
    public static var index: FontSyncError { FontSyncError(status: -190) }
    public static var invalidReference: FontSyncError { FontSyncError(status: -29580) }
    public static var referenceVersion: FontSyncError { FontSyncError(status: -29581) }
    public static var invalidProfile: FontSyncError { FontSyncError(status: -29582) }
    public static var profileVersion: FontSyncError { FontSyncError(status: -29583) }
    public static var duplicateReference: FontSyncError { FontSyncError(status: -29584) }
    public static var mismatch: FontSyncError { FontSyncError(status: -29585) }
    public static var insufficientData: FontSyncError { FontSyncError(status: -29586) }
    public static var flattenedSize: FontSyncError { FontSyncError(status: -29587) }
    public static var nameNotFound: FontSyncError { FontSyncError(status: -29589) }
}

/// FNSMatchOptions: what has to be the same.
public struct FontSyncOptions: OptionSet, Hashable, Sendable {

    public var rawValue: UInt32

    public init(rawValue: UInt32) {
        self.rawValue = rawValue
    }

    public static var names: FontSyncOptions { FontSyncOptions(rawValue: 0x001) }
    public static var technology: FontSyncOptions { FontSyncOptions(rawValue: 0x002) }
    public static var glyphs: FontSyncOptions { FontSyncOptions(rawValue: 0x004) }
    public static var encodings: FontSyncOptions { FontSyncOptions(rawValue: 0x008) }
    public static var quickDrawMetrics: FontSyncOptions { FontSyncOptions(rawValue: 0x010) }
    public static var atsuMetrics: FontSyncOptions { FontSyncOptions(rawValue: 0x020) }
    public static var kerning: FontSyncOptions { FontSyncOptions(rawValue: 0x040) }
    public static var worldScriptLayout: FontSyncOptions { FontSyncOptions(rawValue: 0x080) }
    public static var advancedLayout: FontSyncOptions { FontSyncOptions(rawValue: 0x100) }
    public static var printEncoding: FontSyncOptions { FontSyncOptions(rawValue: 0x200) }
    /// Data that both fonts are missing is a mismatch too.
    public static var missingDataIsMismatch: FontSyncOptions { FontSyncOptions(rawValue: 0x8000_0000) }
    /// What FNSMatchDefaultsGet answers for a user who has chosen nothing.
    public static var all: FontSyncOptions { FontSyncOptions(rawValue: 0xFFFF_FFFF) }

    /// The options there are, in order.
    static var defined: [FontSyncOptions] { (0 ..< 10).map { FontSyncOptions(rawValue: 1 << $0) } }

    /// The tables an option is about.
    fileprivate var tables: [FourCharCode] {
        switch self {
        case .glyphs: ["glyf", "loca", "CFF ", "cvt ", "fpgm", "prep", "bdat", "bloc", "EBDT", "EBLC"]
        case .encodings: ["cmap"]
        case .quickDrawMetrics: ["head", "hhea", "hmtx", "hdmx"]
        case .atsuMetrics: ["head", "hhea", "hmtx", "vhea", "vmtx"]
        case .kerning: ["kern", "kerx"]
        case .worldScriptLayout: ["itl5"]
        case .advancedLayout: ["mort", "morx", "just", "opbd", "prop", "trak", "feat", "bsln", "lcar", "GDEF", "GSUB", "GPOS", "BASE", "JSTF"]
        default: []
        }
    }
}

public struct FontSyncReference: Hashable, Sendable {

    /// The one version of references, and of profiles.
    public static var version: UInt32 { 1 }

    /// The QuickDraw family a font is in.
    public struct Family: Hashable, Sendable {
        /// What GetFNum finds it by, in its script's encoding.
        public var name: [UInt8]
        public var script: Int16
        public var style: Int16

        public init(name: [UInt8], script: Int16, style: Int16) {
            self.name = name
            self.script = script
            self.style = style
        }
    }

    public let family: Family?
    /// The family, unique, full, version, PostScript and manufacturer names.
    public let names: FontNames
    /// The directory's first four bytes.
    let technology: UInt32?
    /// By the option's bits; none for a font with no directory.
    let checksums: [UInt32: UInt64]

    private static let recordedNames: Set<UInt16> = [1, 3, 4, 5, 6, 8]
    private static let postScriptName: UInt16 = 6

    /// A reference of a font with this table directory, as its file has it.
    public init(family: Family?, names: FontNames, tableDirectory: [UInt8]?) {
        self.family = family
        self.names = FontNames(records: names.records.filter { Self.recordedNames.contains($0.code) })
        guard let tableDirectory, let technology = SfntBytes(bytes: tableDirectory).u32(0) else {
            self.technology = nil
            checksums = [:]
            return
        }
        self.technology = technology
        let bytes = SfntBytes(bytes: tableDirectory)
        var entries: [FourCharCode: (checksum: UInt32, length: UInt32)] = [:]
        for index in 0 ..< Int(bytes.u16(4) ?? 0) {
            let at = 12 + index * 16
            guard let tag = bytes.u32(at), let checksum = bytes.u32(at + 4), let length = bytes.u32(at + 12) else { break }
            entries[FourCharCode(tag)] = (checksum, length)
        }
        var checksums: [UInt32: UInt64] = [:]
        for option in FontSyncOptions.defined where !option.tables.isEmpty {
            // FNV-1a of each table there is: its tag, checksum and length.
            var sum: UInt64 = 0xCBF2_9CE4_8422_2325
            for tag in option.tables {
                guard let entry = entries[tag] else { continue }
                for word in [tag.rawValue, entry.checksum, entry.length] {
                    for shift in [24, 16, 8, 0] as [UInt32] { sum = (sum ^ UInt64(word >> shift & 0xFF)) &* 0x100_0000_01B3 }
                }
            }
            checksums[option.rawValue] = sum
        }
        self.checksums = checksums
    }

    // MARK: Matching

    private enum Answer { case same, different, missing }

    private func compare<Data: Equatable>(_ one: Data?, _ two: Data?) -> Answer {
        if one == nil, two == nil { return .missing }
        return one == two ? .same : .different
    }

    private func names(_ isPrinting: Bool) -> [FontNames.Record]? {
        let found = names.records.filter { ($0.code == Self.postScriptName) == isPrinting }
        return found.isEmpty ? nil : found
    }

    private func compare(_ other: FontSyncReference, _ option: FontSyncOptions) -> Answer {
        switch option {
        case .names:
            guard family?.name == other.family?.name else { return .different }
            let answer = compare(names(false), other.names(false))
            return answer == .missing && family != nil ? .same : answer
        case .technology: return compare(technology, other.technology)
        case .printEncoding: return compare(names(true), other.names(true))
        default: return compare(checksums[option.rawValue], other.checksums[option.rawValue])
        }
    }

    /// FNSReferenceMatch: the options that don't match, and whether those are
    /// only for data that both fonts are missing. No options are all of them.
    public func match(_ other: FontSyncReference, options: FontSyncOptions = []) -> (failed: FontSyncOptions, error: FontSyncError?) {
        let options = options.isEmpty ? .all : options
        var failed: FontSyncOptions = [], isOnlyMissing = true
        for option in FontSyncOptions.defined where options.contains(option) {
            switch compare(other, option) {
            case .same: continue
            case .missing where !options.contains(.missingDataIsMismatch): continue
            case .missing: failed.insert(option)
            case .different:
                failed.insert(option)
                isOnlyMissing = false
            }
        }
        return (failed, failed.isEmpty ? nil : isOnlyMissing ? .insufficientData : .mismatch)
    }

    // MARK: Bytes

    private static let signature: [UInt8] = Array("Graphite".utf8)

    /// FNSReferenceFlatten.
    public var flattened: [UInt8] {
        var body = FontSyncWriter()
        body.bytes = Self.signature
        body.u32(family == nil ? 0 : 1)
        if let family {
            body.u16(UInt16(bitPattern: family.script))
            body.u16(UInt16(bitPattern: family.style))
            body.data(family.name)
        }
        body.u32(technology == nil ? 0 : 1)
        body.u32(technology ?? 0)
        body.u32(UInt32(checksums.count))
        for (option, sum) in checksums.sorted(by: { $0.key < $1.key }) {
            body.u32(option)
            body.u32(UInt32(sum >> 32))
            body.u32(UInt32(truncatingIfNeeded: sum))
        }
        body.u32(UInt32(names.records.count))
        for record in names.records {
            for value in [record.code, record.platform, record.script, record.language] { body.u16(value) }
            body.data(record.bytes)
        }
        var result = FontSyncWriter()
        result.u32(UInt32(body.bytes.count + 8))
        result.u32(Self.version)
        return result.bytes + body.bytes
    }

    /// FNSReferenceUnflatten: the bytes start with their own size.
    public init(flattened bytes: [UInt8]) throws(FontSyncError) {
        var reader = FontSyncReader(bytes, error: .flattenedSize)
        guard Int(try reader.u32()) == bytes.count else { throw .flattenedSize }
        guard try reader.u32() == Self.version else { throw .referenceVersion }
        reader.error = .invalidReference
        guard try reader.take(Self.signature.count) == Self.signature else { throw .invalidReference }
        if try reader.u32() != 0 {
            let script = Int16(bitPattern: try reader.u16()), style = Int16(bitPattern: try reader.u16())
            family = Family(name: try reader.data(), script: script, style: style)
        } else {
            family = nil
        }
        let hasDirectory = try reader.u32() != 0, technology = try reader.u32()
        self.technology = hasDirectory ? technology : nil
        var checksums: [UInt32: UInt64] = [:]
        for _ in 0 ..< (try reader.u32()) {
            let option = try reader.u32(), high = try reader.u32(), low = try reader.u32()
            checksums[option] = UInt64(high) << 32 | UInt64(low)
        }
        self.checksums = checksums
        var records: [FontNames.Record] = []
        for _ in 0 ..< (try reader.u32()) {
            let code = try reader.u16(), platform = try reader.u16(), script = try reader.u16(), language = try reader.u16()
            records.append(.init(code: code, platform: platform, script: script, language: language, bytes: try reader.data()))
        }
        names = FontNames(records: records)
        guard reader.isAtEnd else { throw .invalidReference }
    }
}

/// A font profile: the references of a set of fonts.
public struct FontSyncProfile: Hashable, Sendable {

    public private(set) var references: [FontSyncReference] = []

    public init() {}

    /// Throws for a reference that is in it already.
    public mutating func add(_ reference: FontSyncReference) throws(FontSyncError) {
        guard !references.contains(reference) else { throw .duplicateReference }
        references.append(reference)
    }

    public mutating func remove(_ reference: FontSyncReference) throws(FontSyncError) {
        guard let index = references.firstIndex(of: reference) else { throw .mismatch }
        references.remove(at: index)
    }

    public func reference(at index: UInt32) throws(FontSyncError) -> FontSyncReference {
        guard index < references.count else { throw .index }
        return references[Int(index)]
    }

    public mutating func remove(at index: UInt32) throws(FontSyncError) {
        guard index < references.count else { throw .index }
        references.remove(at: Int(index))
    }

    public mutating func removeAll() {
        references = []
    }

    /// The indices of the references that match one.
    public func matches(_ reference: FontSyncReference, options: FontSyncOptions = []) -> [UInt32] {
        references.indices.filter { references[$0].match(reference, options: options).error == nil }.map { UInt32($0) }
    }

    private static let signature: [UInt8] = Array("GraphiteProfile\0".utf8)

    /// What its file holds.
    public var flattened: [UInt8] {
        var writer = FontSyncWriter()
        writer.bytes = Self.signature
        writer.u32(FontSyncReference.version)
        writer.u32(UInt32(references.count))
        for reference in references { writer.data(reference.flattened) }
        return writer.bytes
    }

    public init(flattened bytes: [UInt8]) throws(FontSyncError) {
        var reader = FontSyncReader(bytes, error: .invalidProfile)
        guard try reader.take(Self.signature.count) == Self.signature else { throw .invalidProfile }
        guard try reader.u32() == FontSyncReference.version else { throw .profileVersion }
        for _ in 0 ..< (try reader.u32()) { references.append(try FontSyncReference(flattened: try reader.data())) }
    }
}

// MARK: - Bytes, big-endian

private struct FontSyncWriter {
    var bytes: [UInt8] = []
    mutating func u16(_ value: UInt16) { bytes += [UInt8(value >> 8), UInt8(value & 0xFF)] }
    mutating func u32(_ value: UInt32) { bytes += [UInt8(value >> 24), UInt8(value >> 16 & 0xFF), UInt8(value >> 8 & 0xFF), UInt8(value & 0xFF)] }
    mutating func data(_ data: [UInt8]) {
        u32(UInt32(data.count))
        bytes += data
    }
}

private struct FontSyncReader {
    private let bytes: SfntBytes
    private var at = 0
    /// What bytes that end too soon are.
    var error: FontSyncError

    init(_ bytes: [UInt8], error: FontSyncError) {
        self.bytes = SfntBytes(bytes: bytes)
        self.error = error
    }

    var isAtEnd: Bool { at == bytes.bytes.count }

    mutating func u16() throws(FontSyncError) -> UInt16 {
        guard let value = bytes.u16(at) else { throw error }
        at += 2
        return value
    }

    mutating func u32() throws(FontSyncError) -> UInt32 {
        guard let value = bytes.u32(at) else { throw error }
        at += 4
        return value
    }

    mutating func take(_ count: Int) throws(FontSyncError) -> [UInt8] {
        guard count <= bytes.bytes.count - at else { throw error }
        defer { at += count }
        return Array(bytes.bytes[at ..< at + count])
    }

    mutating func data() throws(FontSyncError) -> [UInt8] {
        guard let count = Int(exactly: try u32()) else { throw error }
        return try take(count)
    }
}
