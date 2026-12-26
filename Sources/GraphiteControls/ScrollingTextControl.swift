// The scrolling text box: text that can't be edited, wrapped to the
// control's width, seen through a frame. The standard kind has a scroll bar
// on its right; the other scrolls itself as its host gives it time.

import GraphiteCore
import Graphite2D
import GraphiteAppearance
import GraphiteText

/// How far a scrolling text box has scrolled, and when it next does.
struct ScrollingTextState {
    var offset = 0
    /// The furthest offset, once the text has been measured.
    var limit = 0
    var lineHeight = 16
    var delayBefore: UInt32 = 0
    var delayBetween: UInt32 = 0
    var amount: UInt16 = 1
    var isAnimating = true
    /// The tick of the next step; nil before time is first given.
    var next: UInt32?
}

public extension Control {

    /// Whether the control is a scrolling text box, and one that scrolls
    /// itself.
    var isScrollingText: Bool {
        if case .scrollingText = kind { return true }
        return false
    }

    var scrollsItself: Bool { kind == .scrollingText(autoScrolls: true) }

    /// How many points of the text are above the box.
    var textScrollOffset: Int {
        get { scrolling.offset }
        set { scrolling.offset = min(max(newValue, 0), scrolling.limit) }
    }

    /// The ticks a box that scrolls itself waits before it starts, and
    /// again once it has reached the end.
    var delayBeforeScrolling: UInt32 {
        get { scrolling.delayBefore }
        set {
            scrolling.delayBefore = newValue
            scrolling.next = nil
        }
    }

    /// The ticks between two steps.
    var delayBetweenScrolls: UInt32 {
        get { scrolling.delayBetween }
        set { scrolling.delayBetween = newValue }
    }

    /// The points of a step, 1 at first.
    var scrollAmount: UInt16 {
        get { scrolling.amount }
        set { scrolling.amount = newValue }
    }

    /// Whether a box that scrolls itself does so now.
    var isScrollAnimating: Bool {
        get { scrolling.isAnimating }
        set {
            scrolling.isAnimating = newValue
            scrolling.next = nil
        }
    }

    /// Shows the text from its top again, as for a new text.
    func rewindText() {
        scrolling.offset = 0
        scrolling.next = nil
    }

    /// Gives a box that scrolls itself the time, in ticks. Whether it
    /// scrolled. Once the end shows it waits as it did at first, and goes
    /// back to the top.
    @discardableResult
    func scrollText(now: UInt32) -> Bool {
        guard scrollsItself, scrolling.isAnimating, scrolling.limit > 0 else { return false }
        guard let next = scrolling.next else {
            scrolling.next = now &+ scrolling.delayBefore
            return false
        }
        // The tick count wraps, so the difference's sign tells.
        guard Int32(bitPattern: now &- next) >= 0 else { return false }
        if scrolling.offset >= scrolling.limit {
            scrolling.offset = 0
            scrolling.next = now &+ scrolling.delayBefore
            return true
        }
        guard scrolling.amount > 0 else { return false }
        scrolling.offset = min(scrolling.offset + Int(scrolling.amount), scrolling.limit)
        scrolling.next = now &+ (scrolling.offset >= scrolling.limit ? scrolling.delayBefore : scrolling.delayBetween)
        return true
    }

    // MARK: The scroll bar

    /// The scroll bar of the standard kind, at the box's place in its text;
    /// nil for one that scrolls itself.
    var textScrollBar: Control? {
        guard isScrollingText, !scrollsItself else { return nil }
        let bar = Control(kind: .scrollBar, bounds: Rect(top: bounds.top, left: max(bounds.left, bounds.right &- 16),
                                                         bottom: bounds.bottom, right: bounds.right))
        bar.maximum = Int32(clamping: scrolling.limit)
        bar.value = Int32(clamping: scrolling.offset)
        return bar
    }

