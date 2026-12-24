// The Multilingual Text Engine's single-frame editor. Offsets count UTF-16
// code units. The document keeps its text, style runs, selection, and undo
// history; a host supplies layout and drawing.

import GraphiteCore

public struct TXNLongRect: Equatable, Sendable {
    public var top, left, bottom, right: Int32

    public init(top: Int32, left: Int32, bottom: Int32, right: Int32) {
        self.top = top
        self.left = left
        self.bottom = bottom
        self.right = right
    }

    public init(_ rect: Rect) {
        self.init(top: Int32(rect.top), left: Int32(rect.left), bottom: Int32(rect.bottom), right: Int32(rect.right))
    }
}

public final class TXNObject {
    public static let endOffset: UInt32 = 0x7FFF_FFFF

    public struct Options: OptionSet, Sendable {
        public let rawValue: UInt32
        public init(rawValue: UInt32) { self.rawValue = rawValue }
        public static let horizontalScrollBar = Self(rawValue: 1 << 2)
        public static let verticalScrollBar = Self(rawValue: 1 << 3)
        public static let readOnly = Self(rawValue: 1 << 5)
        public static let noSelection = Self(rawValue: 1 << 7)
    }

    public let options: Options
    public private(set) var view: Rect
    public private(set) var destination: TXNLongRect
    public private(set) var textBounds: TXNLongRect
    public private(set) var selection = 0..<0
    public private(set) var readOnly: Bool
    public private(set) var substitutesFonts = true
    public private(set) var wraps = true
    public private(set) var lineDirection: UInt = 0
    public private(set) var units: [UInt16] = []
    public var string: String { String(decoding: units, as: UTF16.self) }
    /// The text's style runs, by UTF-16 offset.
    public internal(set) var styles: TextEditStyleRuns
    /// The style text put in an empty document takes.
    public let defaultStyle: TextEditStyle
    /// The style the next text typed at the insertion point takes, set by
    /// a style change with an empty selection.
    public internal(set) var insertionStyle: TextEditStyle?
    /// The character drawn in place of each of the text's, if any.
    public var echoCharacter: UInt16?

    var undoSteps: [TXNUndoStep] = []
    var redoSteps: [TXNUndoStep] = []
    var openGroup: TXNUndoStep?
    var isTyping = false
    /// Edits since the document was made or the count was cleared.
    public internal(set) var changeCount = 0
    var actionCounts: [String: Int] = [:]
    var textChanges = 0
    var styleChanges = 0

    public init(frame: Rect, options: Options = [],
                style: TextEditStyle = TextEditStyle(font: 0, size: 12)) {
        view = frame
        destination = TXNLongRect(frame)
        textBounds = destination
        self.options = options
        readOnly = options.contains(.readOnly)
        defaultStyle = style
        styles = TextEditStyleRuns(style: style)
    }

    public func setRectBounds(view: Rect?, destination: TXNLongRect?) {
        if let view { self.view = view }
        if let destination { self.destination = destination }
    }

    public func setTextBounds(_ bounds: TXNLongRect) {
        textBounds = bounds
    }

    public func resetControls() {
        readOnly = options.contains(.readOnly)
        substitutesFonts = true
        wraps = true
        lineDirection = 0
    }

    @discardableResult
    public func setControl(_ tag: UInt32, value: UInt) -> Bool {
        switch tag {
        case 0x696F_7076: readOnly = value != 0 // iopv
        case 0x6653_7562: substitutesFonts = value != 0 // fSub
        case 0x7777_7273: wraps = value == 0 // wwrs
        case 0x6C6E_6472: lineDirection = value // lndr
        default: return false
        }
        return true
    }

    public func range(from start: UInt32, to end: UInt32) -> Range<Int>? {
        func index(_ offset: UInt32) -> Int? {
            if offset == Self.endOffset { return units.count }
            guard let index = Int(exactly: offset), index <= units.count else { return nil }
            return index
        }
        guard let lower = index(start), let upper = index(end), lower <= upper else { return nil }
        return lower..<upper
    }

    @discardableResult
    public func setSelection(from start: UInt32, to end: UInt32) -> Bool {
        guard let range = range(from: start, to: end) else { return false }
        selection = range
        return true
    }

    /// Programmatic replacement is also available in read-only documents.
    /// Returns the old range so a host can apply the same edit with styles.
    @discardableResult
    public func replace(from start: UInt32, to end: UInt32, with string: String) -> Range<Int>? {
        guard let range = range(from: start, to: end),
              string.utf16.count <= Int(Self.endOffset) - (units.count - range.count) else { return nil }
        replaceUnits(range, with: Array(string.utf16), styles: nil)
        let caret = range.lowerBound + string.utf16.count
        selection = caret..<caret
        return range
    }

    /// Puts units in place of a range, moving the runs with them: the new
    /// text takes the runs given, or the insertion style, or the style
    /// before it.
    func replaceUnits(_ range: Range<Int>, with new: [UInt16], styles given: [TextEditStyleRun]?) {
        let before = styles.style(before: range.lowerBound)
        units.replaceSubrange(range, with: new)
        styles.deleted(from: range.lowerBound, to: range.upperBound, length: units.count - new.count)
        if let given, !given.isEmpty, !new.isEmpty {
            styles.inserted(at: range.lowerBound, count: new.count, styles: given, length: units.count)
        } else {
            styles.inserted(at: range.lowerBound, count: new.count)
            let style = insertionStyle ?? (range.lowerBound == 0 && range.upperBound == 0 && units.count == new.count ? defaultStyle : before)
            if !new.isEmpty {
                styles.set(style, mode: .all, from: range.lowerBound, to: range.lowerBound + new.count, length: units.count)
            }
        }
        if !new.isEmpty { insertionStyle = nil }
    }

    /// Sets the selection without bounds checks against end offsets.
    func select(_ range: Range<Int>) {
        selection = range.clamped(to: 0..<units.count + 1)
    }

    public static func decode(_ bytes: UnsafeRawBufferPointer, type: UInt32) -> String? {
        switch type {
        case 0x5445_5854: return MacRoman.decode(bytes) // TEXT
        case 0x7574_7874: // utxt, native byte order
            guard bytes.count.isMultiple(of: 2) else { return nil }
            let characters = stride(from: 0, to: bytes.count, by: 2).map {
                bytes.loadUnaligned(fromByteOffset: $0, as: UInt16.self)
            }
            return String(decoding: characters, as: UTF16.self)
        default: return nil
        }
    }
}
