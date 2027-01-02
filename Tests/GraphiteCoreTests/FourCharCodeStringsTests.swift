import Testing
import GraphiteCore

// The values are those UTCreateStringForOSType and UTGetOSTypeFromString
// answer on macOS 27.0.1.
@Suite struct FourCharCodeStringsTests {

    private func units(_ code: UInt32) -> [UInt16] { Array(FourCharCode(code).tagString.utf16) }
    private func code(_ units: [UInt16]) -> UInt32 { FourCharCode(tagString: String(decoding: units, as: UTF16.self)).rawValue }

    @Test func aCodeIsFourMacRomanCharacters() {
        #expect(FourCharCode(0x5445_5854).tagString == "TEXT")
        #expect(units(0x2020_2020) == [0x20, 0x20, 0x20, 0x20])
        #expect(units(0x8081_8283) == [0xC4, 0xC5, 0xC7, 0xC9])
        #expect(units(0xFFFF_FFFF) == [0x2C7, 0x2C7, 0x2C7, 0x2C7])
        #expect(units(0xDBF0_D9AA) == [0x20AC, 0xF8FF, 0x178, 0x2122])
    }

    @Test func zeroBytesAndControlsAreCharacters() {
        #expect(units(0x6162_0000) == [0x61, 0x62, 0, 0])
        #expect(units(0x0000_6162) == [0, 0, 0x61, 0x62])
        #expect(units(0x6100_6200) == [0x61, 0, 0x62, 0])
        #expect(units(0x0102_0304) == [1, 2, 3, 4])
        #expect(units(0x0000_00FF) == [0, 0, 0, 0x2C7])
        #expect(units(0x7F00_0000) == [0x7F, 0, 0, 0])
    }

    @Test func zeroIsNoCharacters() {
        #expect(FourCharCode(0).tagString.isEmpty)
        #expect(FourCharCode(tagString: "").rawValue == 0)
    }

    @Test func aStringGoesBackToItsCode() {
        for value: UInt32 in [0x5445_5854, 0x6162_0000, 0x0000_6162, 0x6100_6200, 0x8081_8283, 0xFFFF_FFFF, 0x0102_0304, 0x2020_2020,
                              0x0000_00FF, 0xDBF0_D9AA, 0x7F00_0000, 0] {
            #expect(FourCharCode(tagString: FourCharCode(value).tagString).rawValue == value)
        }
    }

    @Test func shortAndLongStrings() {
        #expect(code([0x61, 0x62]) == 0x6162_0000)
        #expect(code([0x61, 0x62, 0x63]) == 0x6162_6300)
        #expect(code([0x61, 0x62, 0x63, 0x64, 0x65]) == 0x6162_6364)
        #expect(code([0xE9, 0x61]) == 0x8E61_0000)
        #expect(code([0x61, 0x20AC, 0x3C0, 0x2122]) == 0x61DB_B9AA)
    }

    @Test func charactersOutsideMacRomanGiveZero() {
        #expect(code([0x4E2D, 0x61, 0x62, 0x63]) == 0)
        #expect(code([0xD83D, 0xDE00, 0x61, 0x62]) == 0)
    }
}
