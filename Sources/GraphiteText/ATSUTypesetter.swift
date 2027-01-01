// An ATSUI layout's text set in glyphs and lines, as Mac OS X 10.5.8 sets
// it (ReferenceTests/Carbon/ATSUI2-macos-10.5.8-ppc.txt): what ATSUI's
// measuring, caret, hit-testing, cursor-moving, line-breaking, glyph-bounds
// and highlighting calls answer.
//
// Each run's characters are set in its font at its size through the
// `FontFace` protocol: a glyph for each character (a surrogate pair is one),
// advancing by the font's own ideal advance, from its 'hmtx' where it has
// one. A combining mark the font has no glyph for is a deleted glyph that
// doesn't advance, and goes with the character before it. A tab advances to
// the next tab stop, or by a space without one. Lines start at the layout's
// soft line breaks; x is from a line's start, and y from its baseline,
// down. A caret is a line from the top of the line to its bottom, slanted
// as the font's italic angle leans, at whole pixels.

import GraphiteCore

public struct ATSUTypesetter: Sendable {

    /// A run's font at a size in points, and what is taken from it.
    public struct Font: Sendable {
        public let face: any FontFace
        public let size: Double
        /// Above and below the baseline, whole pixels.
        public let ascent: Double
        public let descent: Double
        /// How far right a caret leans for each pixel up.
        public let slope: Double
        fileprivate let glyphs: SfntGlyphs?

        public init(face: any FontFace, size: Double) {
            self.face = face
            self.size = size
            let metrics = face.horizontalMetrics
            if let metrics {
                ascent = (metrics.ascent * size).rounded()
                descent = (-metrics.descent * size).rounded()
                slope = italicSlope(degrees: metrics.italicAngle)
            } else {
                let pixels = face.metrics(size: max(1, Int(size.rounded())))
                ascent = Double(pixels.ascent)
                descent = Double(pixels.descent)
                slope = 0
            }
            glyphs = SfntGlyphs(outlines: false) { face.table($0) }
        }

        /// A character's glyph and ideal advance; glyph 0 for one the font
        /// hasn't.
        fileprivate func set(_ scalar: Unicode.Scalar) -> (glyph: UInt16, advance: Double) {
            let glyph = face.glyphID(for: scalar)
            if glyph != 0, let glyphs, let advance = glyphs.advance(glyph) {
                return (glyph, Double(advance) * size / Double(glyphs.unitsPerEm))
            }
            let pixels = max(1, Int(size.rounded()))
            let advance = face.glyphMetrics(for: scalar, size: pixels).map { $0.advance * size / Double(pixels) } ?? 0
            return (glyph, advance)
        }
    }

    public struct Run: Sendable {
        public var range: Range<Int>
        public var font: Font

        public init(range: Range<Int>, font: Font) {
            self.range = range
            self.font = font
        }
    }

    /// kATSDeletedGlyphcode.
    public static var deletedGlyph: UInt16 { 0xFFFF }

    /// ATSGlyphInfoFlags: the character's size in bytes, and whether it is
    /// white space.
    public static var byteSizeMask: UInt32 { 0x7 }
    public static var whiteSpaceFlag: UInt32 { 0x0004_0000 }

    public struct Glyph: Hashable, Sendable {
        /// The character's offset in the text, and how many UTF-16 units.
        public var offset: Int
        public var units: Int
        public var glyphID: UInt16
        /// The ideal advance; a tab's is where it is put.
        public var advance: Double
        /// The index of its run.
        public var run: Int
        public var flags: UInt32
        /// Whether it goes with the character before it (a combining mark).
        public var continuesCluster: Bool
    }

    public struct Line: Sendable {
        /// Offsets of the line's characters.
        public var range: Range<Int>
        /// Indices of its glyphs.
        public var glyphs: Range<Int>
        /// Each glyph's left edge, and the line's end after them.
        public var positions: [Double]
        /// How far above the baseline each glyph is moved; none for on it.
        public var rises: [Double] = []
        public var ascent: Double
        public var descent: Double
        /// From the first line's baseline, down.
        public var baseline: Double

