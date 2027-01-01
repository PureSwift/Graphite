// Plotting icons as Icon Utilities does on Mac OS X 10.5.8 (PlotIconSuite,
// PlotIconID, PlotIconMethod, PlotIconHandle), and testing points, rectangles
// and regions against them.
//
// - The size: the one nearest the rectangle's longer side, the smaller on a
//   tie, that the icon has a 1-bit image or an 8-bit mask of; else the next.
// - The depth: 32-bit, else 8-bit, 4-bit, then the 1-bit image. The mask: the
//   size's 8-bit mask, else the 1-bit one.
// - Scaling: nearest neighbor, each destination pixel from the source pixel
//   under its center (a center on a boundary takes the pixel before).
// - With no alignment the icon is stretched over the rectangle. With one, it
//   is scaled to a square of the rectangle's longer side, and its mask's
//   bounds (not the square) are aligned in the rectangle.
// - Hit testing and regions stretch the mask over the rectangle whatever the
//   alignment.
// - Transforms, in 16 bits a channel: a label multiplies by the label's tint
//   (white goes halfway to it); disabled goes halfway to white (1-bit black
//   to 0x8080); selected halves the brightest channel and quarters the
//   others; offline draws a dither of black on every fourth pixel; open
//   fills the mask with 0xCCCCFF, outlines it in black and dithers it.

import GraphiteCore

/// IconAlignmentType.
public struct IconAlignment: RawRepresentable, Hashable, Sendable {

    public var rawValue: Int16

    public init(rawValue: Int16) {
        self.rawValue = rawValue
    }

    public static var none: IconAlignment { IconAlignment(rawValue: 0) }
    public static var verticalCenter: IconAlignment { IconAlignment(rawValue: 1) }
    public static var top: IconAlignment { IconAlignment(rawValue: 2) }
    public static var bottom: IconAlignment { IconAlignment(rawValue: 3) }
    public static var horizontalCenter: IconAlignment { IconAlignment(rawValue: 4) }
    public static var absoluteCenter: IconAlignment { IconAlignment(rawValue: 5) }
    public static var left: IconAlignment { IconAlignment(rawValue: 8) }
    public static var right: IconAlignment { IconAlignment(rawValue: 12) }

    /// 0 none, 1 center, 2 top, 3 bottom.
    var vertical: Int16 { rawValue & 3 }

    /// 0 none, 4 center, 8 left, 12 right.
    var horizontal: Int16 { rawValue & 12 }
}

/// IconTransformType.
public struct IconTransform: RawRepresentable, Hashable, Sendable {

    public var rawValue: Int16

    public init(rawValue: Int16) {
        self.rawValue = rawValue
    }

    public static var none: IconTransform { IconTransform(rawValue: 0) }
    public static var disabled: IconTransform { IconTransform(rawValue: 1) }
    public static var offline: IconTransform { IconTransform(rawValue: 2) }
    public static var open: IconTransform { IconTransform(rawValue: 3) }
    public static var selected: IconTransform { IconTransform(rawValue: 0x4000) }

    public static func label(_ number: Int16) -> IconTransform {
        IconTransform(rawValue: (number & 7) << 8)
    }

    /// 0 none, 1 disabled, 2 offline, 3 open.
    var state: Int16 { rawValue & 0xFF }

    var label: Int16 { rawValue >> 8 & 7 }

    var isSelected: Bool { rawValue & 0x4000 != 0 }
}

/// An icon placed for a plot: its pixels, ARGB with the mask as alpha, and
/// where they go.
public struct IconPlot {

    /// Where the image goes in the port.
    public var bounds: Rect

    public var image: PixelBuffer

    /// A plot of pixels, ARGB with the mask as alpha, at a place in a port.
    public init(bounds: Rect, image: PixelBuffer) {
        self.bounds = bounds
        self.image = image
    }
}

/// Plotting and hit testing icons whose members come from `data`: a
/// suite's, a family's, or a program's IconGetter. Members are asked for
/// in the order 10.5.8 asks an IconGetter.
public enum IconDrawing {

    public typealias Data = (FourCharCode) -> [UInt8]?

    /// One size of an icon, read.
    struct Image {
        var size: Int
        /// 0 to 255 for each pixel.
        var alpha: [UInt8]
        /// RGB for each pixel, nil when only the mask was asked for.
        var colors: [UInt32]?
        var isOneBit: Bool
    }

    /// The sizes to try for a rectangle, best first.
    static func sizes(for width: Int, _ height: Int) -> [Int] {
        let longer = max(width, height)
        return [16, 32, 48, 128].sorted { (abs($0 - longer), $0) < (abs($1 - longer), $1) }
    }

