import GraphiteEvents
import Testing

@Test func unicodeKeyboardLayoutTables() {
    let bytes = KeyboardLayout.us.unicodeLayoutBytes
    func word(_ offset: Int) -> UInt16 {
        bytes.withUnsafeBytes { $0.loadUnaligned(fromByteOffset: offset, as: UInt16.self) }
    }
    func long(_ offset: Int) -> UInt32 {
        bytes.withUnsafeBytes { $0.loadUnaligned(fromByteOffset: offset, as: UInt32.self) }
    }

    #expect(word(0) == 0x1002)
    #expect(long(8) == 1)
    let modifiers = Int(long(20))
    let tables = Int(long(24))
    #expect(word(modifiers) == 0x3001)
    #expect(long(modifiers + 4) == 256)
    #expect(bytes[modifiers + 8] == 0)
    #expect(bytes[modifiers + 10] == 1)
    #expect(bytes[modifiers + 12] == 2)
    #expect(word(tables) == 0x4001)
    #expect(word(tables + 2) == 128)
    #expect(long(tables + 4) == 3)
    let plain = Int(long(tables + 8))
    let shifted = Int(long(tables + 12))
    let caps = Int(long(tables + 16))
    #expect(word(plain) == 97)
    #expect(word(shifted) == 65)
    #expect(word(caps) == 65)
    #expect(word(plain + 2 * 0x36) == 0xFFFF)
    #expect(bytes.count == caps + 2 * 128)
}
