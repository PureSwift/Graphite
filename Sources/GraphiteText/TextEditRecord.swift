// TextEdit's edit record: what TERec carries, and what the TextEdit
// routines do with it, over TextEditBuffer's text and selection,
// TextEditLayout's lines and TextEditStyleRuns' styles. The text is the
// Mac's own bytes, a return (13) ending each line, 32,767 of them at most.
//
// The record keeps no port. The routines that drew on the Mac as they
// worked take the port to draw in, and without one only change the record,
// leaving the host to call `update`. As on the Mac, a program that changes
// the destination rectangle, the font or `crOnly` itself calls `calText`.

import GraphiteCore
import Graphite2D

/// TextEdit's private scrap: the text TECut and TECopy took, and its styles
/// if the record had them, their starts counted from the scrap's start.
public struct TextEditScrap: Hashable, Sendable {

    public var text: [UInt8]

    /// Empty for text from a record with one style.
    public var styles: [TextEditStyleRun]

    public init(text: [UInt8] = [], styles: [TextEditStyleRun] = []) {
        self.text = text
        self.styles = styles
    }
}

/// An edit record, TERec: a destination rectangle the text is laid out in,
/// a view rectangle it shows through, the text, its selection and its lines.
public struct TextEditRecord: Sendable {

    // MARK: The record's fields

    /// The rectangle the text is laid out in; its width breaks the lines,
    /// and scrolling moves it. Call `calText` after changing its width.
    public var destRect: Rect

    /// The rectangle the text shows through.
    public var viewRect: Rect

    /// The height of each line, ascent to ascent; -1 in a styled record,
    /// whose lines each have their own.
    public var lineHeight: Int16

    /// How far below a line's top its baseline is; -1 in a styled record.
    public var fontAscent: Int16

    /// The alignment of each line in the destination.
    public var just: TextEditAlignment

    /// Whether lines end only at returns, rather than also before a word
    /// that would pass the destination's right edge. On the Mac the field
    /// is an integer, negative for returns only.
    public var crOnly: Bool

    /// The font, face, size and mode of a record with one style, and of a
    /// styled record the mode alone.
    public var txFont: Int16
    public var txFace: UInt8
    public var txSize: Int16
    public var txMode: TransferMode

    /// Whether the record scrolls the selection into view as it changes:
    /// TEAutoView.
    public var autoView = false

    /// Whether the record is active, which shows its selection or caret.
    public private(set) var isActive = false

    /// Whether the caret is showing now, in its blink.
    public private(set) var caretState = false

    /// The tick count when the caret last blinked.
    public private(set) var caretTime: UInt32 = 0

    /// The tick count and offset of the last click, which a double click is
    /// told by: clickTime and clikLoc.
    public private(set) var clickTime: UInt32 = 0
    public private(set) var clickLoc: Int?

    /// The styles of a record TEStyleNew made; nil for one of TENew's.
    public private(set) var styles: TextEditStyleRuns?

    /// The style the next text typed takes, set by a style change with an
    /// empty selection, until the selection moves.
    public private(set) var insertionStyle: TextEditStyle?

    /// The fonts the text is measured and drawn with.
    public let fonts: FontRegistry

    private var buffer = TextEditBuffer()
    private var layout = TextEditLayout(text: [], width: 0, advances: [])
    /// Each line's ascent in a styled record, and the height and ascent of
    /// a line after the last.
    private var lineAscents: [Int] = []
    private var trailingHeight = 1
    private var trailingAscent = 0
    private var tracking: TextEditClick?

    // MARK: TENew, TEStyleNew