    static func entry(_ size: Int) -> (size: Int, bitmap: FourCharCode, indexed4: FourCharCode, indexed8: FourCharCode, rgb: FourCharCode, mask8: FourCharCode) {
        IconKind.sizes.first { $0.size == size }!
    }

    /// The masks asked for after a size's 1-bit image: its own 8-bit mask,
    /// then the other sizes' in the order large, huge, small.
    static func maskOrder(_ size: Int) -> [FourCharCode] {
        let own = entry(size).mask8
        return [own] + (["l8mk", "h8mk", "s8mk"] as [FourCharCode]).filter { $0 != own }
    }

    /// Reads the best size of an icon for a rectangle, its colors too if
    /// `colors`.
    static func image(for width: Int, _ height: Int, colors: Bool, data: Data) -> Image? {
        for size in sizes(for: width, height) {
            let names = entry(size)
            let bitmap = data(names.bitmap).flatMap { IconFamily.bits($0, size: size, offset: size * size / 8) != nil ? $0 : nil }
            var masks: [FourCharCode: [UInt8]] = [:]
            for type in maskOrder(size) where size != 128 || type == names.mask8 {
                if let mask = data(type) { masks[type] = mask }
            }
            let mask8 = masks[names.mask8].flatMap { $0.count >= size * size ? Array($0.prefix(size * size)) : nil }
            guard bitmap != nil || mask8 != nil else { continue }
            let alpha = mask8 ?? IconFamily.bits(bitmap!, size: size, offset: size * size / 8)!.map { $0 ? 0xFF : 0 }
            guard colors else { return Image(size: size, alpha: alpha, colors: nil, isOneBit: false) }
            if let rgb = data(names.rgb).flatMap({ IconFamily.unpackRGB($0, size: size, isThumbnail: size == 128) }) {
                return Image(size: size, alpha: alpha, colors: rgb, isOneBit: false)
            }
            if let indexed = data(names.indexed8).flatMap({ IconFamily.indexed($0, size: size, depth: 8) })
                ?? data(names.indexed4).flatMap({ IconFamily.indexed($0, size: size, depth: 4) }) {
                return Image(size: size, alpha: alpha, colors: indexed, isOneBit: false)
            }
            guard let bitmap else { return Image(size: size, alpha: alpha, colors: [UInt32](repeating: 0, count: size * size), isOneBit: false) }
            let bits = IconFamily.bits(bitmap, size: size, offset: 0)!
            return Image(size: size, alpha: alpha, colors: bits.map { $0 ? 0x000000 : 0xFFFFFF }, isOneBit: true)
        }
        return nil
    }

    /// The source pixel under a destination pixel's center.
    static func source(_ destination: Int, size: Int, over length: Int) -> Int {
        ((2 * destination + 1) * size - 1) / (2 * length)
    }

    /// The source pixels a destination pixel shows. Enlarging, the one
    /// under its center; shrinking, every source pixel whose center rounds
    /// into it, so that one-pixel lines survive as 10.5.8 keeps them.
    static func sources(size: Int, over length: Int) -> [[Int]] {
        guard length < size else { return (0 ..< length).map { [source($0, size: size, over: length)] } }
        var groups = [[Int]](repeating: [], count: length)
        for pixel in 0 ..< size { groups[(2 * pixel + 1) * length / (2 * size)].append(pixel) }
        return groups
    }

    /// The pixel a group of source pixels shrinks to: the most opaque, and of
    /// those the darkest, so black lines win. (The capture has no group of
    /// two colors other than black to tell more.)
    static func pick(_ image: Image, _ indices: [Int]) -> Int {
        guard indices.count > 1 else { return indices[0] }
        func darkness(_ index: Int) -> (UInt8, Int) {
            let color = image.colors?[index] ?? 0
            return (image.alpha[index], -Int(color >> 16 & 0xFF) - Int(color >> 8 & 0xFF) - Int(color & 0xFF))
        }
        return indices.max { darkness($0) < darkness($1) }!
    }

    /// For each destination pixel, row by row, the source pixel it shows.
    static func samples(_ image: Image, columns: Int, rows: Int) -> [Int] {
        let size = image.size
        let sourceColumns = sources(size: size, over: columns), sourceRows = sources(size: size, over: rows)
        var samples = [Int]()
        samples.reserveCapacity(columns * rows)
        for y in 0 ..< rows {
            for x in 0 ..< columns {
                samples.append(pick(image, sourceRows[y].flatMap { row in sourceColumns[x].map { row * size + $0 } }))
            }
        }
        return samples
    }

    // MARK: Plotting

