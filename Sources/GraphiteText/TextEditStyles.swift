// A styled TextEdit record's styles: runs of text each in one font, face,
// size and color, and what TESetStyle, TEReplaceStyle, TEContinuousStyle
// and TENumStyles do with them.

import GraphiteCore

/// TextStyle: a run's font, face, size and color.
public struct TextEditStyle: Hashable, Sendable {
    public var font: Int16
    public var face: UInt8
    public var size: Int16
    public var red: UInt16
    public var green: UInt16
    public var blue: UInt16

    public init(font: Int16, face: UInt8 = 0, size: Int16, red: UInt16 = 0, green: UInt16 = 0, blue: UInt16 = 0) {
        self.font = font
        self.face = face
        self.size = size
        self.red = red
        self.green = green
        self.blue = blue
    }

    fileprivate func sameColor(_ other: TextEditStyle) -> Bool { red == other.red && green == other.green && blue == other.blue }

    /// This style with what a mode takes from another: with `toggle`, the
    /// other's face goes on, or off if `removingFace`; with `addSize`, its
    /// size is added, kept from 1 to 255.
    public func applying(_ other: TextEditStyle, mode: TextEditStyleMode, removingFace: Bool = false) -> TextEditStyle {
        var result = self
        if mode.contains(.font) { result.font = other.font }
        if mode.contains(.face) {
            if mode.contains(.toggle) { result.face = removingFace ? face & ~other.face : face | other.face }
            else { result.face = other.face }
        }
        if mode.contains(.addSize) { result.size = Int16(min(max(Int(size) + Int(other.size), 1), 255)) }
        else if mode.contains(.size) { result.size = other.size }
        if mode.contains(.color) { (result.red, result.green, result.blue) = (other.red, other.green, other.blue) }
        return result
    }

    /// Whether this style has all of another's that a mode asks about.
    public func matches(_ other: TextEditStyle, mode: TextEditStyleMode) -> Bool {
        (!mode.contains(.font) || font == other.font) && (!mode.contains(.face) || face == other.face)
            && (!mode.contains(.size) || size == other.size) && (!mode.contains(.color) || sameColor(other))
    }
}

/// The mode TESetStyle and its kin take: which of a style's attributes.
public struct TextEditStyleMode: OptionSet, Hashable, Sendable {
    public let rawValue: Int16
    public init(rawValue: Int16) { self.rawValue = rawValue }

    public static let font = TextEditStyleMode(rawValue: 1)
    public static let face = TextEditStyleMode(rawValue: 2)
    public static let size = TextEditStyleMode(rawValue: 4)
    public static let color = TextEditStyleMode(rawValue: 8)
    public static let all: TextEditStyleMode = [.font, .face, .size, .color]
    public static let addSize = TextEditStyleMode(rawValue: 16)
    public static let toggle = TextEditStyleMode(rawValue: 32)
}

/// One run: where it starts, and its style.
public struct TextEditStyleRun: Hashable, Sendable {
    public var start: Int
    public var style: TextEditStyle

    public init(start: Int, style: TextEditStyle) {
        self.start = start
        self.style = style
    }
}

/// A styled record's runs: the first starts at 0, each starts before the
/// next, and runs beside each other differ.
public struct TextEditStyleRuns: Hashable, Sendable {

    public private(set) var runs: [TextEditStyleRun]

    /// The text all in one style.
    public init(style: TextEditStyle) { runs = [TextEditStyleRun(start: 0, style: style)] }

    /// Runs as given, put in order and tidied for a text's length.
    public init(runs given: [TextEditStyleRun], length: Int) {
        runs = given.sorted { $0.start < $1.start }
        if runs.isEmpty { runs = [TextEditStyleRun(start: 0, style: TextEditStyle(font: 0, size: 12))] }
        tidy(length: length)
    }

    /// The run an offset is in.
    public func index(at offset: Int) -> Int {
        var found = 0
        for index in runs.indices.dropFirst() where runs[index].start <= offset { found = index }
        return found
    }

    public func style(at offset: Int) -> TextEditStyle { runs[index(at: offset)].style }

    /// The style typing at an insertion point takes: the character's before
    /// it, or the first's at the start.
    public func style(before offset: Int) -> TextEditStyle { style(at: max(offset - 1, 0)) }

    /// Where the run at an index ends, for a text's length.
    public func end(ofRun index: Int, length: Int) -> Int { index + 1 < runs.count ? runs[index + 1].start : length }

    /// The runs a range of text covers.
    public func indices(from start: Int, to end: Int) -> Range<Int> {
        let first = index(at: start)
        guard end > start else { return first ..< first + 1 }
        var last = first
        while last + 1 < runs.count && runs[last + 1].start < end { last += 1 }
        return first ..< last + 1
    }

