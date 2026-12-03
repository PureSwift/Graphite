// StuffHex: bytes from a string of hexadecimal digits, as Mac OS 9.2.2 read
// them (ReferenceTests/Retro68/Utilities-macos-9.2.2-ppc.txt).

/// The bytes of each pair of characters; a last character without a pair is
/// left out. Nothing is refused: a character up to "9", or from 0x80, gives its
/// low four bits, and any other gives those of its code plus 9.
public func stuffHex(_ characters: some Collection<UInt8>) -> [UInt8] {
    func digit(_ character: UInt8) -> UInt8 {
        (Int8(bitPattern: character) <= 0x39 ? character : character &+ 9) & 0x0F
    }
    var bytes: [UInt8] = []
    var iterator = characters.makeIterator()
    while let high = iterator.next(), let low = iterator.next() {
        bytes.append(digit(high) << 4 | digit(low))
    }
    return bytes
}