    /// PlotIconSuite and its kin: the icon's pixels for a rectangle, nil if
    /// it has none for any size. `label` is the suite's, used when the
    /// transform has none.
    public static func plot(in rect: Rect, alignment: IconAlignment = .none, transform: IconTransform = .none,
                            label: Int16 = 0, data: Data) -> IconPlot? {
        let width = Int(rect.width), height = Int(rect.height)
        guard width > 0, height > 0, let image = image(for: width, height, colors: true, data: data) else { return nil }
        return place(image, in: rect, alignment: alignment, transform: transform, label: label)
    }

    /// PlotIconHandle's 'ICON' and PlotIcon: a 32 by 32 1-bit image with no
    /// mask of its own. PlotIconHandle masks it as CalcMask would, all it
    /// encloses; PlotIcon (`isOpaque`) shows all of it.
    public static func plot(icon bytes: [UInt8], in rect: Rect, alignment: IconAlignment = .none,
                            transform: IconTransform = .none, isOpaque: Bool = false) -> IconPlot? {
        let width = Int(rect.width), height = Int(rect.height)
        guard width > 0, height > 0, let bits = IconFamily.bits(bytes, size: 32, offset: 0) else { return nil }
        let alpha: [UInt8]
        if isOpaque {
            alpha = [UInt8](repeating: 0xFF, count: 1024)
        } else {
            let mask = FillMask.enclosed(width: 32, height: 32) { bits[$1 * 32 + $0] }
            alpha = mask.bits.map { $0 ? 0xFF : 0 }
        }
        let image = Image(size: 32, alpha: alpha, colors: bits.map { $0 ? 0x000000 : 0xFFFFFF }, isOneBit: true)
        return place(image, in: rect, alignment: alignment, transform: transform, label: 0)
    }

    /// Where an image goes for a rectangle: stretched over it, then, if
    /// aligned, moved so its mask's bounds take the alignment in it. The
    /// source pixel for each destination pixel, and the top left corner.
    static func layout(_ image: Image, in rect: Rect, alignment: IconAlignment) -> (samples: [Int], left: Int, top: Int) {
        let columns = Int(rect.width), rows = Int(rect.height)
        let samples = samples(image, columns: columns, rows: rows)
        var left = Int(rect.left), top = Int(rect.top)
        guard alignment.vertical != 0 || alignment.horizontal != 0 else { return (samples, left, top) }
        var minX = columns, maxX = -1, minY = rows, maxY = -1
        for y in 0 ..< rows {
            for x in 0 ..< columns where image.alpha[samples[y * columns + x]] != 0 {
                minX = min(minX, x); maxX = max(maxX, x); minY = min(minY, y); maxY = max(maxY, y)
            }
        }
        guard maxX >= 0 else { return (samples, left, top) }
        let maskWidth = maxX - minX + 1, maskHeight = maxY - minY + 1
        switch alignment.horizontal {
        case 4: left = Int(rect.left) + (columns - maskWidth) >> 1 - minX
        case 8: left = Int(rect.left) - minX
        case 12: left = Int(rect.right) - maskWidth - minX
        default: break
        }
        switch alignment.vertical {
        case 1: top = Int(rect.top) + (rows - maskHeight) >> 1 - minY
        case 2: top = Int(rect.top) - minY
        case 3: top = Int(rect.bottom) - maskHeight - minY
        default: break
        }
        return (samples, left, top)
    }

