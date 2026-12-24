import Testing
import GraphiteCore
import GraphiteText

@Suite struct TextEditStylesTests {

    private let plain = TextEditStyle(font: 0, size: 12)
    private var bold: TextEditStyle { TextEditStyle(font: 0, face: 1, size: 12) }

    @Test func settingSplitsAndJoins() {
        var runs = TextEditStyleRuns(style: plain)
        runs.set(bold, mode: .face, from: 2, to: 4, length: 10)
        #expect(runs.runs.map(\.start) == [0, 2, 4])
        #expect(runs.style(at: 3).face == 1)
        #expect(runs.count(from: 0, to: 10) == 3)
        #expect(runs.count(from: 2, to: 4) == 1)
        runs.set(plain, mode: .face, from: 0, to: 10, length: 10)
        #expect(runs.runs.count == 1)
    }

    @Test func toggleTakesOffAFaceAllOfTheRangeHas() {
        var runs = TextEditStyleRuns(style: bold)
        runs.set(TextEditStyle(font: 0, face: 1, size: 0), mode: [.face, .toggle], from: 0, to: 5, length: 5)
        #expect(runs.style(at: 0).face == 0)
        runs.set(TextEditStyle(font: 0, face: 2, size: 0), mode: [.face, .toggle], from: 0, to: 2, length: 5)
        #expect(runs.style(at: 0).face == 2 && runs.style(at: 3).face == 0)
    }

    @Test func addSizeIsKeptInRange() {
        var runs = TextEditStyleRuns(style: plain)
        runs.set(TextEditStyle(font: 0, size: -20), mode: .addSize, from: 0, to: 3, length: 3)
        #expect(runs.style(at: 0).size == 1)
    }

    @Test func insertingAndDeleting() {
        var runs = TextEditStyleRuns(style: plain)
        runs.set(bold, mode: .face, from: 3, to: 6, length: 6)
        runs.inserted(at: 6, count: 2)
        #expect(runs.style(at: 7).face == 1)
        runs.inserted(at: 0, count: 1)
        #expect(runs.runs.map(\.start) == [0, 4])
        runs.deleted(from: 2, to: 9, length: 2)
        #expect(runs.runs.count == 1)
    }

    @Test func insertingWithStyles() {
        var runs = TextEditStyleRuns(style: plain)
        runs.inserted(at: 2, count: 4, styles: [TextEditStyleRun(start: 0, style: plain), TextEditStyleRun(start: 2, style: bold)],
                      length: 8)
        #expect(runs.style(at: 3).face == 0 && runs.style(at: 4).face == 1 && runs.style(at: 6).face == 0)
    }

    @Test func replacingOnlyMatchingRuns() {
        var runs = TextEditStyleRuns(style: plain)
        runs.set(bold, mode: .face, from: 0, to: 2, length: 6)
        runs.replace(bold, with: TextEditStyle(font: 0, face: 4, size: 12), mode: .face, from: 0, to: 6, length: 6)
        #expect(runs.style(at: 0).face == 4 && runs.style(at: 4).face == 0)
    }

    @Test func continuousStyle() {
        var runs = TextEditStyleRuns(style: TextEditStyle(font: 0, face: 1, size: 12))
        runs.set(TextEditStyle(font: 0, face: 3, size: 14), mode: [.face, .size], from: 3, to: 6, length: 6)
        let found = runs.continuous(.all, from: 0, to: 6, first: runs.style(at: 0))
        #expect(found.mode == [.font, .face, .color])
        #expect(found.style.face == 1)
    }

    @Test func styledAdvancesAndLineHeights() {
        var runs = TextEditStyleRuns(style: plain)
        runs.set(bold, mode: .face, from: 2, to: 4, length: 4)
        let text = Array("abcd".utf8)
        let advances = runs.advances(of: text) { style in { _ in style.face == 1 ? 8 : 6 } }
        #expect(advances == [6, 6, 8, 8])
        var layout = TextEditLayout(text: text + [0x0D] + text, width: 100, advances: advances + [0] + advances)
        layout.lineHeights = [20, 10]
        let destination = Rect(top: 0, left: 0, bottom: 100, right: 100)
        #expect(layout.place(of: 5, in: destination, lineHeight: 12, alignment: .flushLeft).point.v == 20)
        #expect(layout.offset(at: Point(v: 25, h: 0), in: destination, lineHeight: 12, alignment: .flushLeft) == 5)
        #expect(layout.height(lineHeight: 12) == 30)
        #expect(layout.highlight(from: 0, to: 9, in: destination, lineHeight: 12, alignment: .flushLeft).map(\.bottom) == [20, 30])
    }
}
