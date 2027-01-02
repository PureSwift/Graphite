// The Translation Manager's two resources (Inside Macintosh: More Macintosh
// Toolbox, 7-52 and 7-53). 'open' lists the file types an application opens
// by itself, in order of preference. 'kind' gives the kind strings shown for
// an application's documents, by file type. Each names its application by
// signature, so it may be in another file than the application's own.

import protocol Foundation.ContiguousBytes
import GraphiteCore

public struct OpenResource: Hashable, Sendable {

    public static var resourceType: FourCharCode { "open" }

    /// The most types the Translation Manager reports for one application.
    public static var maximumReportedTypes: Int { 64 }

    /// The application's signature.
    public var signature: FourCharCode

    /// The file types it opens, the preferred first.
    public var fileTypes: [FourCharCode]

    public init(signature: FourCharCode, fileTypes: [FourCharCode]) {
        self.signature = signature
        self.fileTypes = fileTypes
    }

    /// mapReadErr if the bytes end early.
    public init(bytes: some ContiguousBytes) throws(MacError) {
        var reader = BigEndianReader(bytes)
        do {
            signature = try reader.readFourCharCode()
            try reader.skip(2)
            let count = Int(try reader.read(UInt16.self))
            var types: [FourCharCode] = []
            types.reserveCapacity(count)
            for _ in 0 ..< count { types.append(try reader.readFourCharCode()) }
            fileTypes = types
        } catch {
            throw .mapRead
        }
    }

    public var bytes: [UInt8] {
        var writer = BigEndianWriter()
        writer.write(signature)
        writer.writeZeros(2)
        writer.write(UInt16(truncatingIfNeeded: fileTypes.count))
        for type in fileTypes { writer.write(type) }
        return writer.bytes
    }

    /// The list as GetFileTypesThatAppCanNativelyOpen gives it: the first 64
    /// types, with a zero after them when there are fewer.
    public var reportedTypes: [FourCharCode] {
        let listed = Array(fileTypes.prefix(Self.maximumReportedTypes))
        return listed.count < Self.maximumReportedTypes ? listed + [FourCharCode(rawValue: 0)] : listed
    }
}

public struct KindResource: Hashable, Sendable {

    public static var resourceType: FourCharCode { "kind" }

    /// The file type whose string is the application's name and no kind.
    public static var applicationName: FourCharCode { "apnm" }

    public struct Entry: Hashable, Sendable {
        public var fileType: FourCharCode
        public var string: PascalString

        public init(fileType: FourCharCode, string: PascalString) {
            self.fileType = fileType
            self.string = string
        }
    }

    /// The application's signature.
    public var signature: FourCharCode

    /// The Script Manager's region code of the strings: 0 for the United States.
    public var region: Int16

    public var entries: [Entry]

    public init(signature: FourCharCode, region: Int16 = 0, entries: [Entry]) {
        self.signature = signature
        self.region = region
        self.entries = entries
    }

    /// mapReadErr if the bytes end early.
    public init(bytes: some ContiguousBytes) throws(MacError) {
        var reader = BigEndianReader(bytes)
        do {
            signature = try reader.readFourCharCode()
            region = Int16(bitPattern: try reader.read(UInt16.self))
            try reader.skip(2)
            let count = Int(try reader.read(UInt16.self))
            var read: [Entry] = []
            read.reserveCapacity(count)
            for _ in 0 ..< count {
                let type = try reader.readFourCharCode()
                read.append(Entry(fileType: type, string: try reader.readPascalString()))
                reader.align(to: 2)
            }
            entries = read
        } catch {
            throw .mapRead
        }
    }

    public var bytes: [UInt8] {
        var writer = BigEndianWriter()
        writer.write(signature)
        writer.write(UInt16(bitPattern: region))
        writer.writeZeros(2)
        writer.write(UInt16(truncatingIfNeeded: entries.count))
        for entry in entries {
            writer.write(entry.fileType)
            writer.write(bytes: entry.string.lengthPrefixed)
            writer.align(to: 2)
        }
        return writer.bytes
    }

    /// The application's name, if the resource gives it.
    public var applicationName: PascalString? {
        entries.first { $0.fileType == Self.applicationName }?.string
    }

    /// The kind string of a document of this application: the one listed for
    /// its type, else the application's name and `suffix`, as the Finder
    /// names the documents of an application ("SurfWriter document"), cut to
    /// `limit` bytes. Nil when the resource has neither.
    public func kindString(fileType: FourCharCode, suffix: PascalString = PascalString(bytes: Array(" document".utf8)),
                           limit: Int = 63) -> PascalString? {
        if fileType != Self.applicationName, let listed = entries.first(where: { $0.fileType == fileType }) {
            return PascalString(bytes: listed.string.bytes.prefix(limit))
        }
        guard let name = applicationName else { return nil }
        return PascalString(bytes: (name.bytes + suffix.bytes).prefix(limit))
    }
}