    /// TENew, or TEStyleNew with `styled`: an empty, inactive record whose
    /// text is in the font, face, size and mode given.
    public init(destRect: Rect, viewRect: Rect, text settings: TextSettings = TextSettings(), styled: Bool = false,
                fonts: FontRegistry) {
        self.destRect = destRect
        self.viewRect = viewRect
        self.fonts = fonts
        just = .flushDefault
        crOnly = false
        txFont = settings.font
        txFace = settings.face
        txSize = settings.size
        txMode = settings.mode
        let metrics = TextEditMeasure(fonts: fonts).metrics(settings)
        if styled {
            styles = TextEditStyleRuns(style: TextEditStyle(font: settings.font, face: settings.face, size: settings.size))
            lineHeight = -1
            fontAscent = -1
        } else {
            lineHeight = Int16(clamping: metrics.height)
            fontAscent = Int16(clamping: metrics.ascent)
        }
        trailingHeight = metrics.height
        trailingAscent = metrics.ascent
        calText()
    }

    /// TENew and TEStyleNew as the Mac had them: the font, face, size and
    /// mode are the port's.
    public init(destRect: Rect, viewRect: Rect, port: Port, styled: Bool = false, fonts: FontRegistry) {
        self.init(destRect: destRect, viewRect: viewRect, text: port.text, styled: styled, fonts: fonts)
    }

    // MARK: Text and lines

    /// Whether TEStyleNew made the record.
    public var isStyled: Bool { styles != nil }

    /// TEGetText: the text's bytes.
    public var text: [UInt8] { buffer.text }

    /// The text as a string, read as MacRoman.
    public var string: String { MacRoman.decode(buffer.text) }

    /// teLength: how many bytes the text has.
    public var teLength: Int { buffer.text.count }

    /// selStart and selEnd: the selection's first offset and the offset
    /// after it. Equal, they are the insertion point.
    public var selStart: Int { buffer.selectionStart }
    public var selEnd: Int { buffer.selectionEnd }
    public var selection: Range<Int> { buffer.selection }

    /// nLines: how many lines the text has. An empty text has none, and the
    /// empty line after a final return isn't counted.
    //
    // Inside Macintosh doesn't say whether Mac OS 9 counts the empty line
    // after a final return; this is TextEditLayout's count.
    public var nLines: Int { layout.lineCount }

    /// lineStarts: each line's first offset, then the text's length.
    public var lineStarts: [Int] { layout.starts }

    /// The lines as laid out, for a host that places things by them.
    public var lines: TextEditLayout { layout }

    /// TESetText: new text, cut to the limit, with the insertion point at
    /// its end. A styled record's text is all in its first style. Nothing
    /// is drawn; the host calls `update`.
    public mutating func setText(_ bytes: [UInt8]) {
        buffer.setText(bytes)
        if let first = styles?.runs.first { styles = TextEditStyleRuns(style: first.style) }
        insertionStyle = nil
        tracking = nil
        calText()
    }

    /// TECalText: breaks the text into lines again, after the destination,
    /// the font or `crOnly` changed.
    public mutating func calText() {
        let measure = TextEditMeasure(fonts: fonts)
        let width = destRect.width
        guard let styles else {
            layout = TextEditLayout(text: buffer.text, width: width, wraps: !crOnly, advance: measure.widths(settings))
            trailingHeight = max(Int(lineHeight), 1)
            trailingAscent = Int(fontAscent)
            lineAscents = []
            return
        }
        let text = buffer.text
        var lines = TextEditLayout(text: text, width: width, wraps: !crOnly,
                                   advances: styles.advances(of: text) { measure.widths(settings(for: $0)) })
        // A line is as high as the tallest of its styles.
        var heights: [Int] = [], ascents: [Int] = []
        for line in 0 ..< lines.lineCount {
            let start = lines.starts[line], end = max(lines.starts[line + 1], start + 1)
            var ascent = 0, below = 0
            for run in styles.indices(from: start, to: end) {
                let metrics = measure.metrics(settings(for: styles.runs[run].style))
                ascent = max(ascent, metrics.ascent)
                below = max(below, metrics.height - metrics.ascent)
            }
            heights.append(max(ascent + below, 1))
            ascents.append(ascent)
        }
        lines.lineHeights = heights
        layout = lines
        lineAscents = ascents
        let last = measure.metrics(settings(for: insertionStyle ?? styles.style(before: text.count)))
        trailingHeight = last.height
        trailingAscent = last.ascent
    }