        /// The whole pixels a glyph, by its index in the text, is moved up.
        func rise(ofGlyph index: Int) -> Int {
            let local = index - glyphs.lowerBound
            return rises.indices.contains(local) ? Int(rises[local].rounded()) : 0
        }
    }

    public let characters: [UInt16]
    /// The characters of `characters` the layout is of.
    public let range: Range<Int>
    public internal(set) var runs: [Run]
    /// Tab stops from a line's start.
    public let tabs: [Double]
    public internal(set) var glyphs: [Glyph] = []
    public internal(set) var lines: [Line] = []

    /// The text's characters `range` set in runs, which cover it (any of it
    /// they don't is in the first), in lines starting at the soft breaks.
    public init(characters: [UInt16], range: Range<Int>, runs: [Run], softBreaks: [Int] = [], tabs: [Double] = []) {
        self.characters = characters
        self.range = range.clamped(to: 0 ..< characters.count)
        self.runs = runs
        self.tabs = tabs.sorted()
        var offset = self.range.lowerBound
        while offset < self.range.upperBound {
            var scalar = Unicode.Scalar(characters[offset]) ?? "\u{FFFD}"
            var units = 1
            let unit = characters[offset]
            if unit >= 0xD800, unit < 0xDC00, offset + 1 < self.range.upperBound, characters[offset + 1] >= 0xDC00, characters[offset + 1] < 0xE000 {
                scalar = Unicode.Scalar(0x10000 + (UInt32(unit) - 0xD800) << 10 + (UInt32(characters[offset + 1]) - 0xDC00)) ?? scalar
                units = 2
            }
            let run = runs.lastIndex { $0.range.contains(offset) } ?? 0
            let mark = Self.isMark(scalar) && offset > self.range.lowerBound
            var flags = UInt32(units * 2)
            if scalar.properties.isWhitespace { flags |= Self.whiteSpaceFlag }
            var glyph = Glyph(offset: offset, units: units, glyphID: 0, advance: 0, run: run, flags: flags, continuesCluster: mark)
            if !runs.isEmpty, !Self.isLineBreak(scalar) {
                let set = runs[run].font.set(scalar)
                glyph.glyphID = set.glyph
                glyph.advance = set.advance
                if mark, set.glyph == 0 {
                    glyph.glyphID = Self.deletedGlyph
                    glyph.advance = 0
                }
            }
            glyphs.append(glyph)
            offset += units
        }
        let starts = [self.range.lowerBound] + Set(softBreaks.filter { $0 > self.range.lowerBound && $0 < self.range.upperBound }).sorted()
        var baseline = 0.0
        for (index, start) in starts.enumerated() {
            let end = index + 1 < starts.count ? starts[index + 1] : self.range.upperBound
            var line = place(start ..< end)
            if index > 0, let previous = lines.last { baseline += previous.descent + line.ascent }
            line.baseline = baseline
            lines.append(line)
        }
    }

    private static func isMark(_ scalar: Unicode.Scalar) -> Bool {
        switch scalar.properties.generalCategory {
        case .nonspacingMark, .enclosingMark, .spacingMark: true
        default: false
        }
    }

    private static func isLineBreak(_ scalar: Unicode.Scalar) -> Bool {
        ["\n", "\r", "\u{2028}", "\u{2029}"].contains(scalar)
    }

    private func isLineBreak(at offset: Int) -> Bool {
        [0x0A, 0x0D, 0x2028, 0x2029].contains(characters[offset])
    }

    private func glyphIndex(at offset: Int) -> Int {
        var low = 0, high = glyphs.count
        while low < high {
            let middle = (low + high) / 2
            if glyphs[middle].offset + glyphs[middle].units <= offset { low = middle + 1 } else { high = middle }
        }
        return low
    }

    private func spaceAdvance(_ run: Int) -> Double {
        runs.isEmpty ? 0 : runs[run].font.set(" ").advance
    }

