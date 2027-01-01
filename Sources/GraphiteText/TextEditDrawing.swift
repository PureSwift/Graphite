// Drawing an edit record: TEUpdate and TETextBox. The text is drawn line by
// line in the view rectangle, a styled record's run by run, and over it an
// active record's selection is highlighted, or its caret drawn.

import GraphiteCore
import Graphite2D

public extension TextEditRecord {

    /// TEUpdate: draws the part of the text that is in both a rectangle and
    /// the view, on the port's background, with an active record's
    /// highlighting or caret. The port's pen, font and colors are left as
    /// they were.
    //
    // Inside Macintosh says TEUpdate draws the text and shows programs
    // erasing first; the Mac's own TextEdit erased what it redrew, and so
    // does this, which is harmless after a program's own erasing.
    func update(_ updateRect: Rect, in port: Port) {
        let area = viewRect.intersection(updateRect)
        guard !area.isEmpty else { return }
        clipping(port, to: area) {
            port.perform(.erase, rect: area)
            drawLines(in: port, area: area)
            guard isActive else { return }
            highlight(in: port)
            if selection.isEmpty, caretState { port.perform(.invert, rect: caretRect) }
        }
    }

    /// TETextBox: draws text in a box, aligned, in the port's font, after
    /// erasing the box. The text is wrapped to the box and cut off at its
    /// edges.
    static func textBox(_ text: [UInt8], in box: Rect, just: TextEditAlignment = .flushDefault, port: Port,
                        fonts: FontRegistry) {
        var record = TextEditRecord(destRect: box, viewRect: box, port: port, fonts: fonts)
        record.just = just
        record.setText(text)
        record.update(box, in: port)
    }

    // MARK: Pieces

    /// The lines that reach into an area, each at its baseline.
    private func drawLines(in port: Port, area: Rect) {
        let layout = lines
        for line in 0 ..< layout.lineCount {
            let top = Int(destRect.top) + layout.top(ofLine: line, lineHeight: baseLineHeight)
            let (height, ascent) = metrics(ofLine: line)
            if top >= Int(area.bottom) { break }
            guard top + height > Int(area.top) else { continue }
            let start = layout.start(ofLine: line), end = layout.end(ofLine: line, trimming: true)
            guard end > start else { continue }
            let left = layout.left(ofLine: line, in: destRect, alignment: just)
            let baseline = Int16(clamping: top + ascent)
            guard let styles else {
                port.text = settings
                port.move(to: Point(v: baseline, h: Int16(clamping: left)))
                port.drawText(macRoman: Array(text[start ..< end]), fonts: fonts)
                continue
            }
            for run in styles.indices(from: start, to: end) {
                let from = max(styles.runs[run].start, start), to = min(styles.end(ofRun: run, length: teLength), end)
                guard to > from else { continue }
                let style = styles.runs[run].style
                port.text = settings(for: style)
                port.foreColor = RGBColor(red: style.red, green: style.green, blue: style.blue)
                port.move(to: Point(v: baseline, h: Int16(clamping: left + layout.width(from: start, to: from))))
                port.drawText(macRoman: Array(text[from ..< to]), fonts: fonts)
            }
        }
    }

    /// The selection's rectangles, inverted on 1-bit pixels and drawn in
    /// the highlight color on deeper ones.
    private func highlight(in port: Port) {
        for rect in selectionRects {
            port.isHighlighting = true
            port.perform(.invert, rect: rect)
        }
    }

    /// Highlights the selection, or takes its highlighting away, in the
    /// view.
    internal func invertSelection(in port: Port) {
        clipping(port, to: viewRect) { highlight(in: port) }
    }

    /// Draws the caret, or takes it away, in the view.
    internal func invertCaret(in port: Port) {
        clipping(port, to: viewRect) { port.perform(.invert, rect: caretRect) }
    }

    /// Draws with the port clipped to a rectangle as well, and puts the
    /// port's state back.
    private func clipping(_ port: Port, to area: Rect, _ draw: () -> Void) {
        let text = port.text, pen = port.pen, color = port.foreColor, clip = port.clipRegion
        let highlighting = port.isHighlighting
        defer {
            port.text = text
            port.pen = pen
            port.foreColor = color
            port.clipRegion = clip
            port.isHighlighting = highlighting
        }
        port.clipRegion = clip.intersection(Region(rect: area))
        port.pen = PenState(location: pen.location, visibility: pen.visibility)
        port.isHighlighting = false
        draw()
    }
}