    /// The height asked of the layout for a line it has none of its own for.
    var baseLineHeight: Int { trailingHeight }

    /// A line's height and the distance from its top to its baseline.
    func metrics(ofLine line: Int) -> (height: Int, ascent: Int) {
        (layout.height(ofLine: line, lineHeight: trailingHeight),
         line >= 0 && line < lineAscents.count ? lineAscents[line] : trailingAscent)
    }

    /// The font, face, size and mode of a record with one style.
    var settings: TextSettings { TextSettings(font: txFont, face: txFace, size: txSize, mode: txMode) }

    func settings(for style: TextEditStyle) -> TextSettings {
        TextSettings(font: style.font, face: style.face, size: style.size, mode: txMode)
    }

    // MARK: Geometry

    /// TEGetOffset: the offset of the character nearest a point. Above the
    /// text is its start, and below it its end.
    public func getOffset(_ point: Point) -> Int {
        layout.offset(at: point, in: destRect, lineHeight: trailingHeight, alignment: just)
    }

    /// TEGetPoint: the bottom left of the character at an offset.
    //
    // Inside Macintosh: Text gives the bottom left; whether Mac OS 9 means
    // the line's bottom or its baseline in a record with one style isn't
    // said, and this is the line's bottom.
    public func getPoint(_ offset: Int) -> Point {
        let place = layout.place(of: offset, in: destRect, lineHeight: trailingHeight, alignment: just)
        return Point(v: Int16(clamping: Int(place.point.v) + metrics(ofLine: place.line).height), h: place.point.h)
    }

    /// TEGetHeight: the height of some of the lines, counted from 0 and cut
    /// to the lines there are.
    //
    // TEGetHeight itself takes an ending and a starting line and counts
    // both in. Inside Macintosh numbers them from 1; a caller with the
    // Toolbox's arguments passes `startLine - 1 ..< endLine`.
    public func getHeight(ofLines lines: Range<Int>) -> Int {
        let first = min(max(lines.lowerBound, 0), nLines), last = min(max(lines.upperBound, first), nLines)
        return layout.top(ofLine: last, lineHeight: trailingHeight) - layout.top(ofLine: first, lineHeight: trailingHeight)
    }

    /// The height of all the text, the empty line after a final return
    /// included.
    public var textHeight: Int { layout.height(lineHeight: trailingHeight) }

    /// The rectangles that highlight the selection: one for each line it
    /// covers, to the destination's right edge on all but the last. Empty
    /// for an insertion point.
    public var selectionRects: [Rect] {
        layout.highlight(from: selStart, to: selEnd, in: destRect, lineHeight: trailingHeight, alignment: just)
    }

    /// The caret's rectangle: a pixel wide and a line high, just left of the
    /// character at the insertion point.
    //
    // TextEdit draws the caret a pixel left of the character's origin,
    // which is why a program insets the destination from the view; the
    // exact column isn't in Inside Macintosh.
    public var caretRect: Rect {
        let place = layout.place(of: selStart, in: destRect, lineHeight: trailingHeight, alignment: just)
        let bottom = Int16(clamping: Int(place.point.v) + metrics(ofLine: place.line).height)
        return Rect(top: place.point.v, left: place.point.h &- 1, bottom: bottom, right: place.point.h)
    }

    // MARK: Selection

    /// TESetSelect: offsets past the end are the end, and the two are put
    /// in order.
    public mutating func setSelect(_ start: Int, _ end: Int, in port: Port? = nil) {
        buffer.select(start, end)
        selectionMoved()
        redraw(port)
    }

