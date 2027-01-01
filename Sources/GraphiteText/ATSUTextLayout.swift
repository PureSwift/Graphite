// An ATSUTextLayout, short of laying anything out: where its text is, which
// style each run of it has, its controls and its lines' controls, its tabs,
// as Mac OS X 10.5.8 keeps them
// (ReferenceTests/Carbon/ATSUI-macos-10.5.8-ppc.txt).
//
// `Style` is whatever the caller knows a style by: the layout only holds on
// to it and gives it back.

import GraphiteCore

public struct ATSUTextLayout<Style: Hashable & Sendable>: Sendable {

    /// kATSUFromTextBeginning, for an offset.
    public static var fromTextBeginning: UInt32 { 0xFFFF_FFFF }
    /// kATSUToTextEnd, for a length.
    public static var toTextEnd: UInt32 { 0xFFFF_FFFF }

    /// Where the text is: the caller's pointer or handle, the characters of
    /// it the layout is of, and how many there are in all.
    public struct Text: Hashable, Sendable {
        public var address: UInt
        public var isHandle: Bool
        public var offset: Int
        public var length: Int
        public var total: Int

        public var end: Int { offset + length }
    }

    public struct Run: Hashable, Sendable {
        public var start: Int
        public var length: Int
        /// None, until a style is set for the characters.
        public var style: Style?

        public var end: Int { start + length }
    }

    public struct Tab: Hashable, Sendable {
        /// A Fixed distance from the line's start.
        public var position: Int32
        public var type: UInt16

        public init(position: Int32, type: UInt16) {
            self.position = position
            self.type = type
        }
    }

    /// None until the text is set: most of a layout answers
    /// kATSUInvalidTextLayoutErr until then.
    public private(set) var text: Text?

    /// The style runs, covering the text in order.
    public private(set) var runs: [Run] = []

    public private(set) var controls = ATSUAttributes()

    /// Controls of single lines, by where the line starts.
    public private(set) var lineControls: [Int: ATSUAttributes] = [:]

    /// The offsets lines break at, in order.
    public private(set) var softBreaks: [Int] = []

    /// Those of them ATSUBatchBreakLines set, which the next batch replaces;
    /// the rest were set one at a time, and stay.
    public private(set) var batchedBreaks: Set<Int> = []

    /// ATSUSetTabArray: in order of position.
    public private(set) var tabs: [Tab] = []

    /// ATSUSetTextLayoutRefCon. Not copied with the layout.
    public var refCon: UInt = 0

    private var transient = false

    public init() {}

    // MARK: Text

    private func needText() throws(ATSUError) -> Text {
        guard let text else { throw .invalidTextLayout }
        return text
    }

    /// ATSUSetTextPointerLocation, ATSUSetTextHandleLocation. The runs stay
    /// where they are, as far as the new characters reach.
    public mutating func setText(address: UInt, isHandle: Bool, offset: UInt32, length: UInt32, total: Int) throws(ATSUError) {
        let start = offset == Self.fromTextBeginning ? 0 : Int(offset)
        let count = length == Self.toTextEnd ? total - start : Int(length)
        guard start >= 0, count >= 0, start + count <= total else { throw .parameter }
        text = Text(address: address, isHandle: isHandle, offset: start, length: count, total: total)
        softBreaks = []
        batchedBreaks = []
        var kept: [Run] = []
        var position = start
        for run in runs {
            let from = max(run.start, start), to = min(run.end, start + count)
            guard from < to else { continue }
            if from > position { kept.append(Run(start: position, length: from - position, style: nil)) }
            kept.append(Run(start: from, length: to - from, style: run.style))
            position = to
        }
        if position < start + count { kept.append(Run(start: position, length: start + count - position, style: nil)) }
        runs = kept
    }

    /// ATSUTextMoved: the same text, somewhere else.
    public mutating func moveText(to address: UInt) throws(ATSUError) {
        _ = try needText()
        text?.address = address
    }

    /// ATSUTextInserted: characters came in at an offset; the run there
    /// grows by them.
    public mutating func insertText(at location: Int, count: Int) throws(ATSUError) {
        let text = try needText()
        guard location >= text.offset, location <= text.end, count >= 0 else { throw .invalidTextRange }
        self.text?.length += count
        self.text?.total += count
        if runs.isEmpty {
            runs = [Run(start: text.offset, length: count, style: nil)]
        } else {
            let index = runs.firstIndex { location < $0.end } ?? runs.count - 1
            runs[index].length += count
            for later in runs.indices where later > index { runs[later].start += count }
        }
        softBreaks = softBreaks.map { $0 > location ? $0 + count : $0 }
        batchedBreaks = Set(batchedBreaks.map { $0 > location ? $0 + count : $0 })
        lineControls = Dictionary(lineControls.map { ($0.key > location ? $0.key + count : $0.key, $0.value) }) { first, _ in first }
    }

