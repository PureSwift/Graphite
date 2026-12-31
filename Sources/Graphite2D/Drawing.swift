// Drawing in a port, as QuickDraw draws: every shape becomes the region it
// covers, which is drawn with a pattern and a transfer mode, clipped to the
// port's pixels, clip region and visible region. A pattern's bits are
// the foreground color and its clear bits the background color. Patterns
// repeat from the origin of the port's local coordinates, as Mac OS 9.2.2
// drew them, or from where the port's patternOrigin puts it.

import GraphiteCore

/// What QuickDraw's shape calls do: FrameRect, PaintRect, EraseRect,
/// InvertRect and FillRect, and their ovals', round rectangles', arcs',
/// polygons' and regions' calls.
public enum ShapeOperation: Hashable, Sendable {
    /// The outline, inside the shape, the pen's size thick, with the pen's
    /// pattern and mode.
    case frame
    /// The shape, with the pen's pattern and mode.
    case paint
    /// The shape, with the background pattern.
    case erase
    /// The shape's pixels inverted.
    case invert
    /// The shape, with a pattern.
    case fill(Pattern)
}

public extension Port {

    /// Draws a region with a pattern and mode, in the port's colors, where
    /// the port can draw.
    func draw(_ region: Region, pattern: Pattern, mode: TransferMode) {
        draw(clipped: region.intersection(drawableRegion), pattern: pattern, mode: mode)
    }

    /// The foreground color as indexed pixels show it: if it and a different
    /// background color have the same pixel value, the inverse of that value,
    /// as Color QuickDraw kept them apart.
    internal var inkColor: RGBColor {
        guard let pixels, pixels.format.isIndexed, foreColor != backColor else { return foreColor }
        let back = pixels.value(for: backColor)
        guard pixels.value(for: foreColor) == back else { return foreColor }
        return pixels.color(for: ~back & (1 << UInt32(pixels.format.depth) - 1))
    }

    /// Draws a region already clipped to what may be drawn, which must lie
    /// within the pixels.
    internal func draw(clipped area: Region, pattern: Pattern, mode: TransferMode) {
        guard let pixels, !area.isEmpty else { return }
        let foreColor = inkColor, mode = drawingMode(mode)
        // The fast case: one color copied over what is there.
        if mode.base == .patCopy, pattern.isSolid {
            let value = pixels.value(for: pattern.rows[0] == 0 ? backColor : foreColor)
            for rect in area.rectangles { pixels.fill(rect, with: value) }
            return
        }
        for rect in area.rectangles {
            for v in rect.top ..< rect.bottom {
                for h in rect.left ..< rect.right {
                    let point = Point(v: v, h: h)
                    // A pixel pattern's pixel is drawn as a set bit of its own color.
                    let place = point + patternOrigin
                    let own = pattern.tile?.color(at: place)
                    let isSet = own == nil ? pattern.isSet(at: place) : true
                    if mode == .hilite {
                        if isSet { highlight(at: point) }
                        continue
                    }
                    guard let existing = pixels.color(at: point) else { continue }
                    let color = mode.combine(isForeground: isSet, drawn: own ?? foreColor, existing: existing,
                                             fore: own ?? foreColor, back: backColor, opColor: opColor)
                    if mode.booleanOperation == 2 || mode.booleanOperation == 6, pixels.format.isIndexed {
                        // Xor on indexed pixels inverts the index's bits, as
                        // QuickDraw does.
                        if (mode.booleanOperation == 2) == isSet, let value = pixels.value(at: point) {
                            pixels.setValue(~value & (1 << UInt32(pixels.format.depth) - 1), at: point)
                        }
                        continue
                    }
                    pixels.setValue(pixels.value(for: color), at: point)
                }
            }
        }
    }

    /// Does one of QuickDraw's shape operations on a region. With the pen
    /// hidden nothing is drawn, whatever the operation.
    func perform(_ operation: ShapeOperation, on region: Region, outline: () -> Region) {
        // A region being recorded takes a framed shape.
        if openRegion != nil, case .frame = operation { record(region) }
        guard isPenVisible else { return }
        switch operation {
        case .frame:
            draw(outline(), pattern: pen.pattern, mode: pen.mode)
        case .paint:
            draw(region, pattern: pen.pattern, mode: pen.mode)
        case .erase:
            draw(region, pattern: backPattern, mode: .patCopy)
        case .invert:
            draw(region, pattern: .black, mode: .patXor)
        case .fill(let pattern):
            draw(region, pattern: pattern, mode: .patCopy)
        }
    }

