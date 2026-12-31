// CopyBits and its kin: pixels from one buffer to another, between any
// depths, scaled to fit the destination rectangle, in a transfer mode,
// clipped to the destination port and a mask region. A 1-bit source is
// colorized: its set bits are the port's foreground color and its clear bits
// its background color; and it is scaled as Mac OS 9.2.2 scaled one
// (ReferenceTests/Retro68/CopyBits-macos-9.2.2-ppc.txt). A deeper source's
// destination pixel takes the source pixel its center falls on, which has
// not been measured. A source pixel outside its buffer leaves the
// destination pixel, where QuickDraw read the memory there.

#if canImport(Glibc)
import Glibc
#elseif canImport(Musl)
import Musl
#elseif canImport(Darwin)
import Darwin
#endif
import GraphiteCore

public extension Port {

    /// CopyBits into this port: `sourceRect` is in the source's
    /// coordinates, `destinationRect` and `mask` in the port's.
    func copyBits(from source: PixelBuffer, sourceRect: Rect, destinationRect: Rect, mode: TransferMode = .srcCopy, mask: Region? = nil) {
        guard let pixels else { return }
        let mode = drawingMode(mode)
        var area = drawableRegion.intersection(Region(rect: destinationRect))
        if let mask { area = area.intersection(mask) }
        guard !area.isEmpty, !sourceRect.isEmpty, !destinationRect.isEmpty else { return }
        let isBitmap = source.format.depth == 1
        let ink = inkColor
        // A copy within the same memory reads it as it was.
        let source = source.baseAddress == pixels.baseAddress ? source.duplicate() : source
        // The same pixels, unscaled, in the same format and table: copied as
        // stored.
        let raw = mode.base == .srcCopy && !isBitmap && source.format == pixels.format
            && (!source.format.isIndexed || source.colorTable.colors == pixels.colorTable.colors)
        // Pixels of whole bytes copied as stored, and 16- and 32-bit ones
        // copied to the other depth, need no color, and go a row at a time.
        let isDirectCopy = mode.base == .srcCopy && !source.format.isIndexed && !pixels.format.isIndexed
        if isDirectCopy || raw && source.format.depth >= 8 {
            for rect in area.rectangles {
                pixels.copyRows(from: source, in: rect, sourceRect: sourceRect, destinationRect: destinationRect)
            }
            return
        }
        for rect in area.rectangles {
            for v in rect.top ..< rect.bottom {
                let rows = samples(v, destinationRect.top, destinationRect.height, sourceRect.top, sourceRect.height, isBitmap)
                for h in rect.left ..< rect.right {
                    let columns = samples(h, destinationRect.left, destinationRect.width, sourceRect.left, sourceRect.width, isBitmap)
                    let to = Point(v: v, h: h)
                    guard let value = source.value(rows: rows, columns: columns) else { continue }
                    if raw {
                        pixels.setValue(value, at: to)
                        continue
                    }
                    if mode.base == .hilite {
                        if isBitmap ? value != 0 : source.color(for: value) != backColor { highlight(at: to) }
                        continue
                    }
                    guard let existing = pixels.color(at: to) else { continue }
                    let color: RGBColor
                    if isBitmap {
                        // The arithmetic modes see the colorized pixel; the
                        // boolean ones only whether it is set.
                        let drawn = mode.booleanOperation != nil || value != 0 ? ink : backColor
                        color = mode.combine(isForeground: value != 0, drawn: drawn, existing: existing,
                                             fore: ink, back: backColor, opColor: opColor)
                    } else {
                        color = combine(source.color(for: value), existing: existing, mode: mode)
                    }
                    pixels.setValue(pixels.value(for: color), at: to)
                }
            }
        }
    }

    /// CopyBits from this port's pixels into another buffer.
    func copyBits(from source: Port, sourceRect: Rect, destinationRect: Rect, mode: TransferMode = .srcCopy, mask: Region? = nil) {
        guard let buffer = source.pixels else { return }
        copyBits(from: buffer, sourceRect: sourceRect, destinationRect: destinationRect, mode: mode, mask: mask)
    }

