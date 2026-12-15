import GraphiteText
import Testing

@Suite struct TXNObjectTests {
    let object = TXNObject(frame: .init(top: 1, left: 3, bottom: 70, right: 140), options: [.readOnly, .verticalScrollBar])
    let end = TXNObject.endOffset

    @Test func editsUseUTF16Offsets() {
        #expect(object.replace(from: 0, to: end, with: "A🎶B") == 0..<0)
        #expect(object.setSelection(from: 1, to: 3))
        #expect(!object.setSelection(from: 3, to: 1))
        #expect(object.selection == 1..<3)
        #expect(object.replace(from: 1, to: 3, with: "é") == 1..<3)
        #expect(object.replace(from: end, to: end, with: "!") == 3..<3)
        #expect(object.replace(from: .max, to: end, with: "Invalid") == nil)
        #expect(object.string == "AéB!")
    }

    @Test func frameAndControls() {
        let large = TXNLongRect(top: 0, left: 0, bottom: 70000, right: 150)
        object.setRectBounds(view: nil, destination: large)
        #expect(object.view.top == 1)
        #expect(object.destination == large)
        #expect(object.readOnly)
        #expect(object.setControl(0x696F_7076, value: 0))
        #expect(!object.readOnly)
        #expect(object.setControl(0x7777_7273, value: 1))
        #expect(!object.wraps)
        #expect(object.setControl(0x6C6E_6472, value: 1))
        #expect(object.lineDirection == 1)
        #expect(!object.setControl(0, value: 1))
        object.resetControls()
        #expect(object.lineDirection == 0)
        #expect(object.readOnly && object.wraps)
    }

    @Test func dataTypes() {
        let bytes: [UInt8] = [0x8E]
        #expect(bytes.withUnsafeBytes { TXNObject.decode($0, type: 0x5445_5854) } == "é")
        #expect(bytes.withUnsafeBytes { TXNObject.decode($0, type: 0x7574_7874) } == nil)
        let unicode = Array("Music 🎵".utf16)
        #expect(unicode.withUnsafeBytes { TXNObject.decode($0, type: 0x7574_7874) } == "Music 🎵")
    }
}