    /// ATSUTextDeleted: characters went, all of them in the text.
    public mutating func deleteText(at location: Int, count: Int) throws(ATSUError) {
        let text = try needText()
        guard location >= text.offset, count >= 0, location + count <= text.end else { throw .invalidTextRange }
        self.text?.length -= count
        self.text?.total -= count
        let end = location + count
        func moved(_ offset: Int) -> Int { offset >= end ? offset - count : min(offset, location) }
        runs = runs.compactMap { run in
            let start = moved(run.start), finish = moved(run.end)
            return finish > start ? Run(start: start, length: finish - start, style: run.style) : nil
        }
        softBreaks = Array(Set(softBreaks.map(moved))).sorted()
        batchedBreaks = Set(batchedBreaks.map(moved))
        lineControls = Dictionary(lineControls.map { (moved($0.key), $0.value) }) { first, _ in first }
    }

    // MARK: Runs

    private mutating func replace(_ range: Range<Int>, with style: Style?, joining: Bool) {
        var result: [Run] = []
        var placed = false
        for run in runs {
            if run.start < range.lowerBound {
                result.append(Run(start: run.start, length: min(run.end, range.lowerBound) - run.start, style: run.style))
            }
            if !placed, run.end > range.lowerBound {
                result.append(Run(start: range.lowerBound, length: range.count, style: style))
                placed = true
            }
            if run.end > range.upperBound {
                let from = max(run.start, range.upperBound)
                result.append(Run(start: from, length: run.end - from, style: run.style))
            }
        }
        if !placed { result.append(Run(start: range.lowerBound, length: range.count, style: style)) }
        if joining, let index = result.firstIndex(where: { $0.start == range.lowerBound }) {
            var index = index
            if index + 1 < result.count, result[index + 1].style == style {
                result[index].length += result[index + 1].length
                result.remove(at: index + 1)
            }
            if index > 0, result[index - 1].style == style {
                result[index - 1].length += result[index].length
                result.remove(at: index)
                index -= 1
            }
        }
        runs = result
    }

    /// ATSUSetRunStyle: a style for characters of the text, at least one.
    /// It joins a run of the same style on either side.
    public mutating func setRunStyle(_ style: Style, offset: UInt32, length: UInt32) throws(ATSUError) {
        let text = try needText()
        let start = offset == Self.fromTextBeginning ? text.offset : Int(offset)
        let count = length == Self.toTextEnd ? text.end - start : Int(length)
        guard count > 0, start >= text.offset, start + count <= text.end else { throw .invalidTextRange }
        replace(start ..< start + count, with: style, joining: true)
    }

    /// The runs a layout is made with: ATSUCreateTextLayoutWithTextPtr's
    /// lengths and styles. Lengths that stop short leave the rest to the
    /// last style, as a run of its own; ones that go past the text are a
    /// range error, with the runs before them set. A length of
    /// kATSUToTextEnd starts its run one character early, as Mac OS X does.
    public mutating func setRuns(_ lengths: [UInt32], styles: [Style]) throws(ATSUError) {
        let text = try needText()
        runs = text.length > 0 ? [Run(start: text.offset, length: text.length, style: nil)] : []
        var position = text.offset
        for (length, style) in zip(lengths, styles) {
            if length == Self.toTextEnd {
                position = max(position - 1, text.offset)
                guard position < text.end else { break }
                replace(position ..< text.end, with: style, joining: false)
                position = text.end
                continue
            }
            guard position + Int(length) <= text.end else { throw .invalidTextRange }
            if length > 0 { replace(position ..< position + Int(length), with: style, joining: false) }
            position += Int(length)
        }
        if position < text.end, let last = zip(lengths, styles).map({ $1 }).last {
            replace(position ..< text.end, with: last, joining: false)
        }
    }

    /// ATSUGetRunStyle: the run an offset is in; the text's end counts as
    /// in the last.
    public func run(at offset: UInt32) throws(ATSUError) -> Run {
        let text = try needText()
        let offset = offset == Self.fromTextBeginning ? text.offset : Int(offset)
        guard offset >= text.offset, offset <= text.end else { throw .invalidTextRange }
        return runs.first { offset < $0.end } ?? runs.last ?? Run(start: text.offset, length: 0, style: nil)
    }

