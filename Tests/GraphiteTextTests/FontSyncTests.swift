import Testing
import GraphiteCore
import GraphiteText

@Suite struct FontSyncTests {

    /// A table directory of tables with these checksums, each 10 bytes long.
    private static func directory(_ tables: [(String, UInt32)], technology: UInt32 = 0x0001_0000) -> [UInt8] {
        func bytes(_ value: UInt32) -> [UInt8] { [UInt8(value >> 24), UInt8(value >> 16 & 0xFF), UInt8(value >> 8 & 0xFF), UInt8(value & 0xFF)] }
        return bytes(technology) + [0, UInt8(tables.count)] + [UInt8](repeating: 0, count: 6)
            + tables.flatMap { Array($0.0.utf8) + bytes($0.1) + bytes(100) + bytes(10) }
    }

    private static func name(_ code: UInt16, _ text: String) -> FontNames.Record {
        .init(code: code, platform: 1, script: 0, language: 0, bytes: Array(text.utf8))
    }

    private static let names = FontNames(records: [name(0, "Copyright"), name(1, "Test"), name(4, "Test Bold"), name(6, "Test-Bold")])
    private static let tables: [(String, UInt32)] = [("cmap", 1), ("glyf", 2), ("head", 3), ("hmtx", 4), ("kern", 5)]
    private static let family = FontSyncReference.Family(name: Array("Test".utf8), script: 0, style: 1)
    private static let font = FontSyncReference(family: family, names: names, tableDirectory: directory(tables))

    @Test func aFontMatchesItself() {
        let found = Self.font.match(Self.font, options: .all)
        #expect(found.failed.isEmpty && found.error == nil)
        #expect(Self.font.match(Self.font).error == nil)
        // The copyright isn't one of a font's significant names.
        #expect(Self.font.names.records.map(\.code) == [1, 4, 6])
    }

    @Test func whatDiffersIsWhatFails() {
        func changed(_ tag: String) -> FontSyncReference {
            let tables = Self.tables.map { ($0.0, $0.0 == tag ? 99 : $0.1) }
            return FontSyncReference(family: Self.family, names: Self.names, tableDirectory: Self.directory(tables))
        }
        #expect(Self.font.match(changed("glyf")).failed == .glyphs)
        #expect(Self.font.match(changed("cmap")).failed == .encodings)
        #expect(Self.font.match(changed("kern")).failed == .kerning)
        #expect(Self.font.match(changed("hmtx")).failed == [.quickDrawMetrics, .atsuMetrics])
        #expect(Self.font.match(changed("hmtx")).error == .mismatch)
        #expect(Self.font.match(changed("hmtx"), options: [.names, .glyphs]).error == nil)
        let other = FontSyncReference(family: Self.family, names: Self.names, tableDirectory: Self.directory(Self.tables, technology: 0x4F54_544F))
        #expect(Self.font.match(other).failed == .technology)
        let renamed = FontNames(records: [Self.name(1, "Test"), Self.name(4, "Test Bold"), Self.name(6, "TestBold")])
        #expect(Self.font.match(.init(family: Self.family, names: renamed, tableDirectory: Self.directory(Self.tables))).failed == .printEncoding)
        #expect(Self.font.match(.init(family: nil, names: Self.names, tableDirectory: Self.directory(Self.tables))).failed == .names)
    }

    @Test func dataBothAreMissingMattersWhenAsked() {
        let bare = FontSyncReference(family: Self.family, names: Self.names, tableDirectory: nil)
        #expect(bare.match(bare, options: [.glyphs, .kerning]).error == nil)
        let strict = bare.match(bare, options: [.glyphs, .kerning, .missingDataIsMismatch])
        #expect(strict.failed == [.glyphs, .kerning] && strict.error == .insufficientData)
        #expect(bare.match(Self.font, options: [.glyphs, .missingDataIsMismatch]).error == .mismatch)
    }

    private func error(_ bytes: [UInt8]) -> FontSyncError? {
        do throws(FontSyncError) { _ = try FontSyncReference(flattened: bytes) } catch { return error }
        return nil
    }

    @Test func flattensAndUnflattens() throws {
        let bytes = Self.font.flattened
        #expect(bytes.prefix(4).reduce(0) { $0 << 8 | Int($1) } == bytes.count)
        #expect(try FontSyncReference(flattened: bytes) == Self.font)
        let bare = FontSyncReference(family: nil, names: FontNames(records: []), tableDirectory: nil)
        #expect(try FontSyncReference(flattened: bare.flattened) == bare)
        #expect(error(bytes + [0]) == .flattenedSize)
        #expect(error(Array(bytes.dropLast())) == .flattenedSize)
        #expect(error([]) == .flattenedSize)
        var later = bytes, foreign = bytes
        later[7] = 2
        foreign[8] = 0
        #expect(error(later) == .referenceVersion)
        #expect(error(foreign) == .invalidReference)
        // Cut short, with the size to go with it.
        var short = Array(bytes.prefix(40))
        short.replaceSubrange(0 ..< 4, with: [0, 0, 0, 40])
        #expect(error(short) == .invalidReference)
    }

    @Test func aProfileHoldsEachReferenceOnce() throws {
        let other = FontSyncReference(family: nil, names: Self.names, tableDirectory: Self.directory(Self.tables))
        var profile = FontSyncProfile()
        try profile.add(Self.font)
        try profile.add(other)
        #expect(throws: FontSyncError.duplicateReference) { try profile.add(Self.font) }
        #expect(try profile.reference(at: 1) == other)
        #expect(throws: FontSyncError.index) { try profile.reference(at: 2) }
        #expect(profile.matches(Self.font) == [0])
        #expect(profile.matches(Self.font, options: .glyphs) == [0, 1])
        #expect(try FontSyncProfile(flattened: profile.flattened) == profile)
        try profile.remove(Self.font)
        #expect(throws: FontSyncError.mismatch) { try profile.remove(Self.font) }
        #expect(throws: FontSyncError.index) { try profile.remove(at: 1) }
        try profile.remove(at: 0)
        #expect(profile.references.isEmpty)
        #expect(throws: FontSyncError.invalidProfile) { _ = try FontSyncProfile(flattened: [1, 2, 3]) }
    }
}
