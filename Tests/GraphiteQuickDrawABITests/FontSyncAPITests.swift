import Testing
import CQuickDraw
import GraphiteText
@testable import GraphiteQuickDrawABI

/// What a profile's file holds.
private final class File {
    var bytes: [UInt8] = []
    var isFull = false
    var closes = 0
}

private func file(_ refCon: UnsafeMutableRawPointer?) -> File { Unmanaged<File>.fromOpaque(refCon!).takeUnretainedValue() }

private let write: GraphiteFNSWriteProc = { refCon, bytes, size in
    if file(refCon).isFull { return -34 }
    file(refCon).bytes = Array(UnsafeRawBufferPointer(start: bytes, count: Int(size)))
    return 0
}

private let close: GraphiteFNSCloseProc = { refCon in
    file(refCon).closes += 1
    return 0
}

extension QuickDrawTests {

    @Suite struct FontSyncAPITests {

        private static let installed = InstalledFonts.shared
        private static let hasFont = !installed.catalog.members.isEmpty

        private func reference() throws -> OpaquePointer {
            let member = try #require(Self.installed.catalog.members.first { $0.font.path.hasSuffix(".ttf") } ?? Self.installed.catalog.members.first)
            var made: OpaquePointer?
            #expect(FNSReferenceCreate(Self.installed.reference(member.font), 0, &made) == 0)
            return try #require(made)
        }

        @Test func answersAsFontSync1() {
            var info = FNSSysInfo()
            info.iSysInfoVersion = 1
            FNSSysInfoGet(&info)
            #expect(info.oFeatures == 0 && info.oFontSyncVersion == 0x0100)
            #expect(info.oCurRefVersion == 1 && info.oMinRefVersion == 1 && info.oCurProfileVersion == 1 && info.oMinProfileVersion == 1)
            #expect(FNSEnabled() == boolean(true) && FNSMatchDefaultsGet() == 0xFFFF_FFFF)
        }

        @Test func wrongReferencesAreErrors() {
            var made: OpaquePointer?
            #expect(FNSReferenceCreate(.max, 0, &made) == FontManager.invalidFont)
            #expect(FNSReferenceCreate(1, 2, &made) == -29581)
            #expect(FNSReferenceCreateFromFamily(31999, 0, 0, &made, nil) == FontManager.invalidFontFamily)
            #expect(made == nil && FNSReferenceDispose(nil) == -29580)
            #expect(FNSReferenceCountNames(nil, nil) == -29580)
            #expect(FNSProfileClose(nil) == -29582)
            #expect(FNSReferenceUnflatten([1, 2, 3], 3, &made) == -29587)
        }

        @Test(.enabled(if: Self.hasFont)) func aReferenceFindsItsFont() throws {
            let one = try reference()
            defer { FNSReferenceDispose(one) }
            var size: UInt = 0, two: OpaquePointer?, failed: UInt32 = 9
            #expect(FNSReferenceFlattenedSize(one, &size) == 0 && size > 20)
            var bytes = [UInt8](repeating: 0, count: Int(size))
            #expect(FNSReferenceFlatten(one, &bytes, &size) == 0)
            #expect(FNSReferenceUnflatten(bytes, size, &two) == 0)
            #expect(FNSReferenceMatch(one, two, 0, &failed) == 0 && failed == 0)
            #expect(FNSReferenceDispose(two) == 0 && FNSReferenceDispose(two) == -29580)

            var family: Int16 = 0, style: Int16 = 0, font: UInt32 = 0, count: UInt = 0
            #expect(FNSReferenceMatchFonts(one, 0, 1, &font, &count) == 0 && count >= 1 && font != 0)
            var instance = FMFontFamilyInstance()
            #expect(FNSReferenceMatchFamilies(one, 0, 1, &instance, nil) == 0)
            var name = [UInt8](repeating: 0, count: 256), expected = name
            #expect(FNSReferenceGetFamilyInfo(one, &name, nil, &style) == 0 && name[0] > 0)
            GetFontName(instance.fontFamily, &expected)
            #expect(name == expected && style == instance.fontStyle)
            GetFNum(name, &family)
            #expect(family == instance.fontFamily)

            var actual: Int16 = 9
            #expect(FNSReferenceCreateFromFamily(family, style, 1, &two, &actual) == 0 && actual == style)
            #expect(FNSReferenceDispose(two) == 0)
        }

