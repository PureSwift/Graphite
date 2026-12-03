// A scroll bar as Mac OS 9.2.2 drew it on a 32-bit screen, with both arrows
// together at its end and a thumb of fixed length, as the machine was set up
// (ReferenceTests/Retro68/WindowFrame-macos-9.2.2-ppc.txt). A horizontal bar
// is a vertical one on its side, pixel for pixel.
//
// Not captured: pressed parts, a bar too short for its thumb and arrows, the
// proportional thumb, and where a thumb goes when its place isn't a whole
// pixel, which here is rounded down.

import GraphiteCore
import Graphite2D

public struct PlatinumScrollBar: Sendable {

    public enum Appearance: Hashable, Sendable {
        /// A bar that can be worked: a thumb and a shaded track, or, with
        /// nothing to scroll, grey arrows and an empty track.
        case active
        /// HiliteControl 254: the outline alone.
        case disabled
        /// HiliteControl 255, in a window that isn't in front: dim lines,
        /// grey arrows and no thumb. Its side toward the content stays black.
        case inactive
    }

    public var appearance: Appearance
    public var value: Int32
    public var minimum: Int32
    public var maximum: Int32

    public init(appearance: Appearance = .active, value: Int32 = 0, minimum: Int32 = 0, maximum: Int32 = 0) {
        self.appearance = appearance
        self.value = value
        self.minimum = minimum
        self.maximum = maximum
    }

    /// How far the thumb's first line is from the bar's, for a bar this long;
    /// nil if no thumb is drawn.
    public func thumbOffset(length: Int) -> Int? {
        guard appearance == .active, maximum > minimum, length >= 47 else { return nil }
        let travel = Int64(length - 47)
        let place = Int64(min(max(value, minimum), maximum)) - Int64(minimum)
        return Int(travel * place / (Int64(maximum) - Int64(minimum)))
    }

    /// Draws the bar in its control's rectangle, 16 pixels across: taller
    /// than wide, it is vertical.
    public func draw(bounds: Rect, in port: Port) {
        let width = Int(bounds.right) - Int(bounds.left)
        let height = Int(bounds.bottom) - Int(bounds.top)
        let isVertical = height >= width
        let length = isVertical ? height : width
        guard min(width, height) == 16, length >= 32 else { return }

        // Along the bar and across it, from its top left; the ends excluded.
        func rect(_ from: Int, _ near: Int, _ to: Int, _ far: Int) -> Rect {
            isVertical
                ? Rect(top: bounds.top &+ Int16(from), left: bounds.left &+ Int16(near),
                       bottom: bounds.top &+ Int16(to), right: bounds.left &+ Int16(far))
                : Rect(top: bounds.top &+ Int16(near), left: bounds.left &+ Int16(from),
                       bottom: bounds.top &+ Int16(far), right: bounds.left &+ Int16(to))
        }
        func paint(_ from: Int, _ near: Int, _ to: Int, _ far: Int, _ color: RGBColor) {
            port.paint(rect(from, near, to, far), color: color)
        }
        func picture(_ rows: [String], along: Int, across: Int) {
            port.paint(rows, at: rect(along, across, along, across).topLeft,
                       colors: Self.colors, isTransposed: !isVertical)
        }

        let black = Self.gray(0x00)
        let edge = appearance == .inactive ? Self.gray(0x55) : black
        paint(0, 0, length, 16, Self.gray(0xEE))
        // The ends and the far side, then the side toward the content.
        paint(0, 0, 1, 16, edge)
        paint(length - 1, 0, length, 16, edge)
        paint(0, 15, length, 16, edge)
        paint(1, 0, length - 1, 1, black)
        guard appearance != .disabled, length >= 32 + 15 else { return }

        // The two arrows' places, and the lines before each.
        let first = length - 31, second = length - 16
        if appearance == .active, maximum > minimum {
            paint(first, 0, first + 1, 16, black)
            paint(second, 0, second + 1, 16, black)
            let thumb = thumbOffset(length: length)
            if let thumb {
                shadeTrack(from: 1, to: thumb, paint: paint)
                shadeTrack(from: thumb + 17, to: first, paint: paint)
                paint(thumb, 0, thumb + 1, 16, black)
                paint(thumb + 16, 0, thumb + 17, 16, black)
                picture(Self.thumb, along: thumb + 1, across: 1)
            } else {
                shadeTrack(from: 1, to: first, paint: paint)
            }
            for (start, arrow) in [(first + 1, Self.backArrow), (second + 1, Self.forwardArrow)] {
                picture(Self.button, along: start, across: 1)
                picture(arrow, along: start + 5, across: 4)
            }
        } else {
            let line = appearance == .inactive ? edge : Self.gray(0x55)
            paint(first, 1, first + 1, 15, line)
            paint(second, 1, second + 1, 15, Self.gray(0x88))
            picture(Self.greyed(Self.backArrow), along: first + 6, across: 4)
            picture(Self.greyed(Self.forwardArrow), along: second + 6, across: 4)
        }
    }