    /// The glyphs of the characters `range` placed from x 0, a line's.
    private func place(_ range: Range<Int>) -> Line {
        let first = glyphIndex(at: range.lowerBound), last = glyphIndex(at: range.upperBound)
        var positions: [Double] = []
        var x = 0.0
        var ascent = 0.0, descent = 0.0
        for index in first ..< last {
            positions.append(x)
            let glyph = glyphs[index]
            if characters[glyph.offset] == 0x09 {
                x = tabs.first { $0 > x + 0.0001 } ?? x + spaceAdvance(glyph.run)
            } else {
                x += glyph.advance
            }
            if !runs.isEmpty {
                ascent = max(ascent, runs[glyph.run].font.ascent)
                descent = max(descent, runs[glyph.run].font.descent)
            }
        }
        positions.append(x)
        if first == last, !runs.isEmpty {
            let font = runs[runs.lastIndex { $0.range.contains(range.lowerBound) } ?? 0].font
            (ascent, descent) = (font.ascent, font.descent)
        }
        return Line(range: range, glyphs: first ..< last, positions: positions, ascent: ascent, descent: descent, baseline: 0)
    }

    // MARK: Ranges

    /// An ATSUI offset and length (kATSUFromTextBeginning, kATSUToTextEnd)
    /// as characters of the text: kATSUInvalidTextRangeErr for ones outside it.
    public func characters(offset: UInt32, length: UInt32) throws(ATSUError) -> Range<Int> {
        let start = offset == 0xFFFF_FFFF ? range.lowerBound : Int(offset)
        let count = length == 0xFFFF_FFFF ? range.upperBound - start : Int(length)
        guard start >= range.lowerBound, count >= 0, start + count <= range.upperBound else { throw .invalidTextRange }
        return start ..< start + count
    }

    /// The index of the line an offset is on: a line's end is on the next,
    /// the text's end on the last.
    public func lineIndex(of offset: Int) -> Int {
        lines.lastIndex { $0.range.lowerBound <= offset } ?? 0
    }

    private func font(at offset: Int) -> Font? {
        guard !runs.isEmpty else { return nil }
        let index = glyphIndex(at: offset)
        if index < glyphs.count, glyphs[index].offset <= offset { return runs[glyphs[index].run].font }
        return glyphs.last.map { runs[$0.run].font } ?? runs[0].font
    }

    // MARK: Measuring

    public struct Bounds: Hashable, Sendable {
        public var before: Double
        public var after: Double
        public var ascent: Double
        public var descent: Double
    }

    /// ATSUGetUnjustifiedBounds, ATSUMeasureText: how far the characters
    /// reach, as they are placed in their lines, and the most any of their
    /// fonts reach up and down; all 0 for none.
    public func bounds(of characters: Range<Int>) -> Bounds {
        var bounds = Bounds(before: 0, after: 0, ascent: 0, descent: 0)
        guard !characters.isEmpty else { return bounds }
        for line in lines {
            for index in line.glyphs where characters.contains(glyphs[index].offset) {
                let local = index - line.glyphs.lowerBound
                bounds.after += line.positions[local + 1] - line.positions[local]
                if !runs.isEmpty {
                    bounds.ascent = max(bounds.ascent, runs[glyphs[index].run].font.ascent)
                    bounds.descent = max(bounds.descent, runs[glyphs[index].run].font.descent)
                }
            }
        }
        return bounds
    }

