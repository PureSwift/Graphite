// The Script Manager's calls on a line of Roman text in a port's font: where
// its characters fall when the line is stretched to a margin, which one is
// at a pixel, where the line breaks, and what a string is cut short to. They
// follow Inside Macintosh: Text.
//
// Text is MacRoman, one byte to a character, read left to right, so these
// don't apply to the two-byte and right-to-left scripts.

import GraphiteCore
import Graphite2D

/// MacRoman's bytes these calls look for.
private enum Character {
    static let space: UInt8 = 0x20
    static let carriageReturn: UInt8 = 0x0D
    static let ellipsis: UInt8 = 0xC9
}

/// A run of text and where each of its characters starts, in pixels from the
/// first, with the slop shared equally among its spaces. Text without spaces
/// isn't stretched.
public struct JustifiedText: Sendable {

    public let bytes: [UInt8]

    /// Where each character starts, and where the last ends.
    public let positions: [Double]

    /// The width added to each space.
    public let spaceExtra: Double

    /// `numerator` and `denominator` scale the text across, as StdText's do.
    public init(_ bytes: [UInt8], slop: Fixed, numerator: Int16 = 1, denominator: Int16 = 1, port: Port, fonts: FontRegistry) {
        let measured = port.measureText(MacRoman.decode(bytes).unicodeScalars, fonts: fonts)
        let spaces = bytes.reduce(0) { $0 + ($1 == Character.space ? 1 : 0) }
        let share = spaces == 0 ? 0 : Double(slop.rawValue) / 65536 / Double(spaces)
        let scale = numerator > 0 && denominator > 0 ? Double(numerator) / Double(denominator) : 1
        var before = 0.0
        var positions: [Double] = []
        for (index, position) in measured.enumerated() {
            positions.append(Double(position) * scale + before)
            if index < bytes.count, bytes[index] == Character.space { before += share }
        }
        self.bytes = bytes
        self.positions = positions
        spaceExtra = share
    }

    public var width: Double { positions.last ?? 0 }

    /// CharToPixel and MeasureJustified: the whole pixel where the character
    /// at an offset starts.
    public func pixel(of offset: Int) -> Int {
        Int((positions[max(0, min(offset, positions.count - 1))] + 0.5).rounded(.down))
    }

    /// PixelToChar's answer.
    public struct Hit: Hashable, Sendable {
        /// The character whose leading half the pixel is on, or the one after
        /// the character whose trailing half it is on.
        public var offset: Int
        /// Whether it is on a leading half. It isn't left of the text, and is
        /// right of it.
        public var isLeading: Bool
        /// How far right of the text it is; nil within the text or left of it.
        public var remaining: Double?
    }

    public func hit(at pixel: Double) -> Hit {
        guard pixel >= 0 else { return Hit(offset: 0, isLeading: false, remaining: nil) }
        guard pixel < width else { return Hit(offset: bytes.count, isLeading: true, remaining: pixel - width) }
        let index = max(0, (positions.firstIndex { $0 > pixel } ?? positions.count) - 1)
        let isLeading = pixel - positions[index] < (positions[index + 1] - positions[index]) / 2
        return Hit(offset: isLeading ? index : index + 1, isLeading: isLeading, remaining: nil)
    }
}

/// StyledLineBreak's answers: smBreakWord, smBreakChar and smBreakOverflow.
public enum LineBreakKind: Int8, Hashable, Sendable {
    /// At a word's start, or past a carriage return.
    case word = 0
    /// Within a word that no line has room for.
    case character = 1
    /// The run ends before the line does.
    case overflow = 2
}

public extension Port {

