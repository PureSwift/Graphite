// CopyDeepMask: a copy in a transfer mode, limited by a mask pixel map and a
// region. A deep mask's pixel sets how much of the destination stays, for each
// component: black none of it, white all of it.

import GraphiteCore

public extension Port {

    func copyDeepMask(from source: PixelBuffer, mask: PixelBuffer, sourceRect: Rect, maskRect: Rect, destinationRect: Rect,
                      mode: TransferMode = .srcCopy, maskRegion: Region? = nil) {
        guard let pixels, !sourceRect.isEmpty, !maskRect.isEmpty, !destinationRect.isEmpty else { return }
        var area = drawableRegion.intersection(Region(rect: destinationRect))
        if let maskRegion { area = area.intersection(maskRegion) }
        guard !area.isEmpty else { return }

        // What CopyBits would leave, made apart from the destination, which
        // then takes it as far as the mask says.
        let result = PixelBuffer(bounds: pixels.bounds, format: pixels.format, colorTable: pixels.colorTable)
        let copy = Port(pixels: result)
        copy.foreColor = foreColor
        copy.backColor = backColor
        copy.opColor = opColor
        for rect in area.rectangles {
            for v in rect.top ..< rect.bottom {
                for h in rect.left ..< rect.right {
                    let point = Point(v: v, h: h)
                    if let value = pixels.value(at: point) { result.setValue(value, at: point) }
                }
            }
        }
        copy.copyBits(from: source, sourceRect: sourceRect, destinationRect: destinationRect, mode: mode, mask: area)

        for rect in area.rectangles {
            for v in rect.top ..< rect.bottom {
                let maskRow = Int(maskRect.top) + (Int(v) - Int(destinationRect.top)) * maskRect.height / destinationRect.height
                for h in rect.left ..< rect.right {
                    let maskColumn = Int(maskRect.left)
                        + (Int(h) - Int(destinationRect.left)) * maskRect.width / destinationRect.width
                    let from = Point(v: Int16(clamping: maskRow), h: Int16(clamping: maskColumn))
                    let point = Point(v: v, h: h)
                    guard let maskValue = mask.value(at: from), let drawn = result.value(at: point) else { continue }
                    if mask.format.depth == 1 {
                        if maskValue != 0 { pixels.setValue(drawn, at: point) }
                        continue
                    }
                    let keep = mask.color(for: maskValue)
                    if keep == .white { continue }
                    if keep == .black {
                        pixels.setValue(drawn, at: point)
                        continue
                    }
                    guard let existing = pixels.color(at: point) else { continue }
                    let new = result.color(for: drawn)
                    pixels.setColor(RGBColor(red8: blend(new.red8, existing.red8, keep.red8),
                                             green8: blend(new.green8, existing.green8, keep.green8),
                                             blue8: blend(new.blue8, existing.blue8, keep.blue8)),
                                    at: point)
                }
            }
        }
    }
}

/// One component of a masked pixel, as Mac OS 9.2.2 rounds it; one that
/// doesn't change is left alone.
private func blend(_ drawn: UInt8, _ existing: UInt8, _ keep: UInt8) -> UInt8 {
    if drawn == existing { return drawn }
    return UInt8((Int(drawn) * (255 - Int(keep))) >> 8 + (Int(existing) * (Int(keep) + 1)) >> 8)
}
