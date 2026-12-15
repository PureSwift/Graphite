import Testing
import GraphiteCore
import Graphite2D
@testable import GraphiteText

@Suite struct JustifiedTextTests {

    private let fonts = FontRegistry()
    private let port = Port(pixels: PixelBuffer(bounds: Rect(top: 0, left: 0, bottom: 20, right: 300), format: .indexed(depth: 1)))

    private func bytes(_ text: String) -> [UInt8] { Array(text.utf8) }

    private func width(_ text: String) -> Double { Double(port.textWidth(macRoman: bytes(text), fonts: fonts)) }

    private func line(_ text: String, slop: Double) -> JustifiedText {
        JustifiedText(bytes(text), slop: Fixed(slop), port: port, fonts: fonts)
    }

    @Test func slopIsSharedAmongSpaces() {
        let line = line("a b c", slop: 5)
        #expect(line.spaceExtra == 2.5)
        #expect(line.positions[1] == width("a"))
        #expect(line.positions[2] == width("a ") + 2.5)
        #expect(line.width == width("a b c") + 5)
        // Text without a space can't take any.
        #expect(self.line("word", slop: 5).width == width("word"))
        #expect(self.line("", slop: 5).positions == [0])
    }

    @Test func halvesOfACharacter() {
        let line = line("ab", slop: 0)
        let start = line.positions[1], end = line.positions[2]
        // The pixel where two meet is the first's.
        #expect(line.hit(at: start) == .init(offset: 1, isLeading: false, remaining: nil))
        #expect(line.hit(at: start + 1) == .init(offset: 1, isLeading: true, remaining: nil))
        #expect(line.hit(at: (start + end) / 2) == .init(offset: 1, isLeading: true, remaining: nil))
        #expect(line.hit(at: end) == .init(offset: 2, isLeading: false, remaining: nil))
        #expect(line.hit(at: 0) == .init(offset: 0, isLeading: false, remaining: nil))
        #expect(line.hit(at: -1) == .init(offset: 0, isLeading: false, remaining: nil))
        #expect(line.hit(at: end + 3) == .init(offset: 2, isLeading: true, remaining: 3))
    }

    @Test func drawingLeavesThePenAtTheEnd() {
        port.pen.location = Point(v: 12, h: 10)
        port.drawJustified(bytes("a b"), slop: Fixed(7), fonts: fonts)
        #expect(port.pen.location == Point(v: 12, h: 17 + Int16(width("a b"))))
    }

    @Test func lineBreaks() {
        func find(_ text: String, _ width: Double, first: Bool = true) -> (LineBreakKind, Int) {
            let found = port.lineBreak(bytes(text), from: 0, to: text.utf8.count, width: width, isFirstRun: first, fonts: fonts)
            return (found.kind, found.offset)
        }
        // The line has to be wider than the text.
        #expect(find("one two", width("one two") + 1) == (.overflow, 7))
        #expect(find("one two", width("one two")) == (.word, 4))
        // The spaces at a break need no room.
        #expect(find("one   two", width("one") + 1) == (.word, 6))
        #expect(find("one   ", width("one") + 1) == (.word, 6))
        #expect(find("one-two", width("one-tw")) == (.word, 4))
        #expect(find("wonderful", width("won") + 1) == (.character, 3))
        #expect(find("wonderful", width("won") + 1, first: false) == (.word, 0))
        #expect(find("wonderful", 0) == (.character, 1))
        #expect(find("one\rtwo", 1000) == (.word, 4))
    }

    @Test func lineBreaksBeforeTheRun() {
        let text = bytes("one two")
        // The word starts before the run does.
        let found = port.lineBreak(text, from: 5, to: 7, width: 1, isFirstRun: true, fonts: fonts)
        #expect(found == (.word, 4, nil))
        let fitting = port.lineBreak(text, from: 4, to: 7, width: width("two") + 5, isFirstRun: true, fonts: fonts)
        #expect(fitting == (.overflow, 7, 5))
    }

    @Test func truncation() {
        func cut(_ text: String, _ width: Double, middle: Bool = false) -> [UInt8]? {
            port.truncated(bytes(text), to: Int(width), middle: middle, fonts: fonts)
        }
        #expect(cut("Macintosh", width("Macintosh")) == bytes("Macintosh"))
        let end = cut("Macintosh", width("Macintosh") - 1)
        #expect(end?.last == 0xC9 && end?.first == 0x4D)
        let middle = cut("Macintosh", width("Macintosh") - 1, middle: true)
        #expect(middle?.contains(0xC9) == true && middle?.last == 0x68)
        // Room for the ellipsis alone isn't enough.
        let ellipsis = Double(port.textWidth(macRoman: [0xC9], fonts: fonts))
        #expect(cut("Macintosh", ellipsis) == nil)
        #expect(cut("Macintosh", ellipsis + 1) == [0xC9])
    }

    @Test func formatRuns() {
        func order(_ lineIsRightToLeft: Bool, _ rightToLeft: Set<Int16>) -> [Int16] {
            formatOrder(from: 1, to: 5, lineIsRightToLeft: lineIsRightToLeft) { rightToLeft.contains($0) }
        }
        #expect(order(false, []) == [1, 2, 3, 4, 5])
        #expect(order(false, [2, 3]) == [1, 3, 2, 4, 5])
        #expect(order(true, [1, 2, 3, 4, 5]) == [5, 4, 3, 2, 1])
        #expect(order(true, [1, 4, 5]) == [5, 4, 2, 3, 1])
        #expect(formatOrder(from: 3, to: 2, lineIsRightToLeft: false) { _ in false }.isEmpty)
    }

    @Test func lengthAndPortion() {
        #expect(visibleLength(bytes("ab  ")) == 2)
        #expect(visibleLength(bytes("   ")) == 0)
        // 1/32 of the size for each space.
        #expect(justifiedPortion(bytes("a b c"), size: 9) == Fixed(rawValue: 36864))
        #expect(justifiedPortion(bytes("a b"), size: 24, numerator: 3) == Fixed(rawValue: 147_456))
        #expect(justifiedPortion(bytes("word"), size: 9) == Fixed(0))
    }
}
