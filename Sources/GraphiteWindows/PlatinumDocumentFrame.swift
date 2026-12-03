// A document window's frame and its grow box as Mac OS 9.2.2 drew them on a
// 32-bit screen (ReferenceTests/Retro68/WindowFrame-macos-9.2.2-ppc.txt): a
// zoomDocProc window with a close box. The title's text isn't drawn: the
// caller draws it in the break the stripes leave for it.
//
// Not captured: a window without a close or zoom box, where the stripes here
// run to the frame, and a window too small for its boxes.

import GraphiteCore
import Graphite2D

public struct PlatinumDocumentFrame: Sendable {

    /// The front window's look; else the dim one, with no stripes or boxes.
    public var isActive: Bool
    public var hasCloseBox: Bool
    public var hasZoomBox: Bool
    /// The width of the break in the stripes, 0 for none: more than the
    /// title's text, which has room to either side. "untitled" had 56.
    public var titleGap: Int16

    public init(isActive: Bool = true, hasCloseBox: Bool = true, hasZoomBox: Bool = true, titleGap: Int16 = 0) {
        self.isActive = isActive
        self.hasCloseBox = hasCloseBox
        self.hasZoomBox = hasZoomBox
        self.titleGap = titleGap
    }

    /// The break in the stripes, as high as the title bar's stripes and a row
    /// more above and below: where the title's text goes. Empty without one.
    public func titleArea(of structure: Rect) -> Rect {
        guard titleGap > 0 else { return .zero }
        let left = structure.left &+ (structure.right &- structure.left &- 3 &- titleGap) / 2
        return Rect(top: structure.top &+ 3, left: left, bottom: structure.top &+ 18, right: left &+ titleGap)
    }

    /// Draws everything of the structure around the content, which is left
    /// as it is, as are the two pixels past the shadow's ends.
    public func draw(structure: Rect, in port: Port) {
        let width = Int(structure.right) - Int(structure.left)
        let height = Int(structure.bottom) - Int(structure.top)
        guard width > 13, height > 29 else { return }

        // Rows and columns from the structure's top left; the ends excluded.
        func paint(_ top: Int, _ left: Int, _ bottom: Int, _ right: Int, _ color: RGBColor) {
            port.paint(Rect(top: structure.top &+ Int16(top), left: structure.left &+ Int16(left),
                            bottom: structure.top &+ Int16(bottom), right: structure.left &+ Int16(right)),
                       color: color)
        }
        func outline(_ top: Int, _ left: Int, _ bottom: Int, _ right: Int, _ color: RGBColor) {
            paint(top, left, top + 1, right, color)
            paint(bottom - 1, left, bottom, right, color)
            paint(top, left, bottom, left + 1, color)
            paint(top, right - 1, bottom, right, color)
        }

        let edge = isActive ? Self.black : Self.gray(0x55)
        let face = isActive ? Self.gray(0xCC) : Self.gray(0xDD)
        // The content's top, left, bottom and right.
        let (top, left, bottom, right) = (22, 6, height - 7, width - 7)

        // The shadow, then the window's outline.
        paint(2, width - 1, height, width, edge)
        paint(height - 1, 2, height, width, edge)
        outline(0, 0, height - 1, width - 1, edge)

        paint(1, 1, top, width - 2, face)
        paint(bottom, 1, height - 2, width - 2, face)
        paint(top, 1, bottom, left, face)
        paint(top, right, bottom, width - 2, face)

        if isActive {
            let light = Self.gray(0xFF), dark = Self.gray(0x99)
            paint(1, 1, 2, width - 3, light)
            paint(1, 1, height - 3, 2, light)
            paint(2, width - 3, height - 2, width - 2, dark)
            paint(height - 3, 2, height - 2, width - 2, dark)
            // The bevel the content sits in.
            paint(top - 2, left - 2, top - 1, right + 1, dark)
            paint(top - 2, left - 2, bottom + 1, left - 1, dark)
            paint(top - 1, right + 1, bottom + 2, right + 2, light)
            paint(bottom + 1, left - 1, bottom + 2, right + 2, light)
        }
        outline(top - 1, left - 1, bottom + 1, right + 1, edge)

        guard isActive else { return }
        drawStripes(structure: structure, width: width, in: port)
        let colors = Self.boxColors
        if hasCloseBox {
            port.paint(Self.closeBox, at: Point(v: structure.top &+ 4, h: structure.left &+ 4), colors: colors)
        }
        if hasZoomBox {
            port.paint(Self.zoomBox, at: Point(v: structure.top &+ 4, h: structure.right &- 34), colors: colors)
        }
        port.paint(Self.collapseBox, at: Point(v: structure.top &+ 4, h: structure.right &- 18), colors: colors)
    }