    /// ATSUMeasureTextImage: the whole pixels the ink of the characters
    /// covers, with the first line's baseline at `origin`; nil for none.
    public func inkBounds(of characters: Range<Int>, origin: (x: Int, y: Int)) -> Rect? {
        var box: (top: Int, left: Int, bottom: Int, right: Int)?
        for line in lines {
            for index in line.glyphs where characters.contains(glyphs[index].offset) {
                let glyph = glyphs[index]
                guard !runs.isEmpty, glyph.glyphID != Self.deletedGlyph, let scalar = scalar(at: glyph.offset) else { continue }
                let font = runs[glyph.run].font
                let pixels = max(1, Int(font.size.rounded()))
                guard let metrics = font.face.glyphMetrics(for: scalar, size: pixels), metrics.hasInk else { continue }
                // Each edge outward to a whole pixel, as the glyph's image has it.
                let x = origin.x + Int(line.positions[index - line.glyphs.lowerBound].rounded(.down))
                let baseline = origin.y + Int(line.baseline) - line.rise(ofGlyph: index)
                let glyphBox = (top: baseline - Int(metrics.top.rounded(.up)), left: x + Int(metrics.leftSideBearing.rounded(.down)),
                                bottom: baseline - Int((metrics.top - metrics.height).rounded(.down)),
                                right: x + Int((metrics.leftSideBearing + metrics.width).rounded(.up)))
                box = box.map { (min($0.top, glyphBox.top), min($0.left, glyphBox.left), max($0.bottom, glyphBox.bottom), max($0.right, glyphBox.right)) } ?? glyphBox
            }
        }
        return box.map {
            Rect(top: Int16(clamping: $0.top), left: Int16(clamping: $0.left), bottom: Int16(clamping: $0.bottom), right: Int16(clamping: $0.right))
        }
    }

    func scalar(at offset: Int) -> Unicode.Scalar? {
        let index = glyphIndex(at: offset)
        guard index < glyphs.count else { return nil }
        let glyph = glyphs[index]
        if glyph.units == 2 {
            return Unicode.Scalar(0x10000 + (UInt32(characters[glyph.offset]) - 0xD800) << 10 + (UInt32(characters[glyph.offset + 1]) - 0xDC00))
        }
        return Unicode.Scalar(characters[glyph.offset])
    }

    // MARK: Glyphs

    /// An entry of ATSUGetGlyphInfo's array.
    public struct GlyphInfo: Hashable, Sendable {
        public var glyphID: UInt16
        public var flags: UInt32
        public var offset: Int
        /// The index of its run.
        public var run: Int
        public var idealX: Double
        public var screenX: Int
        public var caretX: Int
    }

    /// ATSUGetGlyphInfo: the glyphs of the characters, line after line.
    public func glyphInfo(of characters: Range<Int>) -> [GlyphInfo] {
        var result: [GlyphInfo] = []
        for line in lines {
            for index in line.glyphs where characters.contains(glyphs[index].offset) {
                let glyph = glyphs[index]
                // A combining mark is where the character it goes with is.
                var base = index
                while base > line.glyphs.lowerBound, glyphs[base].continuesCluster { base -= 1 }
                let x = line.positions[base - line.glyphs.lowerBound]
                result.append(GlyphInfo(glyphID: glyph.glyphID, flags: glyph.flags, offset: glyph.offset, run: glyph.run,
                                        idealX: x, screenX: Int(x.rounded()), caretX: Int(position(of: glyph.offset, fractional: false))))
            }
        }
        return result
    }

    // MARK: Carets

    /// Where an offset's caret is on its line: whole pixels unless
    /// `fractional`. A combining mark's is halfway across the character it
    /// goes with.
    public func position(of offset: Int, fractional: Bool) -> Double {
        position(of: offset, on: lines[lineIndex(of: offset)], fractional: fractional)
    }

    /// An offset's caret on a line, its end's included.
    private func position(of offset: Int, on line: Line, fractional: Bool) -> Double {
        let round: (Double) -> Double = { fractional ? $0 : $0.rounded() }
        let index = glyphIndex(at: offset)
        guard index < line.glyphs.upperBound, offset < line.range.upperBound else { return round(line.positions.last ?? 0) }
        let local = max(0, index - line.glyphs.lowerBound)
        guard glyphs[index].continuesCluster else { return round(line.positions[local]) }
        var start = index, end = index + 1
        while start > line.glyphs.lowerBound, glyphs[start].continuesCluster { start -= 1 }
        while end < line.glyphs.upperBound, glyphs[end].continuesCluster { end += 1 }
        let left = round(line.positions[start - line.glyphs.lowerBound]), right = round(line.positions[end - line.glyphs.lowerBound])
        return fractional ? (left + right) / 2 : ((left + right) / 2).rounded(.down)
    }

