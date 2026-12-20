extension KeyboardLayout {
    /// A native-endian Unicode Keyboard Layout resource for the public
    /// UCKeyboardLayout/UCKeyTranslate interfaces.
    ///
    /// The three tables represent the plain, shifted and caps-lock variants
    /// of Graphite's keyboard layout. This layout has no dead-key state
    /// records. Offsets are relative to the beginning of the resource.
    public var unicodeLayoutBytes: [UInt8] {
        let tableSize: UInt16 = 128
        let modifierCount: UInt32 = 256
        let modifierTableOffset: UInt32 = 12 + 28
        let characterIndexOffset = modifierTableOffset + 8 + modifierCount
        let variants: [UInt32] = [0, 2, 4]
        let characterTableOffset = characterIndexOffset + 8 + UInt32(variants.count * 4)

        var bytes: [UInt8] = []
        func append<T: FixedWidthInteger>(_ value: T) {
            withUnsafeBytes(of: value) { bytes.append(contentsOf: $0) }
        }

        // UCKeyboardLayout and its one default UCKeyboardTypeHeader.
        append(UInt16(0x1002))
        append(UInt16(0x0100))
        append(UInt32(0))
        append(UInt32(1))
        append(UInt32(0))
        append(UInt32(0))
        append(modifierTableOffset)
        append(characterIndexOffset)
        append(UInt32(0))
        append(UInt32(0))
        append(UInt32(0))

        // UCKeyModifiersToTableNum: map all combinations of the high-byte
        // event modifiers onto the variants implemented by translate().
        append(UInt16(0x3001))
        append(UInt16(0))
        append(modifierCount)
        for modifiers in 0 ..< modifierCount {
            bytes.append(modifiers & 2 != 0 ? 1 : modifiers & 4 != 0 ? 2 : 0)
        }

        // UCKeyToCharTableIndex followed by the three UCKeyOutput tables.
        append(UInt16(0x4001))
        append(tableSize)
        append(UInt32(variants.count))
        for index in variants.indices {
            append(characterTableOffset + UInt32(index) * UInt32(tableSize) * 2)
        }
        for modifiers in variants {
            for key in 0 ..< tableSize {
                let utf16 = translate(keyCode: key, modifiers: modifiers).utf16
                append(utf16.count == 1 ? utf16.first! : UInt16(0xFFFF))
            }
        }
        return bytes
    }
}
