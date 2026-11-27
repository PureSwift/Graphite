import Testing
import GraphiteBase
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

    @Test func capturedClassicMacResults() throws {
        guard let path = ProcessInfo.processInfo.environment["GRAPHITE_EQUALSTRING_CAPTURE"] else { return }
        let bytes = [UInt8](try Data(contentsOf: URL(fileURLWithPath: path)))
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
}
