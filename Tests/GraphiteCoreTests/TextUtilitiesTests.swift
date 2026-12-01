import Testing
import GraphiteCore
import Foundation

@Suite struct TextUtilitiesTests {
    private func equal(_ a: [UInt8], _ b: [UInt8], _ caseSensitive: Bool, _ diacriticSensitive: Bool) -> Bool {
        TextUtilities.equalString(PascalString(bytes: a), PascalString(bytes: b),
                                  caseSensitive: caseSensitive, diacriticSensitive: diacriticSensitive)
    }

    @Test func sensitivityAndHistoricalCharacters() {
        #expect(equal([0x41], [0x61], false, true))
        #expect(!equal([0x41], [0x61], true, false))
        #expect(equal([0x80], [0x8A], false, true)) // Ä and ä
        #expect(equal([0x80], [0x41], true, false))
        #expect(!equal([0x80], [0x61], true, false))
        #expect(equal([0x80], [0x61], false, false))
        #expect(equal([0xAE], [0xBE], false, true)) // Æ and æ
        #expect(!equal([0xA7], [0x73, 0x73], false, false)) // ß is not expanded
        #expect(!equal([0xE7], [0x87], false, true)) // Later Roman extension
        #expect(equal([0x20], [0xCA], true, true))
        #expect(!equal([0x60], [0x41], false, false))
    }

    @Test func pascalLengthsAndEmbeddedZeros() {
        #expect(equal([], [], true, true))
        #expect(!equal([], [0], false, false))
        #expect(!equal([65, 0, 66], [65, 0, 67], false, false))
        #expect(equal([65, 0, 66], [97, 0, 98], false, true))
        #expect(equal(Array(repeating: 65, count: 255), Array(repeating: 97, count: 255), false, true))
        #expect(!equal(Array(repeating: 65, count: 255), Array(repeating: 65, count: 254), false, true))
    }

    @Test func carbonLengthReference() {
        // Captured from CarbonCore on the PowerPC Mac OS X 10.5.8 iBook.
        let cases: [([UInt8], [UInt8], String)] = [
            ([], [], "1111"), ([], [0], "0000"),
            ([65, 0, 66], [65, 0, 67], "0000"), ([65, 0, 66], [97, 0, 98], "1100"),
            ([0, 65], [0, 97], "1100"), ([0, 65], [0], "0000"),
            ([0xAE], [65, 69], "0000"), ([0xA7], [115, 115], "0000"),
            (Array(repeating: 65, count: 255), Array(repeating: 97, count: 255), "1100"),
            (Array(repeating: 65, count: 255), Array(repeating: 65, count: 254), "0000"),
            (Array(repeating: 65, count: 254) + [0], Array(repeating: 65, count: 254) + [1], "0000"),
            (Array(repeating: 0, count: 255), Array(repeating: 0, count: 255), "1111")
        ]
        for (first, second, expected) in cases {
            let actual = (0..<4).map { equal(first, second, $0 & 2 != 0, $0 & 1 != 0) ? "1" : "0" }.joined()
            #expect(actual == expected)
        }
    }

    @Test func allRomanBytePairs() {
        let caseGroups: [[UInt8]] = [
            [0x80, 0x8A], [0x81, 0x8C], [0x82, 0x8D], [0x83, 0x8E],
            [0x84, 0x96], [0x85, 0x9A], [0x86, 0x9F], [0x88, 0xCB],
            [0x8B, 0xCC], [0x9B, 0xCD], [0xAE, 0xBE], [0xAF, 0xBF], [0xCE, 0xCF]
        ] + (0..<26).map { [UInt8(0x41 + $0), UInt8(0x61 + $0)] }
        let accentGroups: [[UInt8]] = [
            [0x41, 0x80, 0x81, 0xCB, 0xCC], [0x43, 0x82], [0x45, 0x83],
            [0x4E, 0x84], [0x4F, 0x85, 0xAF, 0xCD], [0x55, 0x86],
            [0x61, 0x87, 0x88, 0x89, 0x8A, 0x8B, 0x8C, 0xBB], [0x63, 0x8D],
            [0x65, 0x8E, 0x8F, 0x90, 0x91], [0x69, 0x92, 0x93, 0x94, 0x95],
            [0x6E, 0x96], [0x6F, 0x97, 0x98, 0x99, 0x9A, 0x9B, 0xBC, 0xBF],
            [0x75, 0x9C, 0x9D, 0x9E, 0x9F], [0x79, 0xD8]
        ]
        for caseSensitive in [false, true] {
            for diacriticSensitive in [false, true] {
                var groups = [[UInt8(0x20), UInt8(0xCA)]]
                if !caseSensitive { groups += caseGroups }
                if !diacriticSensitive { groups += accentGroups }
                // Compute the transitive closure of the documented equivalence groups.
                var representatives = Array(0...255)
                for group in groups {
                    let members = Set(group.map { representatives[Int($0)] })
                    guard let representative = members.min() else { continue }
                    for index in representatives.indices where members.contains(representatives[index]) {
                        representatives[index] = representative
                    }
                }
                for first in 0...255 {
                    for second in 0...255 {
                        let expected = representatives[first] == representatives[second]
                        #expect(equal([UInt8(first)], [UInt8(second)], caseSensitive, diacriticSensitive) == expected)
                    }
                }
            }
        }
    }