    /// ATSUCaret: the top of the caret, then its bottom, from the baseline
    /// of the offset's line.
    public struct Caret: Hashable, Sendable {
        public var x: Double
        public var y: Double
        public var deltaX: Double
        public var deltaY: Double
    }

    /// ATSUOffsetToPosition, ATSUOffsetToCursorPosition: an offset's caret,
    /// leaning as the font of the character after it.
    public func caret(at offset: Int) -> Caret {
        let line = lines[lineIndex(of: offset)]
        let x = position(of: offset, fractional: false)
        let slope = font(at: offset)?.slope ?? 0
        return Caret(x: x + slope * line.ascent, y: -line.ascent, deltaX: x - slope * line.descent, deltaY: line.descent)
    }

    public struct Hit: Hashable, Sendable {
        public var primary: Int
        /// Whether the point is on the left of its character.
        public var isLeading: Bool
        public var secondary: Int
    }

    /// The line a point from the first line's baseline is on.
    private func line(atY y: Double) -> Line {
        lines.first { y < $0.baseline + $0.descent } ?? lines.last!
    }

    /// ATSUPositionToOffset: the character a point on a line is over. On
    /// its left half the point is at the character's leading edge, its
    /// offset, the next one secondary; on its right half at its trailing
    /// edge, the next offset, its own secondary. Before the line it is at
    /// its start, past it at its end.
    public func hit(x: Double, y: Double) -> Hit {
        let line = line(atY: y)
        guard let first = line.positions.first, x >= first else {
            return Hit(primary: line.range.lowerBound, isLeading: true, secondary: line.range.lowerBound)
        }
        let clusters = clusterStarts(in: line)
        for (index, start) in clusters.enumerated() {
            let end = index + 1 < clusters.count ? clusters[index + 1] : line.range.upperBound
            let left = position(of: start, on: line, fractional: true), right = position(of: end, on: line, fractional: true)
            guard x < right else { continue }
            return x < (left + right) / 2 ? Hit(primary: start, isLeading: true, secondary: end) : Hit(primary: end, isLeading: false, secondary: start)
        }
        return Hit(primary: line.range.upperBound, isLeading: false, secondary: line.range.upperBound)
    }

    /// ATSUPositionToCursorOffset: the offset a cursor moving so stops at
    /// whose caret is nearest the point.
    public func hit(x: Double, y: Double, movement: CursorMovement) -> Hit {
        let line = line(atY: y)
        var best = line.range.lowerBound, distance = Double.infinity
        for offset in stops(movement) + [line.range.upperBound] where line.range.lowerBound ... line.range.upperBound ~= offset {
            let gap = abs(position(of: offset, on: line, fractional: true) - x)
            if gap < distance { (best, distance) = (offset, gap) }
        }
        return Hit(primary: best, isLeading: best < line.range.upperBound, secondary: best)
    }

    private func clusterStarts(in line: Line) -> [Int] {
        line.glyphs.filter { !glyphs[$0].continuesCluster || $0 == line.glyphs.lowerBound }.map { glyphs[$0].offset }
    }

    // MARK: Cursor movement

    /// ATSUCursorMovementType.
    public enum CursorMovement: UInt16, Sendable {
        /// One character, a surrogate pair's two units together.
        case character = 0
        /// A character with the combining marks after it.
        case typographicCluster = 1
        /// A word, or a character that isn't of one.
        case word = 2
        case characterCluster = 3
    }

    private func isWordCharacter(_ glyph: Glyph) -> Bool {
        guard let scalar = scalar(at: glyph.offset) else { return false }
        let properties = scalar.properties
        return glyph.continuesCluster || properties.isAlphabetic || properties.numericType != nil
    }