    /// CopyMask: the source's pixels where the mask's are set; a mask of
    /// another depth than 1 counts any pixel that isn't white.
    func copyMask(from source: PixelBuffer, mask: PixelBuffer, sourceRect: Rect, maskRect: Rect, destinationRect: Rect) {
        guard let pixels else { return }
        let area = drawableRegion.intersection(Region(rect: destinationRect))
        guard !area.isEmpty, !sourceRect.isEmpty, !maskRect.isEmpty else { return }
        let source = source.baseAddress == pixels.baseAddress ? source.duplicate() : source
        let isBitmap = source.format.depth == 1, isBitMask = mask.format.depth == 1
        for rect in area.rectangles {
            for v in rect.top ..< rect.bottom {
                let rows = samples(v, destinationRect.top, destinationRect.height, sourceRect.top, sourceRect.height, isBitmap)
                let maskRows = samples(v, destinationRect.top, destinationRect.height, maskRect.top, maskRect.height, isBitMask)
                for h in rect.left ..< rect.right {
                    let maskColumns = samples(h, destinationRect.left, destinationRect.width, maskRect.left, maskRect.width, isBitMask)
                    guard let maskValue = mask.value(rows: maskRows, columns: maskColumns) else { continue }
                    let isSet = isBitMask ? maskValue != 0 : mask.color(for: maskValue) != .white
                    guard isSet else { continue }
                    let columns = samples(h, destinationRect.left, destinationRect.width, sourceRect.left, sourceRect.width, isBitmap)
                    guard let value = source.value(rows: rows, columns: columns) else { continue }
                    let color = isBitmap ? (value != 0 ? foreColor : backColor) : source.color(for: value)
                    pixels.setColor(color, at: Point(v: v, h: h))
                }
            }
        }
    }

    /// ScrollRect: the pixels in a rectangle moved by (dh, dv), and the part
    /// left behind erased. Returns that part, which the program redraws
    /// (the update region).
    @discardableResult
    func scroll(_ rect: Rect, dh: Int16, dv: Int16) -> Region {
        guard let pixels else { return Region() }
        let area = drawableRegion.intersection(Region(rect: rect))
        guard !area.isEmpty else { return Region() }
        let bounds = area.bounds
        let moved = area.offsetBy(dh: dh, dv: dv).intersection(area)
        // Read every pixel first, so that rows and columns overlapping the
        // move aren't read after they are written.
        var copies: [(Point, UInt32)] = []
        for target in moved.rectangles {
            for v in target.top ..< target.bottom {
                for h in target.left ..< target.right {
                    if let value = pixels.value(at: Point(v: v &- dv, h: h &- dh)) { copies.append((Point(v: v, h: h), value)) }
                }
            }
        }
        for (point, value) in copies { pixels.setValue(value, at: point) }
        let update = Region(rect: bounds).intersection(area).subtracting(moved)
        draw(clipped: update, pattern: backPattern, mode: .patCopy)
        return update
    }

    /// A color source pixel in a mode: copied, or combined with what is
    /// there. In the boolean modes a source pixel is foreground where it
    /// isn't the background color.
    private func combine(_ color: RGBColor, existing: RGBColor, mode: TransferMode) -> RGBColor {
        switch mode.base {
        case .srcCopy:
            return color
        case .notSrcCopy:
            return RGBColor(red: ~color.red, green: ~color.green, blue: ~color.blue)
        default:
            if mode.booleanOperation != nil {
                let isForeground = color != backColor
                return mode.combine(isForeground: isForeground, drawn: color, existing: existing, fore: foreColor, back: backColor, opColor: opColor)
            }
            return mode.combine(isForeground: true, drawn: color, existing: existing, fore: foreColor, back: backColor, opColor: opColor)
        }
    }
}

/// The source coordinate a destination pixel's center falls on.
private func scale(_ value: Int16, from origin: Int16, _ length: Int, to sourceOrigin: Int16, _ sourceLength: Int) -> Int16 {
    guard length != sourceLength else { return sourceOrigin &+ (value &- origin) }
    // The product can pass 32 bits.
    let offset = (2 * (Int64(value) - Int64(origin)) + 1) * Int64(sourceLength) / (2 * Int64(length))
    return Int16(clamping: Int64(sourceOrigin) + offset)
}

/// The source coordinates a destination coordinate takes. A bitmap shrunk to
/// less than its size takes every source pixel the destination pixel covers,
/// set if any is; stretched, one near the pixel's start. A deeper source
/// takes the one its center falls on.
private func samples(_ value: Int16, _ origin: Int16, _ length: Int, _ sourceOrigin: Int16, _ sourceLength: Int,
                     _ isBitmap: Bool) -> ClosedRange<Int> {
    let offset = Int(value) - Int(origin)
    guard isBitmap, length != sourceLength else {
        let one = Int(scale(value, from: origin, length, to: sourceOrigin, sourceLength))
        return one ... one
    }
    // The source pixels a destination pixel is, in 16.16 fixed point.
    let step = (Int64(sourceLength) << 16) / Int64(length)
    let last = Int64(sourceLength - 1)
    let shrunk = step > 0x10000
    let start = (shrunk ? 0x8000 : max(0, step / 2 - 1)) + step * Int64(offset)
    let first = min(start >> 16, last)
    let end = shrunk ? max(first, min(((start + step) >> 16) - 1, last)) : first
    return Int(sourceOrigin) + Int(first) ... Int(sourceOrigin) + Int(end)
}

