// SeedFill, CalcMask, their color forms, CopyDeepMask and the mask table.

import CQuickDraw
import GraphiteCore
import Graphite2D

/// Rows of 16-bit words, big-endian in memory as a bitmap's are.
private struct WordRows {
    let base: UnsafeMutableRawPointer
    let rowBytes: Int

    func isSet(_ column: Int, _ row: Int) -> Bool {
        base.load(fromByteOffset: row * rowBytes + column / 8, as: UInt8.self) & (0x80 >> (column % 8)) != 0
    }

    func write(_ mask: FillMask) {
        for row in 0 ..< mask.height {
            for byte in 0 ..< mask.width / 8 {
                var value: UInt8 = 0
                for bit in 0 ..< 8 where mask[byte * 8 + bit, row] { value |= 0x80 >> bit }
                base.storeBytes(of: value, toByteOffset: row * rowBytes + byte, as: UInt8.self)
            }
        }
    }
}

@c @implementation
public func SeedFill(_ srcp: UnsafeMutablePointer<CChar>?, _ dstp: UnsafeMutablePointer<CChar>?, _ srcr: Int16, _ dstr: Int16,
                     _ height: Int16, _ width: Int16, _ seedh: Int16, _ seedv: Int16) {
    guard let srcp, let dstp, height > 0, width > 0 else { return fail() }
    let source = WordRows(base: UnsafeMutableRawPointer(srcp), rowBytes: Int(srcr))
    let columns = Int(width) * 16
    let mask = FillMask.seeded(width: columns, height: Int(height), column: Int(seedh), row: Int(seedv), isBoundary: source.isSet)
    WordRows(base: UnsafeMutableRawPointer(dstp), rowBytes: Int(dstr)).write(mask)
    succeed()
}

@c @implementation
public func CalcMask(_ srcp: UnsafeMutablePointer<CChar>?, _ dstp: UnsafeMutablePointer<CChar>?, _ srcr: Int16, _ dstr: Int16,
                     _ height: Int16, _ width: Int16) {
    guard let srcp, let dstp, height > 0, width > 0 else { return fail() }
    let source = WordRows(base: UnsafeMutableRawPointer(srcp), rowBytes: Int(srcr))
    let mask = FillMask.enclosed(width: Int(width) * 16, height: Int(height), isBoundary: source.isSet)
    WordRows(base: UnsafeMutableRawPointer(dstp), rowBytes: Int(dstr)).write(mask)
    succeed()
}

/// The source rectangle's pixels, and the bitmap the mask goes to.
private func colorFill(_ source: UnsafeMutablePointer<CQuickDraw.BitMap>?, _ destination: UnsafeMutablePointer<CQuickDraw.BitMap>?,
                       _ sourceRect: UnsafePointer<CRect>?, _ destinationRect: UnsafePointer<CRect>?,
                       _ fill: (PixelBuffer, GraphiteCore.Rect) -> FillMask?) {
    guard let source, let destination, let sourceRect, let destinationRect, let from = pixels(of: source),
          let to = pixels(of: destination), to.format.depth == 1 else { return fail() }
    let area = GraphiteCore.Rect(sourceRect.pointee), target = GraphiteCore.Rect(destinationRect.pointee)
    guard area.width == target.width, area.height == target.height, !area.isEmpty, let mask = fill(from, area) else { return fail() }
    // The mask starts at a 16-pixel word of the destination's rows, as Mac OS
    // 9.2.2 wrote it.
    let left = to.bounds.left &+ (target.left &- to.bounds.left) & ~15
    for row in 0 ..< mask.height {
        for column in 0 ..< mask.width {
            to.setValue(mask[column, row] ? 1 : 0,
                        at: GraphiteCore.Point(v: target.top &+ Int16(row), h: left &+ Int16(column)))
        }
    }
    succeed()
}

private func value(_ pixels: PixelBuffer, _ area: GraphiteCore.Rect, _ column: Int, _ row: Int) -> UInt32? {
    pixels.value(at: GraphiteCore.Point(v: area.top &+ Int16(row), h: area.left &+ Int16(column)))
}