    @Test func capturedCarbonResults() throws {
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
            .deletingLastPathComponent().deletingLastPathComponent()
        let fixture = root.appendingPathComponent("ReferenceTests/Carbon/EqualString-macos-10.5.8-ppc.bin")
        let path = ProcessInfo.processInfo.environment["GRAPHITE_EQUALSTRING_CAPTURE"]
        let bytes = [UInt8](try Data(contentsOf: path.map { URL(fileURLWithPath: $0) } ?? fixture))
        guard bytes.count == 4 + 4 * 256 * 32, Array(bytes.prefix(4)) == Array("GEQ1".utf8) else {
            Issue.record("Invalid or incomplete EqualString capture")
            return
        }
        for mode in 0..<4 {
            for first in 0..<256 {
                for second in 0..<256 {
                    let offset = 4 + (mode * 256 + first) * 32 + second / 8
                    let expected = bytes[offset] & (1 << (second % 8)) != 0
                    let actual = equal([UInt8(first)], [UInt8(second)], mode & 2 != 0, mode & 1 != 0)
                    if actual != expected {
                        Issue.record("EqualString mismatch: mode \(mode), bytes \(first), \(second)")
                    }
                }
            }
        }
    }

    // MARK: RelString

    /// The multi-byte cases of RelStringCapture.c, in its order.
    private static let relStringCases: [([UInt8], [UInt8])] = [
        (Array("a".utf8), Array("a".utf8)),
        (Array("a".utf8), Array("ab".utf8)),
        (Array("ab".utf8), Array("a".utf8)),
        ([], Array("a".utf8)),
        (Array("a".utf8), []),
        ([], []),
        (Array("ab".utf8), Array("b".utf8)),
        (Array("b".utf8), Array("ab".utf8)),
        (Array("Ab".utf8), Array("aB".utf8)),
        (Array("aB".utf8), Array("Ab".utf8)),
        (Array("abc".utf8), Array("abd".utf8)),
        (Array("ABC".utf8), Array("abd".utf8)),
        ([0x65, 0x8E], Array("ee".utf8)),
        ([0x8E, 0x78], Array("ez".utf8)),
        ([0x61, 0x20, 0x62], [0x61, 0xCA, 0x62]),
        (Array("Zeta".utf8), Array("alpha".utf8)),
        (Array("File10".utf8), Array("File2".utf8)),
        ([0x61, 0x00], Array("a".utf8)),
        ([0x8E, 0x61], Array("Eb".utf8)),
        (Array("Ea".utf8), [0x8E, 0x62]),
    ]

    @Test func relStringMatchesMacOS9() throws {
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
            .deletingLastPathComponent().deletingLastPathComponent()
        let fixture = root.appendingPathComponent("ReferenceTests/Retro68/RelString-macos-9.2.2-ppc.bin")
        let path = ProcessInfo.processInfo.environment["GRAPHITE_RELSTRING_CAPTURE"]
        let bytes = [UInt8](try Data(contentsOf: path.map { URL(fileURLWithPath: $0) } ?? fixture))
        let matrices = 4 + 4 * 256 * 256
        guard bytes.count == matrices + 1 + Self.relStringCases.count * 4,
              Array(bytes.prefix(4)) == Array("GRS1".utf8),
              Int(bytes[matrices]) == Self.relStringCases.count else {
            Issue.record("Invalid or incomplete RelString capture")
            return
        }
        var mismatches = 0
        for mode in 0 ..< 4 {
            for first in 0 ..< 256 {
                for second in 0 ..< 256 {
                    let expected = Int16(Int8(bitPattern: bytes[4 + (mode * 256 + first) * 256 + second]))
                    let actual = TextUtilities.relString(PascalString(bytes: [UInt8(first)]), PascalString(bytes: [UInt8(second)]),
                                                         caseSensitive: mode & 2 != 0, diacriticSensitive: mode & 1 != 0)
                    if actual != expected {
                        mismatches += 1
                        if mismatches <= 10 { Issue.record("RelString mismatch: mode \(mode), bytes \(first), \(second)") }
                    }
                }
            }
        }
        #expect(mismatches == 0)
        for (index, (first, second)) in Self.relStringCases.enumerated() {
            for mode in 0 ..< 4 {
                let expected = Int16(Int8(bitPattern: bytes[matrices + 1 + index * 4 + mode]))
                let actual = TextUtilities.relString(PascalString(bytes: first), PascalString(bytes: second),
                                                     caseSensitive: mode & 2 != 0, diacriticSensitive: mode & 1 != 0)
                #expect(actual == expected, "case \(index + 1), mode \(mode)")
            }
        }
    }

    @Test func relStringOrdersHFSNames() {
        func order(_ a: PascalString, _ b: PascalString) -> Int16 {
            TextUtilities.relString(a, b, caseSensitive: false, diacriticSensitive: true)
        }
        // HFS's comparison: case does not matter, diacritics do, and a
        // prefix sorts first.
        #expect(order("readme", "ReadMe") == 0)
        #expect(order("Read", "Read Me") == -1)
        #expect(order("Zeta", "alpha") == 1)
        #expect(order(PascalString(bytes: [0x8E]), "e") == 1)
    }
}
