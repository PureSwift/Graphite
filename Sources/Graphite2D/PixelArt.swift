// What drawing a window's frame and its controls takes: flat colors and the
// small pictures of boxes and arrows, drawn in a port within what it can draw.

import GraphiteCore

public extension Port {

    /// Fills a rectangle with a color, whatever the port's colors, pattern and
    /// pen, which are left as they were.
    func paint(_ rect: Rect, color: RGBColor) {
        guard !rect.isEmpty else { return }
        let saved = foreColor
        foreColor = color
        draw(Region(rect: rect), pattern: .black, mode: .patCopy)
        foreColor = saved
    }

    /// Draws a picture written as rows of characters, its top left at
    /// `origin`: each character `colors` has paints a pixel, the others none.
    /// Transposed, the rows are columns.
    func paint(_ rows: [String], at origin: Point, colors: [Character: RGBColor], isTransposed: Bool = false) {
        for (v, row) in rows.enumerated() {
            for (h, character) in row.enumerated() {
                guard let color = colors[character] else { continue }
                let top = origin.v &+ Int16(isTransposed ? h : v)
                let left = origin.h &+ Int16(isTransposed ? v : h)
                paint(Rect(top: top, left: left, bottom: top &+ 1, right: left &+ 1), color: color)
            }
        }
    }
}
