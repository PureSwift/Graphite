// The Palette Manager's palettes, as records a program reads. There is no
// Window Manager, so a palette belongs to whatever port a program names as its
// window, and nothing changes a device's colors on its behalf. The records are
// as Mac OS 9.2.2 left them
// (ReferenceTests/Retro68/ColorManager-macos-9.2.2-ppc.txt).

import CQuickDraw
import GraphiteCore
import Graphite2D

private typealias CPalette = CQuickDraw.Palette
private typealias CColorInfo = CQuickDraw.ColorInfo
private typealias CPaletteHandle = UnsafeMutablePointer<UnsafeMutablePointer<CQuickDraw.Palette>?>

private enum Usage {
    static let tolerant: Int16 = 2
    static let animated: Int16 = 4
    static let explicit: Int16 = 8
}

private enum Palettes {
    /// The palettes the library made, which DisposePalette frees.
    nonisolated(unsafe) static var made: Set<UnsafeMutableRawPointer> = []
    /// Each window's palette.
    nonisolated(unsafe) static var windows: [UnsafeMutableRawPointer: CPaletteHandle] = [:]
}

private let infoOffset = MemoryLayout<CPalette>.offset(of: \.pmInfo)!

private func infos(_ palette: UnsafeMutablePointer<CPalette>) -> UnsafeMutableBufferPointer<CColorInfo> {
    let start = (UnsafeMutableRawPointer(palette) + infoOffset).assumingMemoryBound(to: CColorInfo.self)
    return UnsafeMutableBufferPointer(start: start, count: max(0, Int(palette.pointee.pmEntries)))
}

/// A record of `count` entries with another's header; entries past the other's
/// are black.
private func record(_ count: Int, like old: UnsafeMutablePointer<CPalette>?) -> UnsafeMutablePointer<CPalette> {
    let size = infoOffset + max(1, count) * MemoryLayout<CColorInfo>.stride
    let memory = UnsafeMutableRawPointer.allocate(byteCount: size, alignment: 8)
    memory.initializeMemory(as: UInt8.self, repeating: 0, count: size)
    if let old {
        let kept = infoOffset + min(count, infos(old).count) * MemoryLayout<CColorInfo>.stride
        memory.copyMemory(from: old, byteCount: kept)
    }
    let palette = memory.assumingMemoryBound(to: CPalette.self)
    palette.pointee.pmEntries = Int16(count)
    return palette
}

private func make(_ count: Int) -> CPaletteHandle {
    let handle = CPaletteHandle.allocate(capacity: 1)
    handle.initialize(to: record(count, like: nil))
    Palettes.made.insert(UnsafeMutableRawPointer(handle))
    return handle
}

/// Gives a palette's handle a record of `count` entries. A block the program
/// put there is its own to free.
private func resize(_ handle: CPaletteHandle, to count: Int) {
    guard let old = handle.pointee, Int(old.pointee.pmEntries) != count else { return }
    handle.pointee = record(count, like: old)
    if Palettes.made.contains(UnsafeMutableRawPointer(handle)) { UnsafeMutableRawPointer(old).deallocate() }
}

/// A palette's entry; nil, with QDError set, if there is no such one.
private func entry(_ handle: CPaletteHandle?, _ index: Int16) -> UnsafeMutablePointer<CColorInfo>? {
    guard let palette = handle?.pointee, index >= 0, Int(index) < infos(palette).count else {
        fail()
        return nil
    }
    succeed()
    return infos(palette).baseAddress! + Int(index)
}

/// The colors a table holds, in its order.
private func listed(_ table: CTabHandle?) -> [CQuickDraw.RGBColor] {
    guard let record = table?.pointee, record.pointee.ctSize >= 0 else { return [] }
    return (0 ... Int(record.pointee.ctSize)).map { entries(record)[$0].rgb }
}

private func palette(of window: WindowPtr?) -> CPaletteHandle? {
    window.flatMap { Palettes.windows[UnsafeMutableRawPointer($0)] }
}

// MARK: Palettes

@c @implementation
public func InitPalettes() {
    succeed()
}

@c @implementation
public func PMgrVersion() -> Int16 {
    succeed()
    return 0x0203
}

/// A table's colors are taken to 8 bits a component.
@c @implementation
public func NewPalette(_ p0: Int16, _ p1: CTabHandle?, _ p2: Int16, _ p3: Int16) -> UnsafeMutablePointer<UnsafeMutablePointer<CQuickDraw.Palette>?>? {
    let count = max(0, Int(p0))
    let handle = make(count)
    let colors = listed(p1)
    func rounded(_ component: UInt16) -> UInt16 { (component & 0xFF00) | (component >> 8) }
    for (index, info) in infos(handle.pointee!).enumerated() {
        var info = info
        if index < colors.count {
            let color = colors[index]
            info.ciRGB = CQuickDraw.RGBColor(red: rounded(color.red), green: rounded(color.green), blue: rounded(color.blue))
        }
        info.ciUsage = p2
        info.ciTolerance = p3
        infos(handle.pointee!)[index] = info
    }
    succeed()
    return handle
}