    /// The pressed-in track, shaded at its start and sides.
    private func shadeTrack(from: Int, to: Int, paint: (Int, Int, Int, Int, RGBColor) -> Void) {
        guard from < to else { return }
        paint(from, 1, to, 14, Self.gray(0xAA))
        paint(from, 2, to, 3, Self.gray(0x88))
        paint(from, 1, to, 2, Self.gray(0x77))
        paint(from, 13, to, 14, Self.gray(0xBB))
        paint(from, 14, to, 15, Self.gray(0xCC))
        if from + 1 < to { paint(from + 1, 2, from + 2, 13, Self.gray(0x88)) }
        paint(from, 1, from + 1, 14, Self.gray(0x77))
    }

    // MARK: Colors and pictures

    private static func gray(_ value: UInt8) -> RGBColor {
        RGBColor(red8: value, green8: value, blue8: value)
    }

    private static let colors: [Character: RGBColor] = [
        "#": gray(0x00), "w": gray(0xFF), "e": gray(0xEE), "d": gray(0xDD), "b": gray(0xBB), "8": gray(0x88),
        "L": RGBColor(red8: 0xCC, green8: 0xCC, blue8: 0xFF), "M": RGBColor(red8: 0x99, green8: 0x99, blue8: 0xFF),
        "D": RGBColor(red8: 0x66, green8: 0x66, blue8: 0xCC), "N": RGBColor(red8: 0x33, green8: 0x33, blue8: 0x99),
    ]

    /// The pictures are a vertical bar's, rows along it.
    private static let thumb = [
        "eLLLLLLLLLLLLM",
        "LMMMMMMMMMMMMD",
        "LMMMMMMMMMMMMD",
        "LMMeLLLLLLMMMD",
        "LMMMNNNNNNNMMD",
        "LMMeLLLLLLMMMD",
        "LMMMNNNNNNNMMD",
        "LMMeLLLLLLMMMD",
        "LMMMNNNNNNNMMD",
        "LMMeLLLLLLMMMD",
        "LMMMNNNNNNNMMD",
        "LMMMMMMMMMMMMD",
        "LMMMMMMMMMMMMD",
        "LMMMMMMMMMMMMD",
        "MDDDDDDDDDDDDD",
    ]

    private static let button = ["wwwwwwwwwwwwwd"]
        + [String](repeating: "wddddddddddddb", count: 12)
        + ["dbbbbbbbbbbbbb"]

    private static let backArrow = [
        "...##...",
        "..####..",
        ".######.",
        "########",
    ]

    private static let forwardArrow = [String](backArrow.reversed())

    private static func greyed(_ rows: [String]) -> [String] {
        rows.map { String($0.map { $0 == "#" ? "8" : $0 }) }
    }
}