/// A mask of the pixels of the seed pixel's color that touch the seed. A
/// program's own matching procedure is not called.
@c @implementation
public func SeedCFill(_ srcbp: UnsafeMutablePointer<CQuickDraw.BitMap>?, _ dstbp: UnsafeMutablePointer<CQuickDraw.BitMap>?,
                      _ srcrp: UnsafePointer<CQuickDraw.Rect>?, _ dstrp: UnsafePointer<CQuickDraw.Rect>?, _ seedh: Int16, _ seedv: Int16,
                      _ matchprocp: (@convention(c) () -> Int)?, _ matchdata: Int32) {
    guard matchprocp == nil else { return fail() }
    colorFill(srcbp, dstbp, srcrp, dstrp) { pixels, area in
        let column = Int(seedh) - Int(area.left), row = Int(seedv) - Int(area.top)
        guard let seed = value(pixels, area, column, row) else { return nil }
        return FillMask.seeded(width: area.width, height: area.height, column: column, row: row) {
            value(pixels, area, $0, $1) != seed
        }
    }
}

/// A mask of what pixels of one color outline, the outline included. In a
/// bitmap the outline is the black pixels whatever the color, as CalcMask's is
/// and as Mac OS 9.2.2 had it.
@c @implementation
public func CalcCMask(_ srcbp: UnsafeMutablePointer<CQuickDraw.BitMap>?, _ dstbp: UnsafeMutablePointer<CQuickDraw.BitMap>?,
                      _ srcrp: UnsafePointer<CQuickDraw.Rect>?, _ dstrp: UnsafePointer<CQuickDraw.Rect>?,
                      _ seedrgbp: UnsafeMutablePointer<CQuickDraw.RGBColor>?, _ matchprocp: (@convention(c) () -> Int)?, _ matchdata: Int32) {
    guard matchprocp == nil, let seedrgbp else { return fail() }
    let color = Graphite2D.RGBColor(seedrgbp.pointee)
    colorFill(srcbp, dstbp, srcrp, dstrp) { pixels, area in
        let outline = pixels.format.depth == 1 ? 1 : pixels.value(for: color)
        return FillMask.enclosed(width: area.width, height: area.height) { value(pixels, area, $0, $1) == outline }
    }
}

@c @implementation
public func CopyDeepMask(_ srcBits: UnsafeMutablePointer<CQuickDraw.BitMap>?, _ maskBits: UnsafeMutablePointer<CQuickDraw.BitMap>?,
                         _ dstBits: UnsafeMutablePointer<CQuickDraw.BitMap>?, _ srcRect: UnsafePointer<CQuickDraw.Rect>?,
                         _ maskRect: UnsafePointer<CQuickDraw.Rect>?, _ dstRect: UnsafePointer<CQuickDraw.Rect>?, _ mode: Int16,
                         _ maskRgn: RgnHandle?) {
    guard let srcBits, let maskBits, let dstBits, let srcRect, let maskRect, let dstRect,
          let source = pixels(of: srcBits), let mask = pixels(of: maskBits) else { return fail() }
    var region: Graphite2D.Region?
    if let maskRgn {
        guard let loaded = RegionStorage.load(maskRgn) else { return fail() }
        region = loaded
    }
    guard let port = copyDestination(dstBits) else { return }
    port.copyDeepMask(from: source, mask: mask, sourceRect: GraphiteCore.Rect(srcRect.pointee),
                      maskRect: GraphiteCore.Rect(maskRect.pointee), destinationRect: GraphiteCore.Rect(dstRect.pointee),
                      mode: TransferMode(rawValue: mode), maskRegion: region)
    succeed()
}

private enum MaskTable {
    /// For each of 16 bits: the bits left of it, the bits from it on, and
    /// itself.
    nonisolated(unsafe) static let words: UnsafeMutablePointer<Int16> = {
        let words = UnsafeMutablePointer<Int16>.allocate(capacity: 48)
        for bit in 0 ..< 16 {
            words[bit] = Int16(bitPattern: bit == 0 ? 0 : ~(0xFFFF >> bit))
            words[16 + bit] = Int16(bitPattern: 0xFFFF >> bit)
            words[32 + bit] = Int16(bitPattern: 0x8000 >> bit)
        }
        return words
    }()
}

@c @implementation
public func GetMaskTable() -> UnsafeMutablePointer<Int16>? {
    succeed()
    return MaskTable.words
}
