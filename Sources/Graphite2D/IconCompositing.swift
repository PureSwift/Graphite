// Showing an icon's plot in a port.

import GraphiteCore

extension Port {

    /// Composites an icon's plot over the port's pixels, inside its clip and
    /// visible regions, each pixel over what is under it as
    /// `IconDrawing.blend` has it. A port with its pen hidden, or with no
    /// pixels, shows nothing.
    public func draw(_ plot: IconPlot) {
        guard isPenVisible, let pixels else { return }
        let shown = clipRegion.intersection(visibleRegion)
        for row in 0 ..< plot.bounds.height {
            for column in 0 ..< plot.bounds.width {
                let value = plot.image.value(column: column, row: row)
                guard value >> 24 != 0 else { continue }
                let point = Point(v: plot.bounds.top &+ Int16(row), h: plot.bounds.left &+ Int16(column))
                guard pixels.bounds.contains(point), shown.contains(point), let under = pixels.color(at: point) else { continue }
                let back = UInt32(under.red >> 8) << 16 | UInt32(under.green >> 8) << 8 | UInt32(under.blue >> 8)
                let blended = IconDrawing.blend(value, over: back)
                pixels.setColor(RGBColor(red8: UInt8(blended >> 16 & 0xFF), green8: UInt8(blended >> 8 & 0xFF), blue8: UInt8(blended & 0xFF)),
                                at: point)
            }
        }
    }
}
