import Testing
import Foundation
import GraphiteCore
import GraphiteAutomation

/// Object specifiers' data handles, compared byte for byte with what Mac OS
/// 9.2.2 held (ReferenceTests/Retro68, ObjectSpecifierCapture.c).
@Suite struct ObjectSpecifierTests {

    private static let capture: [String] = {
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
            .deletingLastPathComponent().deletingLastPathComponent()
        let data = try! Data(contentsOf: root.appendingPathComponent("ReferenceTests/Retro68/ObjectSpecifier-macos-9.2.2-ppc.txt"))
        return String(decoding: data, as: UTF8.self).split(separator: "\r").map(String.init)
    }()

    private func captured(_ label: String, sourceLocation: SourceLocation = #_sourceLocation) -> [UInt8] {
        guard let start = Self.capture.firstIndex(where: { $0.hasPrefix(label + ": type obj ") }) else {
            Issue.record("no capture for \(label)", sourceLocation: sourceLocation)
            return []
        }
        var hex = ""
        for line in Self.capture[(start + 1)...] {
            guard line.allSatisfy({ $0 == " " || $0.isHexDigit }) else { break }
            hex += line.filter { $0 != " " }
        }
        return stride(from: 0, to: hex.count, by: 2).map { UInt8(hex.dropFirst($0).prefix(2), radix: 16)! }
    }

    private func check(_ label: String, _ descriptor: Descriptor, sourceLocation: SourceLocation = #_sourceLocation) throws {
        let expected = captured(label, sourceLocation: sourceLocation)
        #expect(try descriptor.classicData() == expected, "\(label)", sourceLocation: sourceLocation)
        let read = try Descriptor(type: DescriptorType.objectSpecifier, classicData: expected)
        #expect(read == descriptor, "\(label) read back", sourceLocation: sourceLocation)
    }

    private func ordinal(_ code: String) -> Descriptor { Descriptor(type: "abso", bytes: Array(code.utf8)) }

    @Test func specifiersAsMacOSKeepsThem() throws {
        let every = Descriptor.objectSpecifier(desiredClass: "TxtW", container: .null,
                                               keyForm: "indx", keyData: ordinal("all "))
        try check("every text window", every)

        let named = Descriptor.objectSpecifier(desiredClass: "cwin", container: .null, keyForm: "name",
                                               keyData: Descriptor(type: "TEXT", bytes: Array("Notes".utf8)))
        try check("window by name", named)

        try check("first character of it", .objectSpecifier(desiredClass: "cha ", container: named,
                                                            keyForm: "indx", keyData: ordinal("firs")))
        try check("disposing: result", .objectSpecifier(desiredClass: "cwin",
                                                        container: Descriptor(type: "long", bytes: [0, 0, 0, 1]),
                                                        keyForm: "indx", keyData: ordinal("all ")))
    }

    @Test func truncatedDataIsRefused() {
        let bytes = captured("every text window")
        #expect(throws: MacError.self) {
            _ = try Descriptor(type: DescriptorType.objectSpecifier, classicData: Array(bytes.dropLast(6)))
        }
    }
}