    /// ATSUGetContinuousAttributes: what every style over a range has set
    /// the same; of no characters, the style there.
    public func continuousStyle(offset: UInt32, length: UInt32, resolve: (Style) -> ATSUStyle?) throws(ATSUError) -> ATSUStyle {
        let text = try needText()
        let start = offset == Self.fromTextBeginning ? text.offset : Int(offset)
        let count = length == Self.toTextEnd ? text.end - start : Int(length)
        guard start >= text.offset, count >= 0, start + count <= text.end else { throw .invalidTextRange }
        let covered = count == 0 ? [try run(at: UInt32(start))] : runs.filter { $0.start < start + count && $0.end > start }
        var common: ATSUStyle?
        for run in covered {
            let style = run.style.flatMap(resolve) ?? ATSUStyle()
            common = common.map { $0.intersection(style) } ?? style.copy()
        }
        return common ?? ATSUStyle()
    }

    // MARK: Controls

    /// ATSUSetLayoutControls for one tag.
    public mutating func setControl(_ tag: UInt32, to bytes: [UInt8], format: ATSUValueFormat) throws(ATSUError) {
        try controls.set(tag, to: bytes, kinds: ATSULayoutControl.kinds, format: format)
    }

    /// ATSUGetLayoutControl.
    public func readControl(_ tag: UInt32, capacity: Int?, format: ATSUValueFormat) -> ATSUReading {
        controls.read(tag, kinds: ATSULayoutControl.kinds, capacity: capacity, format: format, strict: true)
    }

    /// ATSUClearLayoutControls; no tags clears them all.
    public mutating func clearControls(_ tags: [UInt32]?) throws(ATSUError) {
        guard let tags else { return controls.clearAll() }
        try controls.clear(tags, kinds: ATSULayoutControl.kinds)
    }

    /// ATSUCopyLayoutControls.
    public mutating func copyControls(from other: ATSUTextLayout) {
        controls = other.controls
    }

    /// Where the line an offset is in starts: the text's start, or the
    /// soft break before it.
    public func lineStart(containing offset: UInt32) throws(ATSUError) -> Int {
        let text = try needText()
        let offset = offset == Self.fromTextBeginning ? text.offset : Int(offset)
        guard offset >= text.offset, offset <= text.end else { throw .invalidTextRange }
        return softBreaks.last { $0 <= offset } ?? text.offset
    }

    /// ATSUSetLineControls for one tag.
    public mutating func setLineControl(_ tag: UInt32, to bytes: [UInt8], line: UInt32, format: ATSUValueFormat) throws(ATSUError) {
        let start = try lineStart(containing: line)
        var own = lineControls[start] ?? ATSUAttributes()
        try own.set(tag, to: bytes, kinds: ATSULayoutControl.kinds, format: format)
        lineControls[start] = own
    }

    /// ATSUGetLineControl: the line's own value, or kATSUNotSetErr with the
    /// layout's.
    public func readLineControl(_ tag: UInt32, line: UInt32, capacity: Int?, format: ATSUValueFormat) throws(ATSUError) -> ATSUReading {
        let start = try lineStart(containing: line)
        return (lineControls[start] ?? ATSUAttributes()).read(tag, kinds: ATSULayoutControl.kinds, capacity: capacity, format: format, inherited: controls[tag], strict: true)
    }

    /// ATSUGetAllLineControls: the line's tags and the layout's.
    public func allLineControls(line: UInt32) throws(ATSUError) -> [(tag: UInt32, size: Int)] {
        let start = try lineStart(containing: line)
        var merged = controls
        if let own = lineControls[start] { merged.overwrite(with: own) }
        return merged.all
    }

    /// ATSUClearLineControls; no tags clears them all.
    public mutating func clearLineControls(_ tags: [UInt32]?, line: UInt32) throws(ATSUError) {
        let start = try lineStart(containing: line)
        guard let tags else { lineControls[start] = nil; return }
        var own = lineControls[start] ?? ATSUAttributes()
        try own.clear(tags, kinds: ATSULayoutControl.kinds)
        lineControls[start] = own.isEmpty ? nil : own
    }

    /// ATSUCopyLineControls: one line's controls become another's.
    public mutating func copyLineControls(from other: ATSUTextLayout, line: UInt32, to destination: UInt32) throws(ATSUError) {
        let source = try other.lineStart(containing: line)
        let start = try lineStart(containing: destination)
        lineControls[start] = other.lineControls[source]
    }

    // MARK: Soft line breaks

    /// An ATSUI offset and length as characters of the text, which they
    /// must be in.
    public func characters(offset: UInt32, length: UInt32) throws(ATSUError) -> ClosedRange<Int> {
        let text = try needText()
        let start = offset == Self.fromTextBeginning ? text.offset : Int(offset)
        let count = length == Self.toTextEnd ? text.end - start : Int(length)
        guard start >= text.offset, count >= 0, start + count <= text.end else { throw .invalidTextRange }
        return start ... start + count
    }

