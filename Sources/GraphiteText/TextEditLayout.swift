// TextEdit's lines: a record's text, one byte per character in the Mac's
// own encoding, broken into lines at each return and, unless lines end
// only at returns, before a word that would pass the destination's right
// edge. Spaces at a line's end hang past the edge. Every line of a
// monostyled record is one line height high. Where a character is, and
// which character a point is over, follow from each line's left edge,
// which the alignment sets, and the characters' widths.

import GraphiteCore

/// How TextEdit aligns each line in the destination rectangle.
public enum TextEditAlignment: Int16, Hashable, Sendable {

    /// teFlushDefault: as the system script reads, which is left here.
    case flushDefault = 0

    /// teCenter: centred.
    case center = 1

    /// teFlushRight: against the right edge.
    case flushRight = -1

    /// teFlushLeft: against the left edge.
    case flushLeft = -2
}

/// A text broken into lines, with each character's width.
public struct TextEditLayout: Hashable, Sendable {

    /// The text's bytes.
    public let text: [UInt8]

    /// Each byte's width.
    public let advances: [Int]

    /// Each line's first offset, then the text's length.
    public let starts: [Int]

    /// Each line's own height, for a styled record whose lines differ; a
    /// line past the list, or every line if it is empty, is the height the
    /// geometry is asked with.
    public var lineHeights: [Int] = []

    /// Breaks a text into lines `width` wide, or only at returns when
    /// `wraps` is false; `advance` gives a character's width.
    public init(text: [UInt8], width: Int, wraps: Bool = true, advance: (UInt8) -> Int) {
        self.init(text: text, width: width, wraps: wraps, advances: text.map(advance))
    }

    /// As the other, with each byte's width given, as a styled record's
    /// runs measure them.
    public init(text: [UInt8], width: Int, wraps: Bool = true, advances: [Int]) {
        self.text = text
        let advances = advances.count == text.count ? advances : text.indices.map { $0 < advances.count ? advances[$0] : 0 }
        self.advances = advances
        var starts: [Int] = []
        var position = 0
        while position < text.count {
            starts.append(position)
            var at = position, used = 0, lastBreak: Int?
            while at < text.count {
                let character = text[at]
                if character == TextEditBuffer.returnCharacter { at += 1; break }
                if wraps && used + advances[at] > width && at > position {
                    if character == 0x20 {
                        while at < text.count && text[at] == 0x20 { at += 1 }
                        if at < text.count && text[at] == TextEditBuffer.returnCharacter { at += 1 }
                    } else if let lastBreak, lastBreak > position {
                        at = lastBreak
                    }
                    break
                }
                used += advances[at]
                if character == 0x20 { lastBreak = at + 1 }
                at += 1
            }
            position = at
        }
        starts.append(text.count)
        self.starts = starts
    }

    /// How many lines there are: nLines.
    public var lineCount: Int { starts.count - 1 }

    /// Whether the text ends with a return, which leaves an empty line under
    /// it for the insertion point.
    public var endsWithReturn: Bool { text.last == TextEditBuffer.returnCharacter }

    /// The line an offset is on; the one after the last for the end of a
    /// text that ends with a return.
    public func line(of offset: Int) -> Int {
        guard lineCount > 0 else { return 0 }
        if offset >= text.count { return endsWithReturn ? lineCount : lineCount - 1 }
        var line = 0
        while line + 1 < lineCount && starts[line + 1] <= offset { line += 1 }
        return line
    }

    public func start(ofLine line: Int) -> Int { line < lineCount ? starts[line] : text.count }

    /// Where a line's characters end: before its return, and before the
    /// spaces that hang past the edge when `trimming`.
    public func end(ofLine line: Int, trimming: Bool) -> Int {
        guard line < lineCount else { return text.count }
        let start = starts[line]
        var end = starts[line + 1]
        if end > start && text[end - 1] == TextEditBuffer.returnCharacter {
            end -= 1
        } else if trimming {
            while end > start && text[end - 1] == 0x20 { end -= 1 }
        }
        return end
    }

    /// The width of the characters from one offset to another.
    public func width(from start: Int, to end: Int) -> Int {
        guard end > start else { return 0 }
        return advances[max(start, 0) ..< min(end, advances.count)].reduce(0, +)
    }

    /// A line's left edge in a destination.
    public func left(ofLine line: Int, in destination: Rect, alignment: TextEditAlignment) -> Int {
        let room = Int(destination.right - destination.left)
            - width(from: start(ofLine: line), to: end(ofLine: line, trimming: true))
        switch alignment {
        case .center: return Int(destination.left) + room / 2
        case .flushRight: return Int(destination.left) + room
        case .flushDefault, .flushLeft: return Int(destination.left)
        }
    }