    static func place(_ image: Image, in rect: Rect, alignment: IconAlignment, transform: IconTransform, label: Int16) -> IconPlot {
        let columns = Int(rect.width), rows = Int(rect.height)
        let (samples, left, top) = layout(image, in: rect, alignment: alignment)

        let bounds = Rect(top: Int16(clamping: top), left: Int16(clamping: left),
                          bottom: Int16(clamping: top + rows), right: Int16(clamping: left + columns))
        let buffer = PixelBuffer(bounds: bounds, format: .argb32)
        let state = transform.state
        let tint = IconLabel.tints[Int(transform.label != 0 ? transform.label : label & 7)]
        var inside = [Bool](repeating: false, count: columns * rows)
        for y in 0 ..< rows {
            for x in 0 ..< columns {
                let index = samples[y * columns + x]
                let alpha = image.alpha[index]
                guard alpha != 0 else { continue }
                inside[y * columns + x] = true
                let color = image.colors?[index] ?? 0
                var channels = [color >> 16 & 0xFF, color >> 8 & 0xFF, color & 0xFF].map { $0 * 0x101 }
                if state == 3 {
                    channels = [0xCCCC, 0xCCCC, 0xFFFF]
                } else {
                    if tint.0 != 0xFFFF || tint.1 != 0xFFFF || tint.2 != 0xFFFF {
                        let tints = [tint.0, tint.1, tint.2]
                        let isWhite = channels.allSatisfy { $0 == 0xFFFF }
                        channels = (0 ..< 3).map { isWhite ? (0xFFFF + tints[$0]) / 2 : channels[$0] * tints[$0] / 0xFFFF }
                    }
                    if state == 1 {
                        channels = channels.map { image.isOneBit && $0 == 0 ? 0x8080 : ($0 + 0xFFFF) / 2 }
                    }
                }
                if transform.isSelected {
                    let brightest = channels.max()!
                    channels = channels.map { $0 == brightest ? $0 / 2 : $0 / 4 }
                }
                let value = UInt32(alpha) << 24 | (channels[0] >> 8) << 16 | (channels[1] >> 8) << 8 | channels[2] >> 8
                buffer.setValue(value, column: x, row: y)
            }
        }
        if state == 2 || state == 3 {
            for y in 0 ..< rows {
                for x in 0 ..< columns where inside[y * columns + x] {
                    let edge = state == 3 && [(x - 1, y), (x + 1, y), (x, y - 1), (x, y + 1)].contains { column, row in
                        column < 0 || row < 0 || column >= columns || row >= rows || !inside[row * columns + column]
                    }
                    // The dither runs from the rectangle's corner.
                    let px = x + left - Int(rect.left), py = y + top - Int(rect.top)
                    let dither = (py & 1 == 0 ? px & 3 == 0 : px & 3 == 2)
                    if edge || dither {
                        buffer.setValue(buffer.value(column: x, row: y) & 0xFF00_0000, column: x, row: y)
                    }
                }
            }
        }
        return IconPlot(bounds: bounds, image: buffer)
    }

    // MARK: Hit testing

    /// The mask laid out for a rectangle, as a region; nil if the icon has
    /// none.
    static func maskRegion(_ rect: Rect, alignment: IconAlignment, data: Data) -> Region? {
        let width = Int(rect.width), height = Int(rect.height)
        guard width > 0, height > 0, let image = image(for: width, height, colors: false, data: data) else { return nil }
        let (samples, left, top) = layout(image, in: rect, alignment: alignment)
        let origin = Rect(top: Int16(clamping: top), left: Int16(clamping: left), bottom: Int16(clamping: top + height), right: Int16(clamping: left + width))
        return region(of: samples.map { image.alpha[$0] != 0 }, width: width, at: origin)
    }

    /// PtInIconSuite: whether the point is on the icon's mask.
    public static func contains(_ point: Point, iconRect rect: Rect, alignment: IconAlignment = .none, data: Data) -> Bool {
        maskRegion(rect, alignment: alignment, data: data)?.contains(point) ?? false
    }

    /// RectInIconSuite: whether any of the rectangle is on the mask.
    public static func intersects(_ test: Rect, iconRect rect: Rect, alignment: IconAlignment = .none, data: Data) -> Bool {
        guard let region = maskRegion(rect, alignment: alignment, data: data) else { return false }
        return !region.intersection(Region(rect: test)).isEmpty
    }

    /// IconSuiteToRgn: the mask as a region, nil if the icon has none.
    public static func region(iconRect rect: Rect, alignment: IconAlignment = .none, data: Data) -> Region? {
        maskRegion(rect, alignment: alignment, data: data)
    }

    /// Composites a plot's pixel over what is under it, as 10.5.8 blends an
    /// icon's 8-bit mask: (c * a + b * (256 - a)) >> 8 each channel.
    public static func blend(_ value: UInt32, over back: UInt32) -> UInt32 {
        let alpha = value >> 24
        guard alpha != 0xFF else { return value & 0xFF_FFFF }
        guard alpha != 0 else { return back & 0xFF_FFFF }
        var out: UInt32 = 0
        for shift: UInt32 in [16, 8, 0] {
            out |= (((value >> shift & 0xFF) * alpha + (back >> shift & 0xFF) * (256 - alpha)) >> 8) << shift
        }
        return out
    }

    /// A region of the pixels set in a mask laid over a rectangle.
    public static func region(of mask: [Bool], width: Int, at rect: Rect) -> Region {
        var region = Region()
        guard width > 0 else { return region }
        for row in 0 ..< mask.count / width {
            var column = 0
            while column < width {
                guard mask[row * width + column] else { column += 1; continue }
                let start = column
                while column < width, mask[row * width + column] { column += 1 }
                let top = rect.top + Int16(row), left = rect.left + Int16(start)
                region = region.union(Region(rect: Rect(top: top, left: left, bottom: top + 1, right: rect.left + Int16(column))))
            }
        }
        return region
    }
}