    /// The offsets a cursor moving so stops at, from the text's start to
    /// its end.
    private func stops(_ movement: CursorMovement) -> [Int] {
        var stops: [Int] = []
        for (index, glyph) in glyphs.enumerated() {
            switch movement {
            case .character:
                stops.append(glyph.offset)
            case .typographicCluster, .characterCluster:
                if !glyph.continuesCluster { stops.append(glyph.offset) }
            case .word:
                if glyph.continuesCluster { continue }
                if index > 0, isWordCharacter(glyph), isWordCharacter(glyphs[index - 1]) { continue }
                stops.append(glyph.offset)
            }
        }
        stops.append(range.upperBound)
        return stops
    }

    /// ATSUNextCursorPosition, ATSURightwardCursorPosition: the next stop
    /// after an offset; the end stays.
    public func next(after offset: Int, movement: CursorMovement) -> Int {
        stops(movement).first { $0 > offset } ?? range.upperBound
    }

    /// ATSUPreviousCursorPosition, ATSULeftwardCursorPosition: the stop
    /// before an offset; the start stays.
    public func previous(before offset: Int, movement: CursorMovement) -> Int {
        stops(movement).last { $0 < offset } ?? range.lowerBound
    }

    // MARK: Line breaking

    private func isSpace(_ unit: UInt16) -> Bool {
        unit == 0x20 || unit == 0x3000 || (0x2000 ... 0x200A).contains(unit)
    }

    /// ATSUBreakLine: where the line from `start` breaks to fit `width`
    /// (nil for no limit), before `limit` at the most: after the last
    /// spaces, or before the last tab, that the line's ink fits before
    /// (spaces at its end hang past the width), or after a line break.
    /// `inWord` when none fits and the line breaks in a word, after the
    /// characters that fit: none for a width too narrow for one.
    public func breakLine(from start: Int, width: Double?, limit: Int? = nil) -> (offset: Int, inWord: Bool) {
        let end = min(limit ?? range.upperBound, range.upperBound)
        guard start < end else { return (end, false) }
        let line = place(start ..< end)
        var opportunity: Int?
        var cluster = start
        for index in line.glyphs {
            let glyph = glyphs[index]
            let unit = characters[glyph.offset]
            if !glyph.continuesCluster {
                cluster = glyph.offset
                if glyph.offset > start {
                    let before = characters[glyph.offset - 1]
                    if unit == 0x09 || (isSpace(before) && !isSpace(unit)) || before == 0x2D { opportunity = glyph.offset }
                }
            }
            if isLineBreak(at: glyph.offset) { return (glyph.offset + glyph.units, false) }
            if let width, !isSpace(unit), unit != 0x09, line.positions[index - line.glyphs.lowerBound + 1] > width + 0.0001 {
                return opportunity.map { ($0, false) } ?? (cluster, true)
            }
        }
        return (end, false)
    }

    // MARK: Glyph bounds and highlighting

    /// ATSTrapezoid's corners, from the origin given, y down.
    public struct Trapezoid: Hashable, Sendable {
        public var upperLeft: (x: Double, y: Double)
        public var upperRight: (x: Double, y: Double)
        public var lowerRight: (x: Double, y: Double)
        public var lowerLeft: (x: Double, y: Double)

        public static func == (left: Trapezoid, right: Trapezoid) -> Bool {
            [left.upperLeft, left.upperRight, left.lowerRight, left.lowerLeft].map { [$0.x, $0.y] }
                == [right.upperLeft, right.upperRight, right.lowerRight, right.lowerLeft].map { [$0.x, $0.y] }
        }

        public func hash(into hasher: inout Hasher) {
            for corner in [upperLeft, upperRight, lowerRight, lowerLeft] {
                hasher.combine(corner.x)
                hasher.combine(corner.y)
            }
        }