    /// DrawJustified: the text at the pen with the slop shared among its
    /// spaces, leaving the pen where the text ends.
    func drawJustified(_ bytes: [UInt8], slop: Fixed, numerator: Int16 = 1, denominator: Int16 = 1, fonts: FontRegistry) {
        let line = JustifiedText(bytes, slop: slop, numerator: numerator, denominator: denominator, port: self, fonts: fonts)
        let start = pen.location
        func move(to offset: Int) { pen.location = Point(v: start.v, h: start.h &+ Int16(clamping: line.pixel(of: offset))) }
        var word = 0
        for index in 0 ... bytes.count where index == bytes.count || bytes[index] == Character.space {
            if index > word {
                move(to: word)
                drawText(macRoman: bytes[word ..< index], fonts: fonts)
            }
            word = index + 1
        }
        move(to: bytes.count)
    }

    /// StyledLineBreak: where a line with `width` pixels left breaks in the
    /// characters of a run from `start` up to `end`. Spaces at the break need
    /// no room. A word too long for a line is broken only when the run is the
    /// line's first, as otherwise it can go on the next. The width returned is
    /// that of the characters before the break.
    func lineBreak(_ bytes: [UInt8], from start: Int, to end: Int, width: Double, isFirstRun: Bool, fonts: FontRegistry)
        -> (kind: LineBreakKind, offset: Int, width: Double) {
        let run = Array(bytes[start ..< end])
        let positions = JustifiedText(run, slop: Fixed(rawValue: 0), port: self, fonts: fonts).positions
        func result(_ kind: LineBreakKind, _ index: Int) -> (kind: LineBreakKind, offset: Int, width: Double) {
            (kind, start + index, positions[index])
        }
        var word = 0
        for (index, byte) in run.enumerated() {
            if byte == Character.carriageReturn { return result(.word, index + 1) }
            if index > 0, run[index - 1] == Character.space, byte != Character.space { word = index }
            guard byte != Character.space, positions[index + 1] > width else { continue }
            if word > 0 { return result(.word, word) }
            // At least one character, so that a narrow line gets somewhere.
            return isFirstRun ? result(.character, max(1, index)) : result(.word, 0)
        }
        return result(.overflow, run.count)
    }

    /// TruncString and TruncText: the text cut to fit in `width` pixels with
    /// an ellipsis at its end or in its middle; as it was if it fits; nil if
    /// not even the ellipsis does.
    func truncated(_ bytes: [UInt8], to width: Int, middle: Bool, fonts: FontRegistry) -> [UInt8]? {
        func fits(_ bytes: [UInt8]) -> Bool { textWidth(macRoman: bytes, fonts: fonts) <= width }
        if fits(bytes) { return bytes }
        for kept in stride(from: bytes.count - 1, through: 0, by: -1) {
            let tail = middle ? kept / 2 : 0
            let cut = bytes.prefix(kept - tail) + [Character.ellipsis] + bytes.suffix(tail)
            if fits(Array(cut)) { return Array(cut) }
        }
        return nil
    }
}

/// PortionLine: how much of a line's slop is a run's, to compare with the
/// line's other runs: one for each space, and none without.
public func justifiedPortion(_ bytes: [UInt8]) -> Fixed {
    Fixed(min(Int(Int16.max), bytes.reduce(0) { $0 + ($1 == Character.space ? 1 : 0) }))
}

/// VisibleLength: how many characters there are without the spaces at the
/// end.
public func visibleLength(_ bytes: [UInt8]) -> Int {
    (bytes.lastIndex { $0 != Character.space } ?? -1) + 1
}

/// GetFormatOrder: the order, left to right on the line, to draw format runs
/// in. Neighbors that read against the line's direction keep their own.
public func formatOrder(from first: Int16, to last: Int16, lineIsRightToLeft: Bool, runIsRightToLeft: (Int16) -> Bool) -> [Int16] {
    guard first <= last else { return [] }
    var order: [Int16] = []
    var against: [Int16] = []
    // In the order the line reads, then the other way for one that reads
    // from the right.
    for format in first ... last {
        if runIsRightToLeft(format) != lineIsRightToLeft {
            against.insert(format, at: 0)
        } else {
            order += against + [format]
            against = []
        }
    }
    order += against
    return lineIsRightToLeft ? order.reversed() : order
}
