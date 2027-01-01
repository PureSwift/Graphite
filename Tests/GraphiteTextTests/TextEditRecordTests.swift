import Testing
import GraphiteCore
import Graphite2D
import GraphiteText

@Suite struct TextEditRecordTests {

    let fonts = FontRegistry()

    private func bytes(_ string: String) -> [UInt8] { Array(string.utf8) }

    /// The width of text in the system font, as the record measures it.
    private func width(_ string: String) -> Int {
        let port = Port(portRect: .zero)
        return string.utf8.reduce(0) { $0 + port.textWidth(macRoman: [$1], fonts: fonts) }
    }

    /// A record whose destination is as wide as `fitting`, 4 in from a view
    /// `lines` lines high.
    private func record(fitting: String = "hello world", lines: Int = 4, styled: Bool = false) -> TextEditRecord {
        let probe = TextEditRecord(destRect: .zero, viewRect: .zero, styled: styled, fonts: fonts)
        let height = Int(styled ? probe.getStyle(at: 0).lineHeight : Int(probe.lineHeight))
        let destination = Rect(top: 10, left: 24, bottom: Int16(10 + lines * height), right: Int16(24 + width(fitting)))
        return TextEditRecord(destRect: destination, viewRect: destination.insetBy(dh: -4, dv: 0), styled: styled, fonts: fonts)
    }

    private func port(depth: Int = 1) -> Port {
        let pixels = PixelBuffer(bounds: Rect(top: 0, left: 0, bottom: 120, right: 160), format: PixelFormat(depth: depth)!)
        let port = Port(pixels: pixels)
        port.perform(.erase, rect: port.portRect)
        return port
    }

    /// The points where two ports' pixels differ.
    private func differences(_ a: Port, _ b: Port) -> Set<Point> {
        var points: Set<Point> = []
        for v in a.portRect.top ..< a.portRect.bottom {
            for h in a.portRect.left ..< a.portRect.right {
                let point = Point(v: v, h: h)
                if a.pixels!.color(at: point) != b.pixels!.color(at: point) { points.insert(point) }
            }
        }
        return points
    }

    private func points(in rects: [Rect]) -> Set<Point> {
        var points: Set<Point> = []
        for rect in rects {
            for v in rect.top ..< rect.bottom {
                for h in rect.left ..< rect.right { points.insert(Point(v: v, h: h)) }
            }
        }
        return points
    }

    // MARK: Lines

    @Test func newRecordIsEmpty() {
        let record = record()
        #expect(record.teLength == 0 && record.nLines == 0 && record.lineStarts == [0])
        #expect(record.selStart == 0 && record.selEnd == 0)
        #expect(!record.isActive && !record.caretState && !record.isStyled && !record.crOnly)
        #expect(record.lineHeight > 0 && record.fontAscent > 0 && record.fontAscent < record.lineHeight)
        #expect(record.just == .flushDefault)
    }

    @Test func linesBreakAtWordsAndReturns() {
        var record = record()
        record.setText(bytes("hello world again\rend"))
        #expect(record.text == bytes("hello world again\rend") && record.string == "hello world again\rend")
        #expect(record.teLength == 21 && record.nLines == 3)
        #expect(record.lineStarts == [0, 12, 18, 21])
        // TESetText leaves the insertion point at the end.
        #expect(record.selStart == 21 && record.selEnd == 21)

        record.crOnly = true
        record.calText()
        #expect(record.lineStarts == [0, 18, 21])

        record.crOnly = false
        record.destRect.right = record.destRect.left + Int16(max(width("hello"), width("world"), width("again")))
        record.calText()
        #expect(record.lineStarts == [0, 6, 12, 18, 21])
    }

    @Test func heights() {
        var record = record()
        let line = Int(record.lineHeight)
        record.setText(bytes("hello world again\rend\r"))
        #expect(record.nLines == 3)
        #expect(record.getHeight(ofLines: 0 ..< 3) == 3 * line)
        #expect(record.getHeight(ofLines: 1 ..< 2) == line)
        #expect(record.getHeight(ofLines: 2 ..< 99) == line)
        // The empty line after the final return.
        #expect(record.textHeight == 4 * line)
    }

