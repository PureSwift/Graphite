import Testing
import GraphiteCore
import GraphiteText

@Suite struct TextEditLayoutTests {

    // Every character 6 points wide.
    private func layout(_ text: String, width: Int = 60, wraps: Bool = true) -> TextEditLayout {
        TextEditLayout(text: Array(text.utf8), width: width, wraps: wraps) { _ in 6 }
    }

    private let destination = Rect(top: 10, left: 20, bottom: 200, right: 80)

    @Test func returnsAndWords() {
        // "hello world again": 17 characters, 10 fit in 60 points.
        let lines = layout("hello world again\rend")
        #expect(lines.starts == [0, 6, 12, 18, 21])
        #expect(lines.lineCount == 4)
        #expect(lines.end(ofLine: 2, trimming: false) == 17)
        #expect(lines.end(ofLine: 0, trimming: true) == 5)
        #expect(layout("hello world again", wraps: false).lineCount == 1)
    }

    @Test func longWordsBreakAnywhere() {
        #expect(layout("abcdefghijklmn").starts == [0, 10, 14])
    }

    @Test func spacesHangPastTheEdge() {
        #expect(layout("abcdefghij   k").starts == [0, 13, 14])
    }

    @Test func emptyAndFinalReturn() {
        let empty = layout("")
        #expect(empty.lineCount == 0 && empty.line(of: 0) == 0)
        let ended = layout("ab\r")
        #expect(ended.lineCount == 1 && ended.line(of: 3) == 1)
        #expect(ended.height(lineHeight: 12) == 24)
    }

    @Test func placesAndOffsets() {
        let lines = layout("hello world")
        let place = lines.place(of: 8, in: destination, lineHeight: 12, alignment: .flushLeft)
        #expect(place.line == 1 && place.point == Point(v: 22, h: 32))
        #expect(lines.offset(at: Point(v: 23, h: 33), in: destination, lineHeight: 12, alignment: .flushLeft) == 8)
        #expect(lines.offset(at: Point(v: 23, h: 36), in: destination, lineHeight: 12, alignment: .flushLeft) == 9)
        #expect(lines.offset(at: Point(v: 0, h: 50), in: destination, lineHeight: 12, alignment: .flushLeft) == 0)
        #expect(lines.offset(at: Point(v: 150, h: 50), in: destination, lineHeight: 12, alignment: .flushLeft) == 11)
        // Centred: "world" is 30 points of 60.
        #expect(lines.left(ofLine: 1, in: destination, alignment: .center) == 35)
        #expect(lines.left(ofLine: 1, in: destination, alignment: .flushRight) == 50)
    }

    @Test func highlightAcrossLines() {
        let lines = layout("hello world")
        let rects = lines.highlight(from: 2, to: 8, in: destination, lineHeight: 12, alignment: .flushLeft)
        #expect(rects == [Rect(top: 10, left: 32, bottom: 22, right: 80), Rect(top: 22, left: 20, bottom: 34, right: 32)])
        #expect(lines.highlight(from: 3, to: 3, in: destination, lineHeight: 12, alignment: .flushLeft).isEmpty)
    }
}

@Suite struct TextEditBufferTests {

    private let destination = Rect(top: 0, left: 0, bottom: 100, right: 60)

    private func layout(_ buffer: TextEditBuffer) -> TextEditLayout {
        TextEditLayout(text: buffer.text, width: 60) { _ in 6 }
    }

    private func key(_ character: UInt8, _ buffer: inout TextEditBuffer) {
        let lines = layout(buffer)
        buffer.key(character, layout: lines, destination: destination, lineHeight: 12, alignment: .flushLeft)
    }

    @Test func settingTextAndSelecting() {
        var buffer = TextEditBuffer(text: Array("abc".utf8))
        #expect(buffer.selection == 3 ..< 3)
        buffer.select(9, 1)
        #expect(buffer.selection == 1 ..< 3)
    }

    @Test func typingAndBackspace() {
        var buffer = TextEditBuffer(text: Array("abc".utf8))
        buffer.select(1, 2)
        key(0x58, &buffer)
        #expect(buffer.text == Array("aXc".utf8) && buffer.selection == 2 ..< 2)
        key(0x08, &buffer)
        #expect(buffer.text == Array("ac".utf8) && buffer.selection == 1 ..< 1)
        buffer.select(0, 0)
        key(0x08, &buffer)
        #expect(buffer.text == Array("ac".utf8))
    }

    @Test func arrows() {
        var buffer = TextEditBuffer(text: Array("hello world".utf8))
        buffer.select(2, 4)
        key(0x1C, &buffer)
        #expect(buffer.selection == 2 ..< 2)
        key(0x1C, &buffer)
        #expect(buffer.selection == 1 ..< 1)
        key(0x1F, &buffer)
        #expect(buffer.selection == 7 ..< 7)
        key(0x1E, &buffer)
        #expect(buffer.selection == 1 ..< 1)
        key(0x1E, &buffer)
        #expect(buffer.selection == 0 ..< 0)
    }

    @Test func insertKeepsTheSelection() {
        var buffer = TextEditBuffer(text: Array("abcd".utf8))
        buffer.select(1, 3)
        buffer.insertBeforeSelection(Array("XY".utf8))
        #expect(buffer.text == Array("aXYbcd".utf8) && buffer.selection == 3 ..< 5)
    }

    @Test func theLimit() {
        var buffer = TextEditBuffer(text: Array(repeating: 0x41, count: TextEditBuffer.maximumLength))
        let replaced = buffer.replaceSelection(with: [0x42])
        #expect(!replaced)
        #expect(buffer.text.count == TextEditBuffer.maximumLength)
    }

    @Test func clicks() {
        var buffer = TextEditBuffer(text: Array("one two three".utf8))
        let click = TextEditClick(at: 5, extend: false, double: true, buffer: &buffer)
        #expect(buffer.selection == 4 ..< 7)
        click.move(to: 10, buffer: &buffer)
        #expect(buffer.selection == 4 ..< 13)
        var plain = TextEditBuffer(text: Array("one two three".utf8))
        plain.select(4, 7)
        _ = TextEditClick(at: 12, extend: true, double: false, buffer: &plain)
        #expect(plain.selection == 4 ..< 12)
        #expect(TextEditClick.isDoubleClick(at: 5, time: 110, lastOffset: 5, lastTime: 100, interval: 30))
        #expect(!TextEditClick.isDoubleClick(at: 6, time: 110, lastOffset: 5, lastTime: 100, interval: 30))
    }
}