        @Test(.enabled(if: Self.hasFont)) func aReferenceHasNames() throws {
            let one = try reference()
            defer { FNSReferenceDispose(one) }
            var count: UInt = 0, length: UInt = 0, index: UInt = 99, code: UInt32 = 0
            #expect(FNSReferenceCountNames(one, &count) == 0 && count > 0)
            var name = [CChar](repeating: 0, count: 256)
            let any = UInt32.max
            #expect(FNSReferenceFindName(one, 4, any, any, any, 256, &name, &length, &index) == 0 && length > 2 && index < count)
            var start = [CChar](repeating: 0, count: 3), whole: UInt = 0
            #expect(FNSReferenceGetIndName(one, index, 2, &start, &whole, &code, nil, nil, nil) == 0)
            #expect(code == 4 && whole == length && start == [name[0], name[1], 0])
            #expect(FNSReferenceGetIndName(one, count, 0, nil, nil, nil, nil, nil, nil) == -190)
            #expect(FNSReferenceFindName(one, 77, any, any, any, 0, nil, nil, nil) == -29589)
        }

        @Test(.enabled(if: Self.hasFont)) func aProfileWritesItsFile() throws {
            let one = try reference(), file = File()
            defer { FNSReferenceDispose(one) }
            let refCon = Unmanaged.passUnretained(file).toOpaque()
            var profile: OpaquePointer?, count: UInt = 9, index: UInt32 = 9, found: OpaquePointer?
            #expect(GraphiteFNSProfileMake(nil, 0, 2, write, close, refCon, &profile) == -29583)
            #expect(GraphiteFNSProfileMake(nil, 0, 0, write, close, refCon, &profile) == 0)
            #expect(FNSProfileMatchReference(profile, one, 0, 1, &index, &count) == -29585 && count == 0)
            #expect(FNSProfileAddReference(profile, one) == 0)
            #expect(FNSProfileAddReference(profile, one) == -29584)
            #expect(FNSProfileAddReference(profile, nil) == -29580)
            #expect(FNSProfileMatchReference(profile, one, 0, 1, &index, &count) == 0 && count == 1 && index == 0)
            #expect(FNSProfileGetIndReference(profile, 1, &found) == -190)
            #expect(FNSProfileGetIndReference(profile, 0, &found) == 0)
            #expect(FNSReferenceMatch(one, found, 0, nil) == 0 && FNSReferenceDispose(found) == 0)

            // The file is what a profile opened to be read has.
            var reading: OpaquePointer?
            #expect(GraphiteFNSProfileMake(file.bytes, UInt(file.bytes.count), 0, nil, nil, nil, &reading) == 0)
            #expect(FNSProfileCountReferences(reading, &count) == 0 && count == 1)
            #expect(FNSProfileClear(reading) == -54)
            #expect(FNSProfileClose(reading) == 0)

            // What can't be written isn't changed.
            file.isFull = true
            #expect(FNSProfileClear(profile) == -34)
            file.isFull = false
            #expect(FNSProfileCountReferences(profile, &count) == 0 && count == 1)
            #expect(FNSProfileCompact(profile) == 0)
            #expect(FNSProfileRemoveReference(profile, one) == 0)
            #expect(FNSProfileRemoveIndReference(profile, 0) == -190)
            #expect(FNSProfileClose(profile) == 0 && file.closes == 1)
        }
    }

    @Suite struct ColorMatchingAPITests {

        @Test func theSystemProfileMatchesItself() {
            var match: OpaquePointer?
            #expect(NCMBeginMatching(nil, nil, &match) == 0 && match != nil)
            let profile = match
            CMEndMatching(match)
            #expect(NCMBeginMatching(profile, nil, &match) == -170 && match == nil)
            #expect(NCMUseProfileComment(nil, 0) == -170)
        }
    }
}