    @Test func textIsCutAtTheLimit() {
        var record = record()
        record.setText([UInt8](repeating: 0x61, count: 40_000))
        #expect(record.teLength == 32_767)
        let r1 = record.key(0x62)
        #expect(!r1)
        let r2 = record.insert([0x62])
        #expect(!r2)
        let r3 = record.paste(from: TextEditScrap(text: [0x62]))
        #expect(!r3)
        #expect(record.teLength == 32_767)
        let r4 = record.key(0x08)
        #expect(r4 && record.teLength == 32_766)
    }

    // MARK: Keys

    @Test func typingAndBackspace() {
        var record = record()
        for character in bytes("ab\rc") {
            let typed = record.key(character)
            #expect(typed)
        }
        #expect(record.text == bytes("ab\rc") && record.lineStarts == [0, 3, 4])
        #expect(record.selStart == 4 && record.selEnd == 4)

        let r6 = record.key(0x08)
        #expect(r6)
        #expect(record.text == bytes("ab\r") && record.selStart == 3)

        record.setSelect(0, 2)
        let r7 = record.key(0x08)
        #expect(r7)
        #expect(record.text == bytes("\r") && record.selStart == 0 && record.selEnd == 0)
        // Nothing before the start to take away.
        let r8 = record.key(0x08)
        #expect(!r8 && record.text == bytes("\r"))

        record.setText(bytes("abcd"))
        record.setSelect(1, 3)
        let r9 = record.key(0x58)
        #expect(r9)
        #expect(record.text == bytes("aXd") && record.selStart == 2 && record.selEnd == 2)
    }