    /// Six pairs of stripes, the darker of each a pixel to the right.
    private func drawStripes(structure: Rect, width: Int, in port: Port) {
        let start = hasCloseBox ? 21 : 4
        let end = hasZoomBox ? width - 39 : width - 23
        let gap = titleArea(of: structure)
        var runs = [(start, end)]
        if !gap.isEmpty {
            let left = Int(gap.left) - Int(structure.left)
            runs = [(start, left), (left + Int(titleGap), end)]
        }
        for row in 4 ..< 16 {
            let shift = row % 2
            for (from, to) in runs where from < to {
                let top = structure.top &+ Int16(row)
                port.paint(Rect(top: top, left: structure.left &+ Int16(from + shift),
                                bottom: top &+ 1, right: structure.left &+ Int16(to + shift)),
                           color: shift == 0 ? Self.gray(0xFF) : Self.gray(0x77))
            }
        }
    }

    /// DrawGrowIcon: the grow box of a document window with this content, in
    /// the content's bottom right corner and a pixel of the frame past it.
    /// An inactive window's is blank.
    public static func drawGrowBox(contentBounds content: Rect, isActive: Bool, in port: Port) {
        let corner = Point(v: content.bottom &- 14, h: content.right &- 14)
        let box = Rect(top: corner.v, left: corner.h, bottom: content.bottom &+ 2, right: content.right &+ 2)
        // The lines along its top and left, the scroll bars' ends.
        let line = isActive ? black : gray(0x55)
        port.paint(Rect(top: corner.v &- 1, left: corner.h &- 1, bottom: corner.v, right: content.right &+ 1), color: line)
        port.paint(Rect(top: corner.v &- 1, left: corner.h &- 1, bottom: content.bottom &+ 1, right: corner.h), color: line)
        port.paint(box, color: isActive ? gray(0xCC) : gray(0xDD))
        guard isActive else { return }
        let light = gray(0xFF)
        port.paint(Rect(top: corner.v, left: corner.h, bottom: corner.v &+ 1, right: box.right), color: light)
        // The left line goes on to meet the frame's, past the content.
        port.paint(Rect(top: corner.v, left: corner.h, bottom: box.bottom, right: corner.h &+ 1), color: light)
        port.paint(growRidges, at: Point(v: corner.v &+ 2, h: corner.h &+ 1),
                   colors: ["w": light, "7": gray(0x77), "a": gray(0xAA)])
    }

    // MARK: Colors and pictures

    private static let black = gray(0x00)

    private static func gray(_ value: UInt8) -> RGBColor {
        RGBColor(red8: value, green8: value, blue8: value)
    }

    private static let boxColors: [Character: RGBColor] = [
        "w": gray(0xFF), "e": gray(0xEE), "d": gray(0xDD), "c": gray(0xCC), "b": gray(0xBB),
        "a": gray(0xAA), "9": gray(0x99), "8": gray(0x88), "2": gray(0x22),
    ]

    private static let closeBox = [
        "888888888888c",
        "822222222222w",
        "82wcccccccc2w",
        "82c99aabbc82w",
        "82c9aabbcc82w",
        "82caabbccd82w",
        "82cabbccdd82w",
        "82cbbccdde82w",
        "82cbccddee82w",
        "82cccddeew82w",
        "82c888888882w",
        "822222222222w",
        "cwwwwwwwwwwww",
    ]

    private static let zoomBox = [
        "888888888888c",
        "822222222222w",
        "82wcccc2ccc2w",
        "82c99aa2bc82w",
        "82c9aab2cc82w",
        "82caabb2cd82w",
        "82cabbc2dd82w",
        "82222222de82w",
        "82cbccddee82w",
        "82cccddeew82w",
        "82c888888882w",
        "822222222222w",
        "cwwwwwwwwwwww",
    ]

    private static let collapseBox = [
        "888888888888c",
        "822222222222w",
        "82wcccccccc2w",
        "82c99aabbc82w",
        "82c9aabbcc82w",
        "822222222222w",
        "82cabbccdd82w",
        "822222222222w",
        "82cbccddee82w",
        "82cccddeew82w",
        "82c888888882w",
        "822222222222w",
        "cwwwwwwwwwwww",
    ]

    /// Three diagonal ridges, lit from the top left.
    private static let growRidges = [
        ".............",
        ".......ww....",
        "......w.7....",
        ".....w.7.ww..",
        "....w.7.w.7..",
        "...w.7.w.7.ww",
        "..w.7.w.7.w.7",
        "..a7.w.7.w.7.",
        "....w.7.w.7..",
        "....a7.w.7...",
        "......w.7....",
        "......a7.....",
        ".............",
    ]
}
