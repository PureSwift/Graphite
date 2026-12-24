// TextEdit's text and selection, and what keys and clicks do to them. The
// selection is a range of byte offsets; an empty one is the insertion
// point. A record holds at most 32,767 bytes.

import GraphiteCore

/// A TextEdit record's text and selection.
public struct TextEditBuffer: Hashable, Sendable {

    /// The most bytes a record holds.
    public static let maximumLength = Int(Int16.max)

    /// The return character, which ends a line.
    public static let returnCharacter: UInt8 = 0x0D

    public private(set) var text: [UInt8]

    /// The selection's first offset: selStart.
    public private(set) var selectionStart: Int

    /// The offset after the selection: selEnd.
    public private(set) var selectionEnd: Int

    /// Text with the insertion point at its end, as TESetText leaves it.
    public init(text: [UInt8] = []) {
        self.text = Array(text.prefix(Self.maximumLength))
        selectionStart = self.text.count
        selectionEnd = self.text.count
    }

    public var selection: Range<Int> { selectionStart ..< selectionEnd }

    public var selectedText: [UInt8] { Array(text[selection]) }

    /// TESetText: new text, the insertion point at its end.
    public mutating func setText(_ bytes: [UInt8]) { self = TextEditBuffer(text: bytes) }

    /// TESetSelect: offsets past the end are the end, and the two are put
    /// in order.
    public mutating func select(_ start: Int, _ end: Int) {
        let start = min(max(start, 0), text.count), end = min(max(end, 0), text.count)
        selectionStart = min(start, end)
        selectionEnd = max(start, end)
    }

    /// Replaces a range of the text; false, changing nothing, if the text
    /// would grow past the limit.
    @discardableResult
    public mutating func replace(_ range: Range<Int>, with bytes: [UInt8]) -> Bool {
        let range = range.clamped(to: 0 ..< text.count)
        guard text.count - range.count + bytes.count <= Self.maximumLength else { return false }
        text.replaceSubrange(range, with: bytes)
        return true
    }

    /// Replaces the selection, leaving the insertion point after the bytes.
    @discardableResult
    public mutating func replaceSelection(with bytes: [UInt8]) -> Bool {
        let start = selectionStart
        guard replace(selection, with: bytes) else { return false }
        select(start + bytes.count, start + bytes.count)
        return true
    }

    /// TEInsert: bytes before the selection, which moves along with its
    /// text.
    @discardableResult
    public mutating func insertBeforeSelection(_ bytes: [UInt8]) -> Bool {
        let (start, end) = (selectionStart, selectionEnd)
        guard replace(start ..< start, with: bytes) else { return false }
        select(start + bytes.count, end + bytes.count)
        return true
    }

    /// TEDelete: the selection taken out.
    public mutating func deleteSelection() { replaceSelection(with: []) }

    /// TEKey: Backspace takes the selection, or the character before the
    /// insertion point, away; the left and right arrows move the insertion
    /// point, or collapse a selection to its start or end, and up and down
    /// move it a line in `layout`; any other byte replaces the selection.
    /// True when the text changed.
    @discardableResult
    public mutating func key(_ character: UInt8, layout: TextEditLayout, destination: Rect, lineHeight: Int,
                             alignment: TextEditAlignment) -> Bool {
        switch character {
        case 0x08:
            if !selection.isEmpty {
                deleteSelection()
            } else if selectionStart > 0 {
                let at = selectionStart - 1
                replace(at ..< selectionStart, with: [])
                select(at, at)
            } else {
                return false
            }
            return true
        case 0x1C:
            let to = selection.isEmpty ? max(selectionStart - 1, 0) : selectionStart
            select(to, to)
            return false
        case 0x1D:
            let to = selection.isEmpty ? min(selectionEnd + 1, text.count) : selectionEnd
            select(to, to)
            return false
        case 0x1E, 0x1F:
            let up = character == 0x1E
            let to = layout.offset(movingVertically: up ? -1 : 1, from: up ? selectionStart : selectionEnd,
                                   in: destination, lineHeight: lineHeight, alignment: alignment)
            select(to, to)
            return false
        default:
            return replaceSelection(with: [character])
        }
    }

    /// A character words are made of: letters, digits, the underscore, the
    /// apostrophe and the Mac's characters above 127.
    public static func isWordCharacter(_ character: UInt8) -> Bool {
        (0x30 ... 0x39).contains(character) || (0x41 ... 0x5A).contains(character) || (0x61 ... 0x7A).contains(character)
            || character >= 0x80 || character == 0x5F || character == 0x27
    }

    /// The word around an offset, which a double click selects.
    public func word(around offset: Int) -> Range<Int> {
        var start = min(max(offset, 0), text.count), end = start
        while start > 0 && Self.isWordCharacter(text[start - 1]) { start -= 1 }
        while end < text.count && Self.isWordCharacter(text[end]) { end += 1 }
        return start ..< end
    }
}

/// A click in a record's text, from the button going down to it coming up.
public struct TextEditClick: Hashable, Sendable {

    /// The part of the selection that stays while the mouse moves.
    public let anchor: Range<Int>

    /// Whether the click is the second of a double click, which selects by
    /// words.
    public let byWords: Bool

    /// Starts a click at an offset: with `extend` (Shift), the end of the
    /// selection farther from the click stays; a double click selects the
    /// word there.
    public init(at offset: Int, extend: Bool, double: Bool, buffer: inout TextEditBuffer) {
        if extend {
            let far = offset < (buffer.selectionStart + buffer.selectionEnd) / 2 ? buffer.selectionEnd : buffer.selectionStart
            anchor = far ..< far
            byWords = false
        } else if double {
            anchor = buffer.word(around: offset)
            byWords = true
        } else {
            anchor = offset ..< offset
            byWords = false
        }
        move(to: offset, buffer: &buffer)
    }

    /// The mouse is over another offset: the selection reaches from the
    /// anchor to it, by whole words for a double click.
    public func move(to offset: Int, buffer: inout TextEditBuffer) {
        var start = min(offset, anchor.lowerBound), end = max(offset, anchor.upperBound)
        if byWords {
            if start < anchor.lowerBound { start = buffer.word(around: start).lowerBound }
            if end > anchor.upperBound { end = buffer.word(around: end).upperBound }
        }
        buffer.select(start, end)
    }

    /// Whether a click is the second of a double click: at the same offset
    /// as the last, within the interval, in ticks.
    public static func isDoubleClick(at offset: Int, time: UInt32, lastOffset: Int?, lastTime: UInt32,
                                     interval: UInt32) -> Bool {
        offset == lastOffset && time &- lastTime <= interval
    }
}
