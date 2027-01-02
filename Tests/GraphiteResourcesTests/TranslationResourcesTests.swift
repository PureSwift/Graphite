import struct Foundation.Data
import Testing
import GraphiteCore
import GraphiteResources

@Suite struct TranslationResourcesTests {

    private func pascal(_ text: String) -> PascalString { PascalString(bytes: Array(text.utf8)) }

    @Test func openResources() throws {
        // 'ttxt', filler, three types.
        let bytes: [UInt8] = Array("ttxt".utf8) + [0, 0, 0, 3] + Array("ttroPICTTEXT".utf8)
        let resource = try OpenResource(bytes: bytes)
        #expect(resource == OpenResource(signature: "ttxt", fileTypes: ["ttro", "PICT", "TEXT"]))
        #expect(resource.bytes == bytes)
        #expect(try OpenResource(bytes: Data([9] + bytes)[1...]) == resource)
        #expect(resource.reportedTypes == ["ttro", "PICT", "TEXT", FourCharCode(rawValue: 0)])
        #expect(throws: MacError.mapRead) { try OpenResource(bytes: Array(bytes.dropLast())) }
        #expect(throws: MacError.mapRead) { try OpenResource(bytes: [UInt8]()) }
        #expect(try OpenResource(bytes: Array("none".utf8) + [0, 0, 0, 0]).reportedTypes == [FourCharCode(rawValue: 0)])
    }

    @Test func openResourcesReportAtMostSixtyFourTypes() {
        let many = (0 ..< 70).map { FourCharCode(rawValue: 0x5430_3030 + UInt32($0)) }
        #expect(OpenResource(signature: "many", fileTypes: many).reportedTypes == Array(many.prefix(64)))
        let full = OpenResource(signature: "full", fileTypes: Array(many.prefix(64)))
        #expect(full.reportedTypes.count == 64)
        #expect(OpenResource(signature: "less", fileTypes: Array(many.prefix(63))).reportedTypes.count == 64)
        #expect(OpenResource(signature: "less", fileTypes: Array(many.prefix(63))).reportedTypes.last == FourCharCode(rawValue: 0))
    }

    @Test func kindResources() throws {
        // 'WAVE', region 0, filler, two entries: an even string needs an
        // alignment byte after it, an odd one none.
        let bytes: [UInt8] = Array("WAVE".utf8) + [0, 0, 0, 0, 0, 2]
            + Array("apnm".utf8) + [4] + Array("Surf".utf8) + [0]
            + Array("SWTD".utf8) + [3] + Array("txt".utf8)
        let resource = try KindResource(bytes: bytes)
        #expect(resource == KindResource(signature: "WAVE", entries: [
            .init(fileType: "apnm", string: pascal("Surf")), .init(fileType: "SWTD", string: pascal("txt")),
        ]))
        #expect(resource.bytes == bytes)
        #expect(try KindResource(bytes: Data([1, 2] + bytes)[2...]) == resource)
        #expect(resource.applicationName == pascal("Surf"))
        #expect(throws: MacError.mapRead) { try KindResource(bytes: Array(bytes.dropLast(2))) }
    }

    @Test func kindResourcesKeepTheirRegion() throws {
        let french = KindResource(signature: "WAVE", region: 1, entries: [.init(fileType: "SWTD", string: pascal("texte"))])
        #expect(french.bytes[4 ..< 6] == [0, 1])
        #expect(try KindResource(bytes: french.bytes) == french)
    }

    @Test func kindStrings() {
        let named = KindResource(signature: "WAVE", entries: [
            .init(fileType: "apnm", string: pascal("SurfSoft Works")), .init(fileType: "SWTD", string: pascal("SurfSoft Works text document")),
        ])
        #expect(named.kindString(fileType: "SWTD") == pascal("SurfSoft Works text document"))
        #expect(named.kindString(fileType: "SWSS") == pascal("SurfSoft Works document"))
        // The name's own entry is no kind.
        #expect(named.kindString(fileType: "apnm") == pascal("SurfSoft Works document"))
        #expect(named.kindString(fileType: "SWSS", suffix: pascal(" file")) == pascal("SurfSoft Works file"))
        #expect(named.kindString(fileType: "SWTD", limit: 8) == pascal("SurfSoft"))
        #expect(named.kindString(fileType: "SWSS", limit: 16) == pascal("SurfSoft Works d"))

        let unnamed = KindResource(signature: "WAVE", entries: [.init(fileType: "SWTD", string: pascal("text"))])
        #expect(unnamed.applicationName == nil)
        #expect(unnamed.kindString(fileType: "SWTD") == pascal("text"))
        #expect(unnamed.kindString(fileType: "SWSS") == nil)
    }
}