    /// ATSUSetSoftLineBreak: a line starts at an offset. One at the text's
    /// start is no break, and isn't kept; its end is one.
    public mutating func setSoftBreak(at offset: UInt32) throws(ATSUError) {
        let text = try needText()
        guard Int(offset) >= text.offset, Int(offset) <= text.end else { throw .invalidTextRange }
        let offset = Int(offset)
        batchedBreaks.remove(offset)
        guard offset > text.offset, !softBreaks.contains(offset) else { return }
        softBreaks = (softBreaks + [offset]).sorted()
    }

    /// ATSUGetSoftLineBreaks: the breaks in a range, its ends included.
    public func softBreaks(offset: UInt32, length: UInt32) throws(ATSUError) -> [Int] {
        let range = try characters(offset: offset, length: length)
        return softBreaks.filter(range.contains)
    }

    /// ATSUClearSoftLineBreaks: the breaks in a range, its ends included.
    public mutating func clearSoftBreaks(offset: UInt32, length: UInt32) throws(ATSUError) {
        let range = try characters(offset: offset, length: length)
        softBreaks.removeAll(where: range.contains)
        batchedBreaks = batchedBreaks.filter { !range.contains($0) }
    }

    /// ATSUBatchBreakLines: the range's breaks a batch set before give way
    /// to `breaks`, which the caller works out from the ones that stay
    /// (`keptBreaks`); the range's breaks now.
    public mutating func batchBreaks(_ breaks: [Int], offset: UInt32, length: UInt32) throws(ATSUError) -> [Int] {
        let range = try characters(offset: offset, length: length)
        softBreaks.removeAll { range.contains($0) && batchedBreaks.contains($0) }
        batchedBreaks = batchedBreaks.filter { !range.contains($0) }
        for offset in breaks where range.contains(offset) && !softBreaks.contains(offset) {
            softBreaks.append(offset)
            batchedBreaks.insert(offset)
        }
        softBreaks.sort()
        return softBreaks.filter(range.contains)
    }

    /// The breaks in a range a batch keeps: the ones set one at a time.
    public func keptBreaks(offset: UInt32, length: UInt32) throws(ATSUError) -> [Int] {
        try softBreaks(offset: offset, length: length).filter { !batchedBreaks.contains($0) }
    }

    // MARK: Tabs, matching, copies

    public mutating func setTabs(_ tabs: [Tab]) {
        self.tabs = tabs.enumerated().sorted { ($0.element.position, $0.offset) < ($1.element.position, $1.offset) }.map(\.element)
    }

    /// ATSUGetTransientFontMatching; like the runs, it needs the text.
    public func transientFontMatching() throws(ATSUError) -> Bool {
        _ = try needText()
        return transient
    }

    public mutating func setTransientFontMatching(_ matching: Bool) throws(ATSUError) {
        _ = try needText()
        transient = matching
    }

    /// ATSUCreateAndCopyTextLayout: the same text, runs, controls and tabs;
    /// no reference constant.
    public func copy() -> ATSUTextLayout {
        var copy = self
        copy.refCon = 0
        copy.transient = false
        return copy
    }
}

/// A layout's and a line's tags and their values.
public enum ATSULayoutControl {

    public static let lineWidth: UInt32 = 1
    public static let lineRotation: UInt32 = 2
    public static let lineDirection: UInt32 = 3
    public static let lineJustificationFactor: UInt32 = 4
    public static let lineFlushFactor: UInt32 = 5
    public static let lineLayoutOptions: UInt32 = 7
    public static let lineAscent: UInt32 = 8
    public static let lineDescent: UInt32 = 9
    public static let lineTruncation: UInt32 = 12
    public static let lineFontFallbacks: UInt32 = 13
    public static let operationOverride: UInt32 = 15
    public static let cgContext: UInt32 = 32767

    /// A layout's and a line's tags, 1 to 17 and the graphics context, and
    /// each one's value before it is set. (Mac OS X has a decimal tab
    /// character and a highlight color of its own where these say none.)
    public static let kinds: [UInt32: ATSUValueKind] = [
        1: .int32(0), 2: .int32(0),
        3: .boolean(false),
        4: .int32(0), 5: .int32(0),
        6: .record(bytes: 128, pointers: 0),        // BslnBaselineRecord
        7: .uint32(0),
        8: .int32(0x7FFF_FFFF), 9: .int32(0x7FFF_FFFF),     // the styles' own
        10: .int16(-128),
        11: .pointer,
        12: .uint32(0),
        13: .pointer, 14: .pointer,
        15: .record(bytes: 4, pointers: 1),         // ATSULayoutOperationOverrideSpecifier
        16: .uint32(0),
        17: .pointer,
        32767: .pointer,
    ]
}