/// 'pltt' resources need a Resource Manager, which this library does not have.
@c @implementation
public func GetNewPalette(_ p0: Int16) -> UnsafeMutablePointer<UnsafeMutablePointer<CQuickDraw.Palette>?>? {
    succeed()
    return nil
}

@c @implementation
public func DisposePalette(_ p0: UnsafeMutablePointer<UnsafeMutablePointer<CQuickDraw.Palette>?>?) {
    guard let p0 else { return fail() }
    Palettes.windows = Palettes.windows.filter { $0.value != p0 }
    if Palettes.made.remove(UnsafeMutableRawPointer(p0)) != nil {
        if let block = p0.pointee { UnsafeMutableRawPointer(block).deallocate() }
        p0.deallocate()
    }
    succeed()
}

@c @implementation
public func ResizePalette(_ p0: UnsafeMutablePointer<UnsafeMutablePointer<CQuickDraw.Palette>?>?, _ p1: Int16) {
    guard let p0, p1 >= 0 else { return fail() }
    resize(p0, to: Int(p1))
    succeed()
}

@c @implementation
public func CopyPalette(_ src_palette: UnsafeMutablePointer<UnsafeMutablePointer<CQuickDraw.Palette>?>?,
                        _ dst_palette: UnsafeMutablePointer<UnsafeMutablePointer<CQuickDraw.Palette>?>?,
                        _ src_start: Int16, _ dst_start: Int16, _ n_entries: Int16) {
    guard let source = src_palette?.pointee, let dst_palette, dst_palette.pointee != nil, src_start >= 0, dst_start >= 0 else {
        return fail()
    }
    let from = infos(source)
    let count = max(0, min(Int(n_entries), from.count - Int(src_start)))
    let copied = Array(from.dropFirst(Int(src_start)).prefix(count))
    if Int(dst_start) + count > infos(dst_palette.pointee!).count { resize(dst_palette, to: Int(dst_start) + count) }
    for (index, info) in copied.enumerated() { infos(dst_palette.pointee!)[Int(dst_start) + index] = info }
    succeed()
}

@c @implementation
public func CTab2Palette(_ p0: CTabHandle?, _ p1: UnsafeMutablePointer<UnsafeMutablePointer<CQuickDraw.Palette>?>?, _ p2: Int16, _ p3: Int16) {
    guard p0?.pointee != nil, let p1, p1.pointee != nil else { return fail() }
    let colors = listed(p0)
    resize(p1, to: colors.count)
    for (index, color) in colors.enumerated() {
        infos(p1.pointee!)[index] = CColorInfo(ciRGB: color, ciUsage: p2, ciTolerance: p3, ciFlags: 0, ciPrivate: 0)
    }
    succeed()
}

/// A table too small for the palette's colors is given a larger block.
@c @implementation
public func Palette2CTab(_ p0: UnsafeMutablePointer<UnsafeMutablePointer<CQuickDraw.Palette>?>?, _ p1: CTabHandle?) {
    guard let palette = p0?.pointee, let p1, let old = p1.pointee else { return fail() }
    let colors = infos(palette).map(\.ciRGB)
    if colors.count > Int(old.pointee.ctSize) + 1 {
        p1.pointee = newTable(colors.map { Graphite2D.RGBColor($0) }, flags: 0, seed: ColorSeeds.next()).pointee
    }
    let table = p1.pointee!
    table.pointee.ctFlags = 0
    table.pointee.ctSize = Int16(colors.count - 1)
    table.pointee.ctSeed = .init(truncatingIfNeeded: ColorSeeds.next())
    for (index, color) in colors.enumerated() {
        entries(table)[index].value = Int16(index)
        entries(table)[index].rgb = color
    }
    succeed()
}

// MARK: Entries

@c @implementation
public func GetEntryColor(_ p0: UnsafeMutablePointer<UnsafeMutablePointer<CQuickDraw.Palette>?>?, _ p1: Int16,
                          _ p2: UnsafeMutablePointer<CQuickDraw.RGBColor>?) {
    guard let info = entry(p0, p1), let p2 else { return }
    p2.pointee = info.pointee.ciRGB
}

@c @implementation
public func SetEntryColor(_ p0: UnsafeMutablePointer<UnsafeMutablePointer<CQuickDraw.Palette>?>?, _ p1: Int16,
                          _ p2: UnsafeMutablePointer<CQuickDraw.RGBColor>?) {
    guard let info = entry(p0, p1), let p2 else { return }
    info.pointee.ciRGB = p2.pointee
}

@c @implementation
public func GetEntryUsage(_ p0: UnsafeMutablePointer<UnsafeMutablePointer<CQuickDraw.Palette>?>?, _ p1: Int16,
                          _ p2: UnsafeMutablePointer<Int16>?, _ p3: UnsafeMutablePointer<Int16>?) {
    guard let info = entry(p0, p1) else { return }
    p2?.pointee = info.pointee.ciUsage
    p3?.pointee = info.pointee.ciTolerance
}

