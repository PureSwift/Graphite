// A whole window as it looks: its frame, which its definition draws, and
// its content from the window's buffer. What puts windows on a display,
// one at a time or composed on a screen, starts from this.

import GraphiteCore
import Graphite2D

public extension Window {

    /// The window's structure drawn into a buffer whose bounds are the
    /// structure's in global coordinates. The buffer is white where the
    /// structure's shape leaves a corner out.
    func picture(isActive: Bool) -> PixelBuffer {
        let picture = PixelBuffer(bounds: structureBounds, format: pixels.format)
        picture.fill(structureBounds, with: picture.value(for: .white))
        let port = Port(pixels: picture)
        if !contentBounds.isEmpty {
            port.copyBits(from: pixels, sourceRect: pixels.bounds, destinationRect: contentBounds)
        }
        drawFrame(isActive: isActive, in: port)
        return picture
    }

    /// kWindowMsgDraw: the window's frame, without the title's text, in a
    /// port in global coordinates.
    func drawFrame(isActive: Bool, in port: Port) {
        definition.draw(structure: structureBounds, kind: kind, isCollapsed: isCollapsed, isActive: isActive, in: port, for: self)
    }

    /// DrawGrowIcon: the grow box in the corner of a port that shows the
    /// window's content, the window's own unless another is given. Nothing
    /// is erased but the box.
    func drawGrowBox(isActive: Bool, in port: Port? = nil) {
        guard !isCollapsed else { return }
        let port = port ?? self.port
        definition.drawGrowBox(contentBounds: port.portRect, kind: kind, isActive: isActive, in: port, for: self)
    }
}