    /// TENumStyles: how many runs a range covers; 1 for an empty one.
    public func count(from start: Int, to end: Int) -> Int { indices(from: start, to: end).count }

    /// Makes a run begin at an offset.
    private mutating func split(at offset: Int) {
        let at = index(at: offset)
        guard runs[at].start != offset else { return }
        runs.insert(TextEditStyleRun(start: offset, style: runs[at].style), at: at + 1)
    }

    /// Drops runs past the text or starting where the next does, and joins
    /// alike runs.
    private mutating func tidy(length: Int) {
        var kept: [TextEditStyleRun] = []
        for (index, run) in runs.enumerated() {
            if index > 0 && run.start >= length { continue }
            if let last = kept.last, last.start == run.start { kept[kept.count - 1] = run; continue }
            if let last = kept.last, last.style == run.style { continue }
            kept.append(run)
        }
        if kept.isEmpty { kept = [runs[0]] }
        kept[0].start = 0
        runs = kept
    }

    /// Text was put in at an offset: it takes the style before it.
    public mutating func inserted(at offset: Int, count: Int) {
        guard count > 0 else { return }
        for index in runs.indices.dropFirst() where runs[index].start >= offset && (offset > 0 || runs[index].start > 0) {
            runs[index].start += count
        }
    }

    /// Text from one offset to another was taken out, leaving `length`.
    public mutating func deleted(from start: Int, to end: Int, length: Int) {
        guard end > start else { return }
        for index in runs.indices.dropFirst() {
            if runs[index].start >= end { runs[index].start -= end - start }
            else if runs[index].start > start { runs[index].start = start }
        }
        tidy(length: length)
    }

    /// Text put in at an offset, in its own runs given from its start.
    public mutating func inserted(at offset: Int, count: Int, styles: [TextEditStyleRun], length: Int) {
        inserted(at: offset, count: count)
        guard count > 0 else { return }
        for (index, run) in styles.enumerated() {
            let from = offset + max(run.start, 0)
            let to = index + 1 < styles.count ? offset + styles[index + 1].start : offset + count
            set(run.style, mode: .all, from: from, to: min(to, offset + count), length: length)
        }
    }

    /// TESetStyle on a range: with `toggle` and `face`, a face that all of
    /// the range has comes off, and otherwise goes on.
    public mutating func set(_ style: TextEditStyle, mode: TextEditStyleMode, from start: Int, to end: Int, length: Int) {
        guard end > start else { return }
        split(at: start)
        if end < length { split(at: end) }
        let covered = indices(from: start, to: end)
        let removing = mode.contains(.toggle) && mode.contains(.face)
            && covered.allSatisfy { runs[$0].style.face & style.face == style.face }
        for index in covered { runs[index].style = runs[index].style.applying(style, mode: mode, removingFace: removing) }
        tidy(length: length)
    }

    /// TEReplaceStyle: in a range, the runs with all of the old style the
    /// mode asks about take the new.
    public mutating func replace(_ old: TextEditStyle, with new: TextEditStyle, mode: TextEditStyleMode,
                                 from start: Int, to end: Int, length: Int) {
        guard end > start else { return }
        split(at: start)
        if end < length { split(at: end) }
        for index in indices(from: start, to: end) where runs[index].style.matches(old, mode: mode) {
            runs[index].style = runs[index].style.applying(new, mode: mode.intersection(.all))
        }
        tidy(length: length)
    }

    /// TEContinuousStyle: which of the attributes asked about are the same
    /// all through a range, and their values; the face is the faces every
    /// run has, and isn't continuous if runs differ and share none.
    public func continuous(_ mode: TextEditStyleMode, from start: Int, to end: Int,
                           first: TextEditStyle) -> (mode: TextEditStyleMode, style: TextEditStyle) {
        var same = mode.intersection(.all)
        var faces = first.face
        var sameFace = true
        if end > start {
            for index in indices(from: start, to: end).dropFirst() {
                let other = runs[index].style
                if other.font != first.font { same.remove(.font) }
                if other.size != first.size { same.remove(.size) }
                if !other.sameColor(first) { same.remove(.color) }
                faces &= other.face
                if other.face != first.face { sameFace = false }
            }
        }
        if !sameFace && faces == 0 { same.remove(.face) }
        var style = first
        style.face = faces
        return (same, style)
    }

    /// Each byte's width, measured run by run with the measure a style
    /// gives.
    public func advances(of text: [UInt8], measure: (TextEditStyle) -> (UInt8) -> Int) -> [Int] {
        var result: [Int] = []
        result.reserveCapacity(text.count)
        for index in runs.indices {
            let from = runs[index].start, to = min(end(ofRun: index, length: text.count), text.count)
            guard from < to else { continue }
            let width = measure(runs[index].style)
            result.append(contentsOf: text[from ..< to].map(width))
        }
        return result
    }
}
