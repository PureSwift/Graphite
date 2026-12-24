import GraphiteCore
import GraphiteText
import Testing

@Suite struct TXNEditingTests {
    let plain = TextEditStyle(font: 3, size: 12)
    let bold = TextEditStyle(font: 3, face: 1, size: 12)

    func document(_ text: String = "") -> TXNObject {
        let object = TXNObject(frame: .init(top: 0, left: 0, bottom: 100, right: 200), style: plain)
        object.replace(from: 0, to: TXNObject.endOffset, with: text)
        return object
    }

    @Test func typingJoinsOneStep() {
        let object = document()
        #expect(object.type(Array("ab".utf16)))
        #expect(object.type(Array("c".utf16)))
        #expect(object.string == "abc")
        #expect(object.changeCount == 1)
        #expect(object.undoableStep?.action == .typing)
        #expect(object.undo())
        #expect(object.string == "")
        #expect(object.redoableStep?.action == .typing)
        #expect(object.redo())
        #expect(object.string == "abc")
        object.endTyping()
        object.type(Array("d".utf16))
        #expect(object.changeCount == 2)
    }

    @Test func readOnlyRefusesTyping() {
        let object = TXNObject(frame: .init(top: 0, left: 0, bottom: 10, right: 10), options: .readOnly)
        #expect(!object.type([0x41]))
        #expect(object.replace(from: 0, to: 0, with: "A") != nil)
    }

    @Test func deletesWholeSurrogatePairs() {
        let object = document("a🎶")
        #expect(object.deleteBackward())
        #expect(object.string == "a")
        object.setSelection(from: 0, to: 0)
        #expect(object.deleteForward())
        #expect(object.string == "")
        #expect(!object.deleteBackward())
    }

    @Test func stylesMoveWithTextAndUndo() {
        let object = document("plain bold")
        #expect(object.setStyle(bold, mode: .face, range: 6..<10, action: .changeStyle))
        #expect(object.styles.runs.count == 2)
        #expect(object.runs(in: 4..<8).map(\.start) == [0, 2])
        #expect(object.runRanges(in: 4..<8).map(\.range) == [4..<6, 6..<8])
        object.setSelection(from: 10, to: 10)
        object.type(Array("!".utf16))
        #expect(object.styles.style(at: 10) == bold)
        #expect(object.undo())
        #expect(object.undo())
        #expect(object.styles.runs.count == 1)
    }

    @Test func insertionStyleAppliesToTypedText() {
        let object = document("ab")
        object.setSelection(from: 1, to: 1)
        #expect(object.setStyle(bold, mode: .face, range: 1..<1, action: .changeStyle))
        object.type([0x78])
        #expect(object.styles.style(at: 1) == bold)
        #expect(object.styles.style(at: 2) == plain)
    }

    @Test func groupsUndoAsOne() {
        let object = document()
        #expect(object.beginGroup(named: "Fill"))
        #expect(!object.beginGroup(named: "Again"))
        object.type(Array("x".utf16), action: .paste)
        object.type(Array("y".utf16), action: .paste)
        #expect(object.undoableStep == nil)
        #expect(object.endGroup())
        #expect(object.undoableStep?.name == "Fill")
        #expect(object.count(ofGroup: "Fill") == 1)
        #expect(object.undo())
        #expect(object.string == "")
        #expect(!object.endGroup())
    }

    @Test func findsWithOptions() {
        let object = document("Cat concat cat")
        let pattern = Array("cat".utf16)
        #expect(object.find(pattern, in: 0..<14, ignoringCase: false, entireWord: false) == 7..<10)
        #expect(object.find(pattern, in: 0..<14, ignoringCase: true, entireWord: false) == 0..<3)
        #expect(object.find(pattern, in: 1..<14, ignoringCase: false, entireWord: true) == 11..<14)
        #expect(object.find(pattern, in: 0..<2, ignoringCase: true, entireWord: false) == nil)
    }

    @Test func dataAndEcho() {
        let object = document("é🎶\r")
        #expect(object.data(in: 0..<4, type: 0x5445_5854) == [0x8E, 0x3F, 0x3F, 0x0D])
        #expect(object.data(in: 0..<1, type: 0x7574_7874)?.count == 2)
        #expect(object.data(in: 0..<9, type: 0x5445_5854) == nil)
        object.echoCharacter = 0x2022
        #expect(object.displayUnits == [0x2022, 0x2022, 0x2022, 0x0D])
    }

    @Test func keysEditAndMove() {
        let object = document("ab")
        let layout = TextEditLayout(text: TXNObject.romanBytes(object.units), width: 200) { _ in 6 }
        let box = Rect(top: 0, left: 0, bottom: 100, right: 200)
        #expect(!object.key(0x1C, layout: layout, destination: box, lineHeight: 12, alignment: .flushLeft))
        #expect(object.selection == 1..<1)
        #expect(object.key(0x08, layout: layout, destination: box, lineHeight: 12, alignment: .flushLeft))
        #expect(object.string == "b")
        #expect(!object.key(0x01, layout: layout, destination: box, lineHeight: 12, alignment: .flushLeft))
        #expect(object.key(0xE9, layout: layout, destination: box, lineHeight: 12, alignment: .flushLeft))
        #expect(object.string == "éb")
        #expect(object.word(around: 1) == 0..<2)
    }
}