    /// TEClick, as the button goes down: the insertion point goes to the
    /// character nearest the point; with `extend` (Shift) the selection
    /// reaches there instead; and a second click at the same character
    /// within `doubleTime` ticks selects the word. TEClick then followed
    /// the mouse until the button came up: the host calls `drag` as it
    /// moves.
    public mutating func click(at point: Point, extend: Bool = false, ticks: UInt32, doubleTime: UInt32 = 32,
                               in port: Port? = nil) {
        let offset = getOffset(point)
        let double = !extend && TextEditClick.isDoubleClick(at: offset, time: ticks, lastOffset: clickLoc,
                                                            lastTime: clickTime, interval: doubleTime)
        tracking = TextEditClick(at: offset, extend: extend, double: double, buffer: &buffer)
        clickTime = ticks
        clickLoc = offset
        caretTime = ticks
        selectionMoved()
        redraw(port)
    }

    /// The mouse moved with the button down after `click`: the selection
    /// reaches from where the click began to the character nearest the
    /// point, by whole words after a double click. With `autoView`, a
    /// point above or below the view scrolls a line toward it.
    public mutating func drag(to point: Point, in port: Port? = nil) {
        guard let tracking else { return }
        if autoView {
            if point.v < viewRect.top {
                pin(dh: 0, dv: Int(metrics(ofLine: 0).height))
            } else if point.v >= viewRect.bottom {
                pin(dh: 0, dv: -trailingHeight)
            }
        }
        tracking.move(to: getOffset(point), buffer: &buffer)
        insertionStyle = nil
        redraw(port)
    }

    private mutating func selectionMoved() {
        insertionStyle = nil
        caretState = isActive && selection.isEmpty
        if isStyled { restyleTrailingLine() }
        scrollSelectionIntoView()
    }

    // MARK: Editing

    /// TEKey: Backspace (8) takes the selection, or the character before
    /// the insertion point, away; the arrows (28 to 31) move the insertion
    /// point; and any other character, Return (13) among them, replaces the
    /// selection. True when the text changed: false for an arrow, for
    /// Backspace at the start, and for a character past the limit.
    //
    // TEKey takes no modifiers, so Shift with an arrow doesn't extend the
    // selection, and byte 127 is typed like any other: Inside Macintosh
    // gives TEKey no forward delete.
    @discardableResult
    public mutating func key(_ character: UInt8, in port: Port? = nil) -> Bool {
        var changed = false
        switch character {
        case 0x08:
            if selection.isEmpty, selStart > 0 { buffer.select(selStart - 1, selStart) }
            if !selection.isEmpty { changed = replaceSelection(with: []) }
        case 0x1C ... 0x1F:
            buffer.key(character, layout: layout, destination: destRect, lineHeight: trailingHeight, alignment: just)
        default:
            changed = replaceSelection(with: [character])
        }
        tracking = nil
        if !changed { selectionMoved() }
        redraw(port)
        return changed
    }

    /// TECut: the selection goes to the scrap and out of the text.
    public mutating func cut(to scrap: inout TextEditScrap, in port: Port? = nil) {
        copy(to: &scrap)
        delete(in: port)
    }

    /// TECopy: the selection goes to the scrap, which an insertion point
    /// leaves empty.
    public func copy(to scrap: inout TextEditScrap) {
        var runs: [TextEditStyleRun] = []
        if let styles, !selection.isEmpty {
            runs = styles.indices(from: selStart, to: selEnd).map {
                TextEditStyleRun(start: max(styles.runs[$0].start, selStart) - selStart, style: styles.runs[$0].style)
            }
        }
        scrap = TextEditScrap(text: buffer.selectedText, styles: runs)
    }

    /// TEPaste: the scrap replaces the selection, the insertion point after
    /// it; a styled record takes the scrap's styles (TEStylePaste). False,
    /// changing nothing, if the text would pass the limit.
    @discardableResult
    public mutating func paste(from scrap: TextEditScrap, in port: Port? = nil) -> Bool {
        let changed = replaceSelection(with: scrap.text, styles: scrap.styles)
        redraw(port)
        return changed
    }

