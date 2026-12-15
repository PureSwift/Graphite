// The Multilingual Text Engine's single-frame editor. Offsets count UTF-16
// code units. A host supplies rich document decoding, layout and drawing.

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

    public init(frame: Rect, options: Options = []) {
        view = frame
        destination = TXNLongRect(frame)
        textBounds = destination
        self.options = options
        readOnly = options.contains(.readOnly)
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
        units.replaceSubrange(range, with: string.utf16)
        let caret = range.lowerBound + string.utf16.count
        selection = caret..<caret
        return range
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