    /// A line's height: its own, or the one given.
    public func height(ofLine line: Int, lineHeight: Int) -> Int {
        line >= 0 && line < lineHeights.count ? lineHeights[line] : lineHeight
    }

    /// How far down from the destination's top a line starts.
    public func top(ofLine line: Int, lineHeight: Int) -> Int {
        guard !lineHeights.isEmpty else { return line * lineHeight }
        return (0 ..< max(line, 0)).reduce(0) { $0 + height(ofLine: $1, lineHeight: lineHeight) }
    }

    /// The line a distance down from the destination's top falls in, past
    /// the last if it is below the text.
    public func line(atDistance distance: Int, lineHeight: Int) -> Int {
        guard !lineHeights.isEmpty else { return distance / max(lineHeight, 1) }
        var line = 0, top = 0
        while line <= lineCount {
            let next = top + max(height(ofLine: line, lineHeight: lineHeight), 1)
            if distance < next { return line }
            top = next
            line += 1
        }
        return line
    }

    /// The height of the text's lines, the empty one after a final return
    /// included.
    public func height(lineHeight: Int) -> Int { top(ofLine: lineCount + (endsWithReturn ? 1 : 0), lineHeight: lineHeight) }

    /// Where an offset is: the left of its character and the top of its
    /// line (v), with the line it's on.
    public func place(of offset: Int, in destination: Rect, lineHeight: Int,
                      alignment: TextEditAlignment) -> (point: Point, line: Int) {
        let offset = min(max(offset, 0), text.count)
        let line = line(of: offset)
        let h = left(ofLine: line, in: destination, alignment: alignment) + width(from: start(ofLine: line), to: offset)
        return (Point(v: Int16(clamping: Int(destination.top) + top(ofLine: line, lineHeight: lineHeight)), h: Int16(clamping: h)), line)
    }

    /// The offset nearest a point: the character it's over, or the one
    /// after if it's past that character's middle. Above the text is its
    /// start, below it its end.
    public func offset(at point: Point, in destination: Rect, lineHeight: Int, alignment: TextEditAlignment) -> Int {
        guard Int(point.v) >= Int(destination.top) else { return 0 }
        let line = line(atDistance: Int(point.v) - Int(destination.top), lineHeight: lineHeight)
        guard line < lineCount else { return text.count }
        let end = end(ofLine: line, trimming: false)
        var h = left(ofLine: line, in: destination, alignment: alignment)
        for at in start(ofLine: line) ..< end {
            let wide = advances[at]
            if Int(point.h) < h + (wide + 1) / 2 { return at }
            h += wide
        }
        return end
    }

    /// The rectangles that highlight the text from one offset to another:
    /// one for each line it covers, to the destination's right edge on all
    /// but its last.
    public func highlight(from start: Int, to end: Int, in destination: Rect, lineHeight: Int,
                          alignment: TextEditAlignment) -> [Rect] {
        guard end > start else { return [] }
        let first = place(of: start, in: destination, lineHeight: lineHeight, alignment: alignment)
        let last = place(of: end, in: destination, lineHeight: lineHeight, alignment: alignment)
        var rects: [Rect] = []
        for line in first.line ... last.line {
            let top = Int16(clamping: Int(destination.top) + self.top(ofLine: line, lineHeight: lineHeight))
            let left = line == first.line ? first.point.h : destination.left
            let right = line == last.line ? last.point.h : destination.right
            let bottom = top &+ Int16(clamping: height(ofLine: line, lineHeight: lineHeight))
            if right > left { rects.append(Rect(top: top, left: left, bottom: bottom, right: right)) }
        }
        return rects
    }

    /// The offset a line up or down from one, at the same distance across.
    public func offset(movingVertically lines: Int, from offset: Int, in destination: Rect, lineHeight: Int,
                       alignment: TextEditAlignment) -> Int {
        let here = place(of: offset, in: destination, lineHeight: lineHeight, alignment: alignment)
        let target = here.line + lines
        if target < 0 { return 0 }
        if target > line(of: text.count) { return text.count }
        let point = Point(v: Int16(clamping: Int(destination.top) + top(ofLine: target, lineHeight: lineHeight)), h: here.point.h)
        return self.offset(at: point, in: destination, lineHeight: lineHeight, alignment: alignment)
    }
}