    /// FrameRect, PaintRect, EraseRect, InvertRect, FillRect.
    func perform(_ operation: ShapeOperation, rect: Rect) {
        let region = Region(rect: rect)
        perform(operation, on: region) { region.subtracting(Region(rect: rect.insetBy(dh: pen.size.h, dv: pen.size.v))) }
    }

    /// FrameOval, PaintOval, EraseOval, InvertOval, FillOval.
    func perform(_ operation: ShapeOperation, oval rect: Rect) {
        let region = Region.oval(in: rect)
        perform(operation, on: region) { region.subtracting(.oval(in: rect.insetBy(dh: pen.size.h, dv: pen.size.v))) }
    }

    /// FrameRoundRect and the rest.
    func perform(_ operation: ShapeOperation, roundRect rect: Rect, ovalWidth: Int16, ovalHeight: Int16) {
        let region = Region.roundRect(rect, ovalWidth: ovalWidth, ovalHeight: ovalHeight)
        perform(operation, on: region) {
            let inner = Region.roundRect(rect.insetBy(dh: pen.size.h, dv: pen.size.v),
                                         ovalWidth: ovalWidth &- 2 &* pen.size.h, ovalHeight: ovalHeight &- 2 &* pen.size.v)
            return region.subtracting(inner)
        }
    }

    /// FrameArc and the rest: FrameArc draws the oval's edge alone, not the
    /// wedge's sides.
    func perform(_ operation: ShapeOperation, arc rect: Rect, startAngle: Int16, arcAngle: Int16) {
        let region = Region.arc(in: rect, startAngle: startAngle, arcAngle: arcAngle)
        // The arc's edge alone isn't closed, so it encloses nothing to record.
        if openRegion != nil, case .frame = operation {
            guard isPenVisible else { return }
            draw(region.subtracting(.oval(in: rect.insetBy(dh: pen.size.h, dv: pen.size.v))), pattern: pen.pattern, mode: pen.mode)
            return
        }
        perform(operation, on: region) {
            region.subtracting(.oval(in: rect.insetBy(dh: pen.size.h, dv: pen.size.v)))
        }
    }

    /// FramePoly and the rest: FramePoly draws lines between the points, as
    /// LineTo does, and leaves the pen at the last one.
    func perform(_ operation: ShapeOperation, polygon: Polygon) {
        guard case .frame = operation else {
            perform(operation, on: .polygon(polygon)) { Region() }
            return
        }
        // A region being recorded takes the polygon itself.
        if openRegion != nil { record(.polygon(polygon)) }
        if isPenVisible {
            for (a, b) in zip(polygon.points, polygon.points.dropFirst()) {
                draw(.line(from: a, to: b, pen: pen.size), pattern: pen.pattern, mode: pen.mode)
            }
        }
        if let last = polygon.points.last { pen.location = last }
    }

    /// FrameRgn and the rest: FrameRgn draws inside the region's edge.
    func perform(_ operation: ShapeOperation, region: Region) {
        perform(operation, on: region) { region.subtracting(region.insetBy(dh: pen.size.h, dv: pen.size.v)) }
    }

    /// LineTo: a line from the pen's location to a point, which becomes the
    /// pen's location.
    func line(to point: Point) {
        recordLine(from: pen.location, to: point)
        if isPenVisible {
            draw(.line(from: pen.location, to: point, pen: pen.size), pattern: pen.pattern, mode: pen.mode)
        }
        pen.location = point
    }

    /// Line: a line by a distance from the pen's location.
    func line(dh: Int16, dv: Int16) {
        line(to: pen.location + Point(v: dv, h: dh))
    }

    /// EraseRect of the port's rectangle, as a new window's is.
    func eraseAll() {
        perform(.erase, rect: portRect)
    }
}
