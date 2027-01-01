// Highlighting: Color QuickDraw's way of marking a selection. Where a shape
// or an image is drawn, pixels of the background color become the highlight
// color, and pixels of the highlight color become the background again, so
// that drawing it twice takes it away. A program asks for it with the hilite
// mode, or by clearing HiliteMode's bit, after which one drawing call that
// would invert highlights instead. On 1-bit pixels it is inversion.

import GraphiteCore

extension Port {

    /// The mode to draw with for one a program chose: hilite where the port
    /// is highlighting and the mode is patXor or srcXor.
    public func drawingMode(_ mode: TransferMode) -> TransferMode {
        let inverts = mode.booleanOperation == TransferMode.srcXor.rawValue
        guard mode.base == .hilite || isHighlighting && inverts else { return mode }
        return pixels?.format.depth == 1 ? .srcXor : .hilite
    }

    /// Exchanges the background and highlight colors at a point; a pixel of
    /// neither is left.
    public func highlight(at point: Point) {
        guard let pixels, let existing = pixels.color(at: point) else { return }
        // Compared as the pixels hold them, which may be fewer bits a color.
        let value = pixels.value(for: existing)
        let background = pixels.value(for: backColor), highlighted = pixels.value(for: highlightColor)
        if value == background {
            pixels.setValue(highlighted, at: point)
        } else if value == highlighted {
            pixels.setValue(background, at: point)
        }
    }
}