    @Test func arrows() {
        var record = record()
        record.setText(bytes("hello world again"))
        record.setSelect(3, 3)
        let r10 = record.key(0x1D)
        #expect(!r10 && record.selStart == 4)
        let r11 = record.key(0x1C)
        let r12 = record.key(0x1C)
        #expect(!r11 && !r12 && record.selStart == 2 && record.selEnd == 2)
        // Down to the second line, at the same distance across.
        record.key(0x1F)
        #expect(record.selStart == record.getOffset(Point(v: record.destRect.top + record.lineHeight,
                                                          h: record.destRect.left + Int16(width("he")))))
        #expect(record.selStart >= 12)
        record.key(0x1E)
        #expect(record.selStart == 2)
        // Up from the first line is the start; down from the last the end.
        record.key(0x1E)
        #expect(record.selStart == 0)
        record.key(0x1F)
        record.key(0x1F)
        #expect(record.selStart == 17)
        // An arrow collapses a selection to its end.
        record.setSelect(2, 5)
        record.key(0x1C)
        #expect(record.selStart == 2 && record.selEnd == 2)
        record.setSelect(2, 5)
        record.key(0x1D)
        #expect(record.selStart == 5 && record.selEnd == 5)
    }

    // MARK: Clicks

    @Test func pointsAndOffsets() {
        var record = record()
        record.setText(bytes("hello world again"))
        let top = record.destRect.top, left = record.destRect.left, line = record.lineHeight
        #expect(record.getOffset(Point(v: top + 2, h: left + Int16(width("he")) + 1)) == 2)
        #expect(record.getOffset(Point(v: top + line + 2, h: left + Int16(width("ag")) + 1)) == 14)
        #expect(record.getOffset(Point(v: top - 5, h: left + 30)) == 0)
        #expect(record.getOffset(Point(v: top + 10 * line, h: left)) == 17)
        #expect(record.getOffset(Point(v: top + 2, h: left - 3)) == 0)
        // The bottom left of the character.
        #expect(record.getPoint(2) == Point(v: top + line, h: left + Int16(width("he"))))
        #expect(record.getPoint(14) == Point(v: top + 2 * line, h: left + Int16(width("ag"))))

        record.just = .flushRight
        #expect(record.getPoint(12) == Point(v: top + 2 * line, h: record.destRect.right - Int16(width("again"))))
    }

    @Test func clicksSelect() {
        var record = record()
        record.setText(bytes("hello world again"))
        let top = record.destRect.top, left = record.destRect.left, line = record.lineHeight
        let inHello = Point(v: top + 2, h: left + Int16(width("he")) + 1)
        let inAgain = Point(v: top + line + 2, h: left + Int16(width("ag")) + 1)

        record.click(at: inHello, ticks: 100)
        #expect(record.selStart == 2 && record.selEnd == 2)
        #expect(record.clickLoc == 2 && record.clickTime == 100)

        // Shift extends from the insertion point.
        record.click(at: inAgain, extend: true, ticks: 400)
        #expect(record.selStart == 2 && record.selEnd == 14)

        // The mouse moving with the button down.
        record.click(at: inHello, ticks: 800)
        record.drag(to: inAgain)
        #expect(record.selStart == 2 && record.selEnd == 14)
        record.drag(to: Point(v: top + 2, h: left))
        #expect(record.selStart == 0 && record.selEnd == 2)

        // A second click in time selects the word, and dragging goes by words.
        record.click(at: inHello, ticks: 2000)
        record.click(at: inHello, ticks: 2010)
        #expect(record.selStart == 0 && record.selEnd == 5)
        record.drag(to: inAgain)
        #expect(record.selStart == 0 && record.selEnd == 17)

        // Too late to be a double click.
        record.click(at: inHello, ticks: 3000)
        record.click(at: inHello, ticks: 3100)
        #expect(record.selStart == 2 && record.selEnd == 2)
    }

    // MARK: The scrap

    @Test func cutCopyPasteDeleteInsert() {
        var record = record()
        var scrap = TextEditScrap()
        record.setText(bytes("hello world"))
        record.setSelect(0, 6)
        record.copy(to: &scrap)
        #expect(scrap.text == bytes("hello ") && scrap.styles.isEmpty && record.teLength == 11)

        record.cut(to: &scrap)
        #expect(record.text == bytes("world") && record.selStart == 0 && record.selEnd == 0)

        record.setSelect(5, 5)
        let r13 = record.paste(from: TextEditScrap(text: bytes(" again")))
        #expect(r13)
        #expect(record.text == bytes("world again") && record.selStart == 11)

        record.setSelect(0, 5)
        let r14 = record.paste(from: scrap)
        #expect(r14)
        #expect(record.text == bytes("hello  again") && record.selStart == 6 && record.selEnd == 6)

        record.setSelect(5, 6)
        record.delete()
        #expect(record.text == bytes("hello again") && record.selStart == 5)

        // TEInsert puts text before the selection, which stays.
        record.setSelect(6, 11)
        let r15 = record.insert(bytes("once "))
        #expect(r15)
        #expect(record.text == bytes("hello once again") && record.selStart == 11 && record.selEnd == 16)

        // Copying an insertion point empties the scrap.
        record.setSelect(3, 3)
        record.copy(to: &scrap)
        #expect(scrap.text.isEmpty)
    }

    // MARK: Activation and the caret

    @Test func caretBlinks() {
        var record = record()
        record.setText(bytes("hello"))
        let r16 = record.idle(ticks: 100)
        #expect(!r16)
        record.activate()
        #expect(record.isActive && !record.caretState)
        let r17 = record.idle(ticks: 100)
        #expect(r17 && record.caretState && record.caretTime == 100)
        let r18 = record.idle(ticks: 120)
        #expect(!r18 && record.caretState)
        let r19 = record.idle(ticks: 132)
        #expect(r19 && !record.caretState)
        let r20 = record.idle(ticks: 140, caretInterval: 8)
        #expect(r20 && record.caretState)
        // A selection has no caret.
        record.setSelect(0, 3)
        let r21 = record.idle(ticks: 500)
        #expect(!record.caretState && !r21)
        record.deactivate()
        #expect(!record.isActive && !record.caretState)
    }

    // MARK: Drawing

    @Test func selectionRectangles() {
        var record = record()
        record.setText(bytes("hello world again"))
        let dest = record.destRect, line = record.lineHeight
        #expect(record.selectionRects.isEmpty)
        record.setSelect(2, 14)
        #expect(record.selectionRects == [
            Rect(top: dest.top, left: dest.left + Int16(width("he")), bottom: dest.top + line, right: dest.right),
            Rect(top: dest.top + line, left: dest.left, bottom: dest.top + 2 * line, right: dest.left + Int16(width("ag"))),
        ])
        record.setSelect(14, 14)
        let h = dest.left + Int16(width("ag"))
        #expect(record.caretRect == Rect(top: dest.top + line, left: h - 1, bottom: dest.top + 2 * line, right: h))
    }

    @Test func updateHighlightsTheSelection() {
        var record = record()
        record.setText(bytes("hello world again"))
        record.setSelect(2, 14)
        let plain = port(), selected = port()
        record.update(record.viewRect, in: plain)
        #expect(!differences(plain, port()).isEmpty)
        // An inactive record shows no selection.
        record.update(record.viewRect, in: selected)
        #expect(differences(plain, selected).isEmpty)

        record.activate()
        record.update(record.viewRect, in: selected)
        #expect(differences(plain, selected) == points(in: record.selectionRects))

        // Deactivating takes the highlighting away where it was drawn.
        record.deactivate(in: selected)
        #expect(differences(plain, selected).isEmpty)
    }

    @Test func updateDrawsTheCaret() {
        var record = record()
        record.setText(bytes("hello"))
        record.setSelect(0, 0)
        let plain = port(), active = port()
        record.update(record.viewRect, in: plain)
        record.activate(in: active)
        record.update(record.viewRect, in: active)
        #expect(differences(plain, active).isEmpty)
        // The caret is a pixel left of the first character, inside the view.
        let r22 = record.idle(ticks: 40, in: active)
        #expect(r22)
        #expect(differences(plain, active) == points(in: [record.caretRect]))
        let r23 = record.idle(ticks: 80, in: active)
        #expect(r23)
        #expect(differences(plain, active).isEmpty)
        let r24 = record.idle(ticks: 120)
        #expect(r24)
        record.update(record.viewRect, in: active)
        #expect(differences(plain, active) == points(in: [record.caretRect]))
    }

    @Test func updateKeepsToTheViewAndThePort() {
        var record = record(lines: 2)
        record.setText(bytes("hello world again\rand more\rand more"))
        let drawn = port()
        drawn.text = TextSettings(font: 4, face: 1, size: 9)
        drawn.move(to: Point(v: 3, h: 5))
        let clip = drawn.clipRegion
        record.activate()
        record.setSelect(0, record.teLength)
        record.update(drawn.portRect, in: drawn)
        #expect(drawn.text == TextSettings(font: 4, face: 1, size: 9))
        #expect(drawn.pen.location == Point(v: 3, h: 5) && drawn.clipRegion == clip && !drawn.isHighlighting)
        let changed = differences(drawn, port())
        #expect(!changed.isEmpty && changed.allSatisfy { record.viewRect.contains($0) })

        // Only the part of the view that is in the update rectangle.
        let partly = port()
        let top = Rect(top: record.viewRect.top, left: record.viewRect.left, bottom: record.viewRect.top + 5,
                       right: record.viewRect.right)
        record.update(top, in: partly)
        let part = differences(partly, port())
        #expect(!part.isEmpty && part.allSatisfy { top.contains($0) })
    }

    @Test func textBox() {
        let box = Rect(top: 20, left: 30, bottom: 60, right: Int16(30 + width("hello world")))
        let drawn = port()
        drawn.perform(.paint, rect: drawn.portRect)
        TextEditRecord.textBox(bytes("hello world again"), in: box, just: .center, port: drawn, fonts: fonts)
        let blank = port()
        blank.perform(.paint, rect: blank.portRect)
        let changed = differences(drawn, blank)
        // The box is erased, and the text drawn in it.
        #expect(changed.allSatisfy { box.contains($0) })
        #expect(changed.count < box.width * box.height && changed.count > box.width * box.height / 2)
        #expect(drawn.pixels!.color(at: Point(v: 59, h: 30)) == .white)
    }

    // MARK: Scrolling

    @Test func scrollMovesTheDestination() {
        var record = record()
        let original = record.destRect
        record.scroll(dh: -3, dv: -20)
        #expect(record.destRect == original.offsetBy(dh: -3, dv: -20))
        record.scroll(dh: 3, dv: 20)
        #expect(record.destRect == original)
    }

    @Test func pinScrollStopsAtTheText() {
        var record = record(lines: 2)
        let line = Int(record.lineHeight)
        let original = record.destRect
        // Five lines in a view of two.
        record.setText(bytes("a\rb\rc\rd\re"))
        #expect(record.nLines == 5)
        record.pinScroll(dh: 0, dv: -line)
        #expect(record.destRect == original.offsetBy(dh: 0, dv: Int16(-line)))
        // No further than the last line at the view's bottom.
        record.pinScroll(dh: 0, dv: -10 * line)
        #expect(record.destRect == original.offsetBy(dh: 0, dv: Int16(-3 * line)))
        record.pinScroll(dh: 0, dv: -1)
        #expect(record.destRect == original.offsetBy(dh: 0, dv: Int16(-3 * line)))
        // Nor back past the first line at the view's top.
        record.pinScroll(dh: 0, dv: 10 * line)
        #expect(record.destRect == original)
        record.pinScroll(dh: 0, dv: 5)
        #expect(record.destRect == original)

        // Text that fits doesn't scroll.
        record.setText(bytes("a"))
        record.pinScroll(dh: 0, dv: -line)
        #expect(record.destRect == original)
    }

    @Test func selViewFollowsTheSelection() {
        var record = record(lines: 2)
        let line = Int(record.lineHeight)
        let original = record.destRect
        record.setText(bytes("a\rb\rc\rd\re"))
        // Without TEAutoView nothing scrolls.
        record.selView()
        #expect(record.destRect == original)

        record.autoView = true
        record.selView()
        #expect(record.destRect == original.offsetBy(dh: 0, dv: Int16(-3 * line)))
        record.setSelect(0, 0)
        #expect(record.destRect == original)
        // Typing past the bottom scrolls a line.
        record.setText(bytes("a\rb"))
        record.key(0x0D)
        #expect(record.destRect == original.offsetBy(dh: 0, dv: Int16(-line)))
    }

    // MARK: Styles

    @Test func styledRecord() {
        var record = record(styled: true)
        #expect(record.isStyled && record.lineHeight == -1 && record.fontAscent == -1)
        record.setText(bytes("hello\rworld"))
        let small = record.getStyle(at: 0)
        #expect(record.getHeight(ofLines: 0 ..< 2) == 2 * small.lineHeight)

        // A larger size makes its line taller.
        record.setSelect(6, 11)
        record.setStyle(TextEditStyle(font: 0, size: 24), mode: .size)
        let big = record.getStyle(at: 6)
        #expect(big.style.size == 24 && big.lineHeight > small.lineHeight)
        #expect(record.getStyle(at: 0).lineHeight == small.lineHeight)
        #expect(record.getHeight(ofLines: 0 ..< 2) == small.lineHeight + big.lineHeight)
        #expect(record.styles?.runs.map(\.start) == [0, 6])
        #expect(record.selectionRects.first?.height == big.lineHeight)

        // Copied text keeps its styles, and pasting puts them in.
        var scrap = TextEditScrap()
        record.setSelect(4, 8)
        record.copy(to: &scrap)
        #expect(scrap.text == bytes("o\rwo") && scrap.styles.map(\.start) == [0, 2])
        record.setSelect(0, 0)
        record.paste(from: scrap)
        #expect(record.text == bytes("o\rwohello\rworld"))
        #expect(record.styles?.runs.map(\.start) == [0, 2, 4, 10])

        // A style set at an insertion point is the next typing's.
        record.setSelect(7, 7)
        record.setStyle(TextEditStyle(font: 0, face: 1, size: 0), mode: .face)
        #expect(record.insertionStyle?.face == 1)
        record.key(0x58)
        #expect(record.getStyle(at: 7).style.face == 1 && record.getStyle(at: 8).style.face == 0)
        #expect(record.insertionStyle == nil)

        // Drawing a styled record stays in its view.
        let drawn = port(depth: 8)
        record.update(record.viewRect, in: drawn)
        let changed = differences(drawn, port(depth: 8))
        #expect(!changed.isEmpty && changed.allSatisfy { record.viewRect.contains($0) })
    }
}