    /// Scrolls as a part of the scroll bar does: a line for an arrow, and
    /// what shows, less a line, for the bar on either side of the thumb.
    /// Whether the text moved.
    @discardableResult
    func scrollText(part: ControlPart) -> Bool {
        guard isScrollingText, !scrollsItself else { return false }
        let page = max(Int(textBox.height) - scrolling.lineHeight, scrolling.lineHeight)
        let old = scrolling.offset
        switch part {
        case .upButton: textScrollOffset -= scrolling.lineHeight
        case .downButton: textScrollOffset += scrolling.lineHeight
        case .pageUp: textScrollOffset -= page
        case .pageDown: textScrollOffset += page
        default: return false
        }
        return scrolling.offset != old
    }

    /// The box the text shows in: the control, less its scroll bar and its
    /// frame.
    internal var textBox: Rect {
        var box = bounds
        if !scrollsItself { box.right = max(box.left, box.right &- 16) }
        return box.width > 6 && box.height > 6 ? box.insetBy(dh: 3, dv: 3) : box
    }

    // MARK: Measuring and drawing

    /// Works out how far the text can scroll, in a port's fonts. Drawing
    /// does too; a host does it to scroll a box that was never drawn.
    func measureScrollingText(in port: Port, fonts: FontRegistry = Control.titleFonts) {
        guard isScrollingText else { return }
        _ = scrollingLayout(in: port, fonts: fonts)
    }

    private func scrollingLayout(in port: Port, fonts: FontRegistry) -> (layout: TextEditLayout, ascent: Int) {
        let saved = port.text
        defer { port.text = saved }
        port.text = textSettings(in: port)
        let metrics = port.fontInfo(fonts: fonts)
        scrolling.lineHeight = max(Int(metrics.ascent) + Int(metrics.descent) + Int(metrics.leading), 1)
        let layout = TextEditLayout(text: text, width: Int(textBox.width)) { port.textWidth(macRoman: [$0], fonts: fonts) }
        scrolling.limit = max(layout.lineCount * scrolling.lineHeight - Int(textBox.height), 0)
        scrolling.offset = min(scrolling.offset, scrolling.limit)
        return (layout, Int(metrics.ascent))
    }

    /// Draws the text that shows, on white, inside a frame. The scroll bar
    /// is the caller's.
    internal func drawScrollingText(in port: Port, fonts: FontRegistry, frame: (Rect) -> [ThemeFill], textColor: RGBColor) {
        let savedText = port.text, savedPen = port.pen, savedColor = port.foreColor, savedBack = port.backColor, savedClip = port.clipRegion
        defer {
            port.text = savedText
            port.pen = savedPen
            port.foreColor = savedColor
            port.backColor = savedBack
            port.clipRegion = savedClip
        }
        let (layout, ascent) = scrollingLayout(in: port, fonts: fonts)
        let inside = textBox
        let around = Rect(top: inside.top &- 2, left: inside.left &- 2, bottom: inside.bottom &+ 2, right: inside.right &+ 2)
        port.clipRegion = savedClip.intersection(Region(rect: bounds))
        port.backColor = .white
        port.perform(.erase, rect: around)
        for fill in frame(around) {
            port.foreColor = fill.color
            port.draw(fill.region, pattern: .black, mode: .patCopy)
        }
        // Lines partly scrolled past an edge are cut there.
        port.clipRegion = port.clipRegion.intersection(Region(rect: inside))
        port.text = textSettings(in: port)
        port.foreColor = textColor
        for line in 0 ..< layout.lineCount {
            let top = Int(inside.top) + line * scrolling.lineHeight - scrolling.offset
            guard top < Int(inside.bottom) else { break }
            guard top + scrolling.lineHeight > Int(inside.top) else { continue }
            port.move(to: Point(v: Int16(clamping: top + ascent),
                                h: Int16(clamping: layout.left(ofLine: line, in: inside, alignment: fontStyle.alignment))))
            port.drawText(macRoman: Array(text[layout.start(ofLine: line) ..< layout.end(ofLine: line, trimming: true)]), fonts: fonts)
        }
    }
}