    /// TEDelete: the selection is taken out, and not put in the scrap.
    public mutating func delete(in port: Port? = nil) {
        replaceSelection(with: [])
        redraw(port)
    }

    /// TEInsert: text goes in before the selection, which stays selected.
    /// False, changing nothing, if the text would pass the limit.
    @discardableResult
    public mutating func insert(_ bytes: [UInt8], in port: Port? = nil) -> Bool {
        let at = selStart
        guard buffer.insertBeforeSelection(bytes) else { return false }
        styles?.inserted(at: at, count: bytes.count)
        textChanged()
        redraw(port)
        return true
    }

    /// Replaces the selection, keeping the styles in step.
    @discardableResult
    private mutating func replaceSelection(with bytes: [UInt8], styles pasted: [TextEditStyleRun] = []) -> Bool {
        let old = selection
        guard buffer.replaceSelection(with: bytes) else { return false }
        if styles != nil {
            let typed = insertionStyle, length = teLength
            styles?.deleted(from: old.lowerBound, to: old.upperBound, length: length - bytes.count)
            if !pasted.isEmpty {
                styles?.inserted(at: old.lowerBound, count: bytes.count, styles: pasted, length: length)
            } else {
                styles?.inserted(at: old.lowerBound, count: bytes.count)
                if let typed, !bytes.isEmpty {
                    styles?.set(typed, mode: .all, from: old.lowerBound, to: old.lowerBound + bytes.count, length: length)
                }
            }
        }
        textChanged()
        return true
    }

    private mutating func textChanged() {
        insertionStyle = nil
        tracking = nil
        calText()
        caretState = isActive && selection.isEmpty
        scrollSelectionIntoView()
    }

    // MARK: Styles

    /// TESetStyle: gives the selection the attributes of a style that the
    /// mode names. With an insertion point, the next text typed takes
    /// them. A record with one style is left alone.
    public mutating func setStyle(_ style: TextEditStyle, mode: TextEditStyleMode, in port: Port? = nil) {
        guard styles != nil else { return }
        if selection.isEmpty {
            let current = insertionStyle ?? styles!.style(before: selStart)
            insertionStyle = current.applying(style, mode: mode)
            restyleTrailingLine()
        } else {
            let (start, end, length) = (selStart, selEnd, teLength)
            styles?.set(style, mode: mode, from: start, to: end, length: length)
            calText()
        }
        redraw(port)
    }

    /// TEGetStyle: the style of the character at an offset, with its line's
    /// height and ascent. In a record with one style, the record's own.
    public func getStyle(at offset: Int) -> (style: TextEditStyle, lineHeight: Int, fontAscent: Int) {
        let line = metrics(ofLine: layout.line(of: min(max(offset, 0), teLength)))
        let style = styles?.style(at: offset) ?? TextEditStyle(font: txFont, face: txFace, size: txSize)
        return (style, line.height, line.ascent)
    }

    /// The empty last line is as high as the style typing there would take.
    private mutating func restyleTrailingLine() {
        guard let styles else { return }
        let last = TextEditMeasure(fonts: fonts).metrics(settings(for: insertionStyle ?? styles.style(before: teLength)))
        trailingHeight = last.height
        trailingAscent = last.ascent
    }

    // MARK: Activation and the caret

    /// TEActivate: the selection is highlighted; the caret shows at the
    /// next `idle`.
    public mutating func activate(in port: Port? = nil) {
        guard !isActive else { return }
        isActive = true
        caretState = false
        if let port { invertSelection(in: port) }
    }

    /// TEDeactivate: the highlighting and the caret go.
    public mutating func deactivate(in port: Port? = nil) {
        guard isActive else { return }
        if let port {
            invertSelection(in: port)
            if caretState { invertCaret(in: port) }
        }
        isActive = false
        caretState = false
    }

