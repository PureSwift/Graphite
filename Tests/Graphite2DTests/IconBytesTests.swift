import struct Foundation.Data
import Testing
import GraphiteCore
import Graphite2D

@Suite struct IconBytesTests {

    /// An 'icns' file with one 'ICN#' member, every pixel black and shown.
    private let file: [UInt8] = {
        func be(_ value: UInt32) -> [UInt8] {
            [UInt8(value >> 24), UInt8(truncatingIfNeeded: value >> 16), UInt8(truncatingIfNeeded: value >> 8), UInt8(truncatingIfNeeded: value)]
        }
        let member = [UInt8](repeating: 0xFF, count: 256)
        return be(FourCharCode("icns").rawValue) + be(UInt32(16 + member.count)) + be(FourCharCode("ICN#").rawValue)
            + be(UInt32(8 + member.count)) + member
    }()

    @Test func familiesReadFromAnyBytes() throws {
        #expect(try IconFamily(icns: file).sizes == [32])
        #expect(try IconFamily(icns: Data(file)).sizes == [32])
        #expect(try file.withUnsafeBytes { try IconFamily(icns: $0) }.sizes == [32])
    }

    @Test func aSliceOfDataIsReadFromItsOwnStart() throws {
        let padded = Data([9, 9, 9, 9] + file)
        let family = try IconFamily(icns: padded[4...])
        #expect(family.sizes == [32])
        #expect(family.image(size: 32)?.value(column: 0, row: 0) == 0xFF00_0000)
    }

    @Test func badBytesAreAParameterError() {
        #expect(throws: MacError.parameter) { try IconFamily(icns: Data([0, 1, 2, 3])) }
        #expect(throws: MacError.parameter) { try IconFamily(icns: Data()) }
    }

    /// Values past a 32-bit Int's, and ones whose sums would pass it.
    @Test(arguments: [0x7FFF_FFFF, 0x8000_0000, 0xFFFF_FFFF] as [UInt32])
    func oversizedSizes(value: UInt32) throws {
        func file(length: UInt32, size: UInt32) -> [UInt8] {
            var writer = BigEndianWriter()
            writer.write(FourCharCode("icns").rawValue)
            writer.write(length)
            writer.write(FourCharCode("ICN#").rawValue)
            writer.write(size)
            writer.writeZeros(8)
            return writer.bytes
        }
        // A member past the end.
        #expect(throws: MacError.parameter) { try IconFamily(icns: file(length: 24, size: value)) }
        // The family's length stops at the bytes there are.
        #expect(try IconFamily(icns: file(length: value, size: 16)).members.count == 1)
    }
}