        /// The whole pixels it is in.
        public var bounds: Rect {
            let xs = [upperLeft.x, upperRight.x, lowerRight.x, lowerLeft.x], ys = [upperLeft.y, lowerLeft.y]
            return Rect(top: Int16(clamping: Int(ys.min()!.rounded(.down))), left: Int16(clamping: Int(xs.min()!.rounded(.down))),
                        bottom: Int16(clamping: Int(ys.max()!.rounded(.up))), right: Int16(clamping: Int(xs.max()!.rounded(.up))))
        }
    }

    /// ATSUGetGlyphBounds: for each line the characters are on, the box from
    /// the caret before them to the one after, from the top of the line to
    /// its bottom, leaning as the carets do; at whole pixels, as
    /// kATSUseCaretOrigins and kATSUseDeviceOrigins put them, unless
    /// `fractional` (kATSUseFractionalOrigins). The first line's baseline is
    /// at `origin`.
    public func glyphBounds(of characters: Range<Int>, origin: (x: Double, y: Double), fractional: Bool) -> [Trapezoid] {
        var result: [Trapezoid] = []
        for line in lines {
            let start = max(characters.lowerBound, line.range.lowerBound), end = min(characters.upperBound, line.range.upperBound)
            guard start < end || (characters.isEmpty && line.range.contains(start)) else { continue }
            let left = position(of: start, on: line, fractional: fractional), right = position(of: end, on: line, fractional: fractional)
            let leftSlope = font(at: start)?.slope ?? 0
            let rightSlope = font(at: max(start, end - 1))?.slope ?? 0
            let top = origin.y + line.baseline - line.ascent, bottom = origin.y + line.baseline + line.descent
            result.append(Trapezoid(upperLeft: (origin.x + left + leftSlope * line.ascent, top),
                                    upperRight: (origin.x + right + rightSlope * line.ascent, top),
                                    lowerRight: (origin.x + right - rightSlope * line.descent, bottom),
                                    lowerLeft: (origin.x + left - leftSlope * line.descent, bottom)))
        }
        return result
    }

    /// ATSUGetTextHighlight: the pixels highlighting the characters covers,
    /// a rectangle for each of their lines; none for no characters.
    public func highlight(of characters: Range<Int>, origin: (x: Double, y: Double)) -> [Rect] {
        guard !characters.isEmpty else { return [] }
        return glyphBounds(of: characters, origin: origin, fractional: false).map(\.bounds)
    }
}

// MARK: - Soft line breaks

extension ATSUTypesetter {

    /// ATSUBatchBreakLines: the lines of the characters `range`, from its
    /// start, broken to fit `width`, starting again at each of `kept` (the
    /// breaks set by hand, which stay); the breaks.
    public func batchBreaks(in range: Range<Int>, width: Double?, kept: [Int]) -> [Int] {
        var breaks: [Int] = []
        var start = range.lowerBound
        let forced = kept.filter { $0 > range.lowerBound && $0 < range.upperBound }.sorted()
        while start < range.upperBound {
            let limit = forced.first { $0 > start } ?? range.upperBound
            var (offset, _) = breakLine(from: start, width: width, limit: limit)
            if offset <= start { offset = next(after: start, movement: .typographicCluster) }
            guard offset < range.upperBound else { break }
            breaks.append(offset)
            start = offset
        }
        return breaks
    }
}

// MARK: Characters without a glyph

public extension ATSUTypesetter {

    /// The first characters next to each other that their runs' fonts haven't
    /// (ATSUMatchFontsToText); none when every one has a glyph. Control
    /// characters need none.
    func missingCharacters(in range: Range<Int>) -> [(offset: Int, end: Int, character: Unicode.Scalar)] {
        var found: [(offset: Int, end: Int, character: Unicode.Scalar)] = []
        for glyph in glyphs where range.contains(glyph.offset) {
            guard let character = scalar(at: glyph.offset), character.value >= 0x20, glyph.glyphID == 0 || glyph.glyphID == Self.deletedGlyph,
                  !character.properties.isWhitespace else {
                if found.isEmpty { continue }
                break
            }
            found.append((glyph.offset, glyph.offset + glyph.units, character))
        }
        return found
    }
}