@c @implementation
public func SetEntryUsage(_ p0: UnsafeMutablePointer<UnsafeMutablePointer<CQuickDraw.Palette>?>?, _ p1: Int16, _ p2: Int16, _ p3: Int16) {
    guard let info = entry(p0, p1) else { return }
    info.pointee.ciUsage = p2
    info.pointee.ciTolerance = p3
}

// MARK: Updates

@c @implementation
public func SetPaletteUpdates(_ p0: UnsafeMutablePointer<UnsafeMutablePointer<CQuickDraw.Palette>?>?, _ p1: Int16) {
    guard let palette = p0?.pointee else { return fail() }
    palette.pointee.pmPrivate = p1 & 3
    succeed()
}

@c @implementation
public func GetPaletteUpdates(_ p0: UnsafeMutablePointer<UnsafeMutablePointer<CQuickDraw.Palette>?>?) -> Int16 {
    guard let palette = p0?.pointee else {
        fail()
        return 0
    }
    succeed()
    return palette.pointee.pmPrivate
}

// MARK: Windows

@c @implementation
public func SetPalette(_ p0: WindowPtr?, _ p1: UnsafeMutablePointer<UnsafeMutablePointer<CQuickDraw.Palette>?>?, _ p2: QDBoolean) {
    guard let p0 else { return fail() }
    Palettes.windows[UnsafeMutableRawPointer(p0)] = p1
    succeed()
}

/// The top bits of `updates` say whether the window is told of changes.
@c @implementation
public func NSetPalette(_ p0: WindowPtr?, _ p1: UnsafeMutablePointer<UnsafeMutablePointer<CQuickDraw.Palette>?>?, _ updates: Int16) {
    guard let p0 else { return fail() }
    Palettes.windows[UnsafeMutableRawPointer(p0)] = p1
    p1?.pointee?.pointee.pmPrivate = Int16(UInt16(bitPattern: updates) >> 13 & 3)
    succeed()
}

@c @implementation
public func GetPalette(_ p0: WindowPtr?) -> UnsafeMutablePointer<UnsafeMutablePointer<CQuickDraw.Palette>?>? {
    succeed()
    return palette(of: p0)
}

/// There is no display whose colors a palette could take over.
@c @implementation
public func ActivatePalette(_ p0: WindowPtr?) {
    succeed()
}

// MARK: Drawing in palette colors

/// The current port's palette entry.
private func current(_ index: Int16) -> (PortRef, CColorInfo)? {
    guard let port = currentPort() else { return nil }
    let window = UnsafeMutableRawPointer(port.pointer)
    guard let info = entry(Palettes.windows[window], index) else { return nil }
    return (port, info.pointee)
}

/// The color as the port's pixels have it; an explicit entry is the pixel
/// value of its own number.
private func use(_ index: Int16, foreground: Bool) {
    guard let (port, info) = current(index) else { return }
    var color = info.ciRGB
    let isExplicit = info.ciUsage & Usage.explicit != 0 && info.ciUsage & Usage.tolerant == 0
    if port.isColor, let pixels = pixels(of: port) {
        let value = isExplicit ? UInt32(index) : pixels.value(for: Graphite2D.RGBColor(color))
        color = pixels.color(for: value).c
    }
    if foreground { RGBForeColor(&color) } else { RGBBackColor(&color) }
    if isExplicit, port.isColor {
        if foreground { port.fgColor = Int32(index) } else { port.bkColor = Int32(index) }
    }
}

@c @implementation
public func PmForeColor(_ p0: Int16) {
    use(p0, foreground: true)
}

@c @implementation
public func PmBackColor(_ p0: Int16) {
    use(p0, foreground: false)
}

@c @implementation
public func AnimateEntry(_ p0: WindowPtr?, _ p1: Int16, _ p2: UnsafeMutablePointer<CQuickDraw.RGBColor>?) {
    guard let info = entry(palette(of: p0), p1), let p2 else { return }
    if info.pointee.ciUsage & Usage.animated != 0 { info.pointee.ciRGB = p2.pointee }
}

/// The animated entries of a run take a table's colors.
@c @implementation
public func AnimatePalette(_ p0: WindowPtr?, _ p1: CTabHandle?, _ p2: Int16, _ p3: Int16, _ p4: Int16) {
    guard let record = palette(of: p0)?.pointee, p1?.pointee != nil, p2 >= 0, p3 >= 0 else { return fail() }
    let colors = listed(p1)
    let theirs = infos(record)
    for step in 0 ..< max(0, Int(p4)) {
        let from = Int(p2) + step, to = Int(p3) + step
        guard from < colors.count, to < theirs.count else { break }
        if theirs[to].ciUsage & Usage.animated != 0 { theirs[to].ciRGB = colors[from] }
    }
    succeed()
}

@c @implementation
public func Entry2Index(_ p0: Int16) -> Int32 {
    guard let (_, info) = current(p0) else { return 0 }
    var color = info.ciRGB
    return Color2Index(&color)
}
