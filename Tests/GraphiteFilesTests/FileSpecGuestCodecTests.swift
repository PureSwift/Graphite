import Testing
import GraphiteBase
import GraphiteFiles

@Suite struct FileSpecGuestCodecTests {
    @Test func encodesClassicLayout() throws {
        let spec = FileSpec(volume: -100, parent: DirectoryID(0x12345678),
                            name: PascalString(bytes: [0x41, 0, 0x8E]))
        let bytes = try FileSpecGuestCodec.encode(spec)
        #expect(bytes.count == 70)
        #expect(Array(bytes.prefix(10)) == [0xFF, 0x9C, 0x12, 0x34, 0x56, 0x78, 3, 0x41, 0, 0x8E])
        #expect(bytes.dropFirst(10).allSatisfy { $0 == 0 })
        #expect(try FileSpecGuestCodec.decode([0xFF] + bytes + [0xFF].dropFirst()) != spec)
        #expect(try FileSpecGuestCodec.decode(bytes + [0xFF]) == spec)
    }

    @Test func validatesLengths() throws {
        let longest = FileSpec(volume: 1, parent: .root, name: PascalString(bytes: Array(0..<63)))
        #expect(try FileSpecGuestCodec.decode(FileSpecGuestCodec.encode(longest)) == longest)
        let oversized = FileSpec(volume: 1, parent: .root, name: PascalString(bytes: Array(0..<64)))
        #expect(throws: MacError.parameter) { try FileSpecGuestCodec.encode(oversized) }
        #expect(throws: MacError.parameter) { try FileSpecGuestCodec.decode([UInt8](repeating: 0, count: 69)) }
        var malformed = [UInt8](repeating: 0, count: 70)
        malformed[6] = 64
        #expect(throws: MacError.parameter) { try FileSpecGuestCodec.decode(malformed) }
    }
}