    /// TEIdle: blinks the caret of an active record with an insertion
    /// point, once `caretInterval` ticks (GetCaretTime) have passed since it
    /// last changed. True when the caret changed.
    @discardableResult
    public mutating func idle(ticks: UInt32, caretInterval: UInt32 = 32, in port: Port? = nil) -> Bool {
        guard isActive, selection.isEmpty, ticks &- caretTime >= caretInterval else { return false }
        caretState.toggle()
        caretTime = ticks
        if let port { invertCaret(in: port) }
        return true
    }

    // MARK: Scrolling

    /// TEScroll: moves the text right by `dh` and down by `dv`; negative
    /// numbers move it left and up.
    public mutating func scroll(dh: Int, dv: Int, in port: Port? = nil) {
        destRect.offset(dh: Int16(clamping: dh), dv: Int16(clamping: dv))
        redraw(port)
    }

    /// TEPinScroll: as TEScroll, but no further than brings the text's last
    /// line to the view's bottom or its first to the view's top, nor than
    /// brings the destination's sides to the view's.
    //
    // Inside Macintosh says only that scrolling stops when the last line
    // is in view; stopping at the first line, and at the destination's
    // sides across, is taken to be the same rule on the other edges.
    public mutating func pinScroll(dh: Int, dv: Int, in port: Port? = nil) {
        pin(dh: dh, dv: dv)
        redraw(port)
    }

    private mutating func pin(dh: Int, dv: Int) {
        var dh = dh, dv = dv
        if dv < 0 {
            dv = max(dv, min(0, Int(viewRect.bottom) - (Int(destRect.top) + textHeight)))
        } else {
            dv = min(dv, max(0, Int(viewRect.top) - Int(destRect.top)))
        }
        if dh < 0 {
            dh = max(dh, min(0, Int(viewRect.right) - Int(destRect.right)))
        } else {
            dh = min(dh, max(0, Int(viewRect.left) - Int(destRect.left)))
        }
        destRect.offset(dh: Int16(clamping: dh), dv: Int16(clamping: dv))
    }

    /// TESelView: with `autoView`, scrolls so that the start of the
    /// selection shows; without, does nothing.
    public mutating func selView(in port: Port? = nil) {
        scrollSelectionIntoView()
        redraw(port)
    }

    private mutating func scrollSelectionIntoView() {
        guard autoView else { return }
        let caret = caretRect
        var dh = 0, dv = 0
        if caret.top < viewRect.top {
            dv = Int(viewRect.top) - Int(caret.top)
        } else if caret.bottom > viewRect.bottom {
            dv = Int(viewRect.bottom) - Int(caret.bottom)
        }
        if caret.left < viewRect.left {
            dh = Int(viewRect.left) - Int(caret.left)
        } else if caret.right > viewRect.right {
            dh = Int(viewRect.right) - Int(caret.right)
        }
        if dh != 0 || dv != 0 { destRect.offset(dh: Int16(clamping: dh), dv: Int16(clamping: dv)) }
    }

    private func redraw(_ port: Port?) {
        if let port { update(viewRect, in: port) }
    }
}

/// Measures characters and fonts for a record, in a port of its own.
struct TextEditMeasure {

    let fonts: FontRegistry
    private let port = Port(portRect: .zero)

    /// The height of a line in a font, ascent, descent and leading, and
    /// its ascent.
    func metrics(_ settings: TextSettings) -> (height: Int, ascent: Int) {
        port.text = settings
        let info = port.fontInfo(fonts: fonts)
        return (max(Int(info.ascent) + Int(info.descent) + Int(info.leading), 1), Int(info.ascent))
    }

    /// Each character's width in a font, measured once.
    func widths(_ settings: TextSettings) -> (UInt8) -> Int {
        var known = [Int?](repeating: nil, count: 256)
        return { [port, fonts] byte in
            if let width = known[Int(byte)] { return width }
            port.text = settings
            let width = port.textWidth(macRoman: [byte], fonts: fonts)
            known[Int(byte)] = width
            return width
        }
    }
}
