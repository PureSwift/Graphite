import Testing
import GraphiteCore
import GraphiteEvents

@Suite struct KeyboardLayoutTests {
    let layout = KeyboardLayout.us

    @Test func properties() {
        #expect(layout.identifier == 0)
        #expect(layout.name == "U.S.")
        #expect(layout.groupIdentifier == ScriptManager.romanScript)
        #expect(layout.languageCode == 0)
        #expect(layout.kind == .kchrAndUchr)
        #expect(KeyboardLayout.Property.uchrData.rawValue == 1)
        #expect(KeyboardLayout.Property.kind.rawValue == 7)
    }

    @Test func translatesWithModifiers() {
        #expect(layout.translate(keyCode: 0x00, modifiers: 0) == "a")
        #expect(layout.translate(keyCode: 0x00, modifiers: 0x02) == "A")
        // Caps lock capitalizes letters and leaves the rest.
        #expect(layout.translate(keyCode: 0x00, modifiers: 0x04) == "A")
        #expect(layout.translate(keyCode: 0x12, modifiers: 0x04) == "1")
        #expect(layout.translate(keyCode: 0x12, modifiers: 0x02) == "!")
        #expect(layout.translate(keyCode: 0x24, modifiers: 0) == "\r")
        #expect(layout.translate(keyCode: 0x7A, modifiers: 0) == "\u{10}")
        // A modifier key types nothing.
        #expect(layout.translate(keyCode: 0x38, modifiers: 0) == "")
        #expect(layout.characters(keyCode: 0x38) == nil)
    }

    @Test func keyTranslateAnswersInMacRoman() {
        #expect(layout.keyTranslate(0x00) == UInt32(UInt8(ascii: "a")))
        #expect(layout.keyTranslate(0x200 | 0x00) == UInt32(UInt8(ascii: "A")))
        #expect(layout.keyTranslate(0x400 | 0x00) == UInt32(UInt8(ascii: "A")))
        #expect(layout.keyTranslate(0x35) == 0x1B)
        #expect(layout.keyTranslate(0x0A) == 0xA4)      // §
        #expect(layout.keyTranslate(0x200 | 0x0A) == 0xB1)  // ±
        #expect(layout.keyTranslate(0x38) == 0)
    }
}