private extension PixelBuffer {

    /// The pixel at one row and column, or for a bitmap's several, 1 if any
    /// is set; nil if none is in the buffer.
    func value(rows: ClosedRange<Int>, columns: ClosedRange<Int>) -> UInt32? {
        var found: UInt32?
        for v in rows {
            for h in columns {
                if let value = value(at: Point(v: Int16(clamping: v), h: Int16(clamping: h))) {
                    found = (found ?? 0) | value
                }
            }
        }
        return found
    }

    /// Copies `rect`'s pixels, which lie inside this buffer, from another of
    /// the same format of 8 bits or more, or of the other direct format, as
    /// `destinationRect` shows `sourceRect`: a row at a time where the two are
    /// alike and as wide. A source pixel outside its buffer leaves the
    /// destination pixel.
    func copyRows(from source: PixelBuffer, in rect: Rect, sourceRect: Rect, destinationRect: Rect) {
        let size = format.depth / 8, sourceSize = source.format.depth / 8
        let left = Int(rect.left) - Int(bounds.left)
        // Each column's byte offset in a source row, or nil outside it.
        let columns: [Int?] = (rect.left ..< rect.right).map { h in
            let column = Int(scale(h, from: destinationRect.left, destinationRect.width, to: sourceRect.left, sourceRect.width))
                - Int(source.bounds.left)
            return column >= 0 && column < source.bounds.width ? column * sourceSize : nil
        }
        // Unscaled, the columns inside the source are one run.
        let isUnscaled = destinationRect.width == sourceRect.width
        let first = columns.firstIndex { $0 != nil }
        let run = isUnscaled ? first.map { start in (start, columns[start...].prefix { $0 != nil }.count) } : nil
        for v in rect.top ..< rect.bottom {
            let row = Int(scale(v, from: destinationRect.top, destinationRect.height, to: sourceRect.top, sourceRect.height))
                - Int(source.bounds.top)
            guard row >= 0, row < source.bounds.height else { continue }
            let from = source.baseAddress + row * source.rowBytes
            let to = baseAddress + (Int(v) - Int(bounds.top)) * rowBytes + left * size
            if source.format != format {
                convert(row: from, to: to, columns: columns)
            } else if isUnscaled {
                if let (start, count) = run { memcpy(to + start * size, from + columns[start]!, count * size) }
            } else {
                for (index, column) in columns.enumerated() {
                    if let column { memcpy(to + index * size, from + column, size) }
                }
            }
        }
    }

    /// Writes a row of one direct format from a row of the other, as their
    /// colors convert: five bits widen to eight by repeating, and eight
    /// narrow to five by their high bits.
    private func convert(row from: UnsafeMutableRawPointer, to: UnsafeMutableRawPointer, columns: [Int?]) {
        if format == .argb32 {
            let alpha = UInt32(alphaByte) << 24
            for (index, column) in columns.enumerated() {
                guard let column else { continue }
                let value = UInt32(UInt16(bigEndian: from.loadUnaligned(fromByteOffset: column, as: UInt16.self)))
                let five = (value & 0x7C00) << 9 | (value & 0x03E0) << 6 | (value & 0x001F) << 3
                to.storeBytes(of: (alpha | five | five >> 5 & 0x070707).bigEndian, toByteOffset: index * 4, as: UInt32.self)
            }
        } else {
            for (index, column) in columns.enumerated() {
                guard let column else { continue }
                let value = UInt32(bigEndian: from.loadUnaligned(fromByteOffset: column, as: UInt32.self))
                let five = value >> 9 & 0x7C00 | value >> 6 & 0x03E0 | value >> 3 & 0x001F
                to.storeBytes(of: UInt16(truncatingIfNeeded: five).bigEndian, toByteOffset: index * 2, as: UInt16.self)
            }
        }
    }

    /// A copy of the pixels in memory of its own.
    func duplicate() -> PixelBuffer {
        let copy = PixelBuffer(bounds: bounds, format: format, colorTable: colorTable, rowBytes: rowBytes)
        // Rows may be closer than a new buffer's.
        for row in 0 ..< max(0, bounds.height) {
            memcpy(copy.baseAddress + row * copy.rowBytes, baseAddress + row * rowBytes, min(rowBytes, copy.rowBytes))
        }
        return copy
    }
}
