// A graphics world and the screen's device as a C program sees them: a color
// port, its pixel map and color table, and a device, all the library's own.
// The program reads their fields; the handles are not Memory Manager handles,
// and the pixels never move or purge. What they hold is what Mac OS 9.2.2 gave
// (ReferenceTests/Retro68/GWorld-macos-9.2.2-ppc.txt).

import CQuickDraw
import GraphiteCore
import Graphite2D

typealias CPixMap = CQuickDraw.PixMap
typealias CColorTable = CQuickDraw.ColorTable
typealias CColorSpec = CQuickDraw.ColorSpec
typealias CRGBColor = CQuickDraw.RGBColor
typealias CGDevice = CQuickDraw.GDevice
typealias CPixPat = CQuickDraw.PixPat

extension Graphite2D.RGBColor {
    init(_ color: CRGBColor) { self.init(red: color.red, green: color.green, blue: color.blue) }
    var c: CRGBColor { CRGBColor(red: red, green: green, blue: blue) }
}

/// A handle: a master pointer and what it points to.
private func newHandle<T>(_ value: T) -> UnsafeMutablePointer<UnsafeMutablePointer<T>?> {
    let block = UnsafeMutablePointer<T>.allocate(capacity: 1)
    block.initialize(to: value)
    let handle = UnsafeMutablePointer<UnsafeMutablePointer<T>?>.allocate(capacity: 1)
    handle.initialize(to: block)
    return handle
}

private func dispose<T>(_ handle: UnsafeMutablePointer<UnsafeMutablePointer<T>?>) {
    if let block = handle.pointee { UnsafeMutableRawPointer(block).deallocate() }
    handle.deallocate()
}

// MARK: Color tables

/// Where a ColorTable's entries start: ctSeed, ctFlags and ctSize come first.
private let entriesOffset = 8

private func entries(_ table: UnsafeMutablePointer<CColorTable>) -> UnsafeMutablePointer<CColorSpec> {
    (UnsafeMutableRawPointer(table) + entriesOffset).assumingMemoryBound(to: CColorSpec.self)
}

/// A table of the colors, with the flags and seed given.
private func newTable(_ colors: [Graphite2D.RGBColor], flags: UInt16, seed: Int32) -> CTabHandle {
    let size = entriesOffset + max(1, colors.count) * MemoryLayout<CColorSpec>.stride
    let memory = UnsafeMutableRawPointer.allocate(byteCount: size, alignment: 8)
    memory.initializeMemory(as: UInt8.self, repeating: 0, count: size)
    let table = memory.assumingMemoryBound(to: CColorTable.self)
    table.pointee.ctSeed = .init(truncatingIfNeeded: seed)
    table.pointee.ctFlags = flags
    table.pointee.ctSize = Int16(max(0, colors.count - 1))
    for (index, color) in colors.enumerated() { entries(table)[index] = CColorSpec(value: 0, rgb: color.c) }
    let handle = CTabHandle.allocate(capacity: 1)
    handle.initialize(to: table)
    return handle
}

/// The colors of a table, by pixel value.
private func colors(of handle: CTabHandle?) -> [Graphite2D.RGBColor]? {
    guard let table = handle?.pointee else { return nil }
    let count = Int(table.pointee.ctSize) + 1
    guard count > 0, count <= 256 else { return nil }
    // A device table's entries are in order, whatever their values say.
    let isDevice = table.pointee.ctFlags & 0x8000 != 0
    var colors = [Graphite2D.RGBColor](repeating: .black, count: count)
    for index in 0 ..< count {
        let entry = entries(table)[index]
        let slot = isDevice ? index : Int(entry.value)
        if slot >= 0, slot < count { colors[slot] = Graphite2D.RGBColor(entry.rgb) }
    }
    return colors
}

// MARK: Pixel maps

/// The pixels a pixel map describes; nil if it has none.
func pixels(ofMap map: UnsafePointer<CPixMap>) -> PixelBuffer? {
    let bounds = GraphiteCore.Rect(map.pointee.bounds)
    let rowBytes = Int(UInt16(bitPattern: map.pointee.rowBytes) & 0x3FFF)
    let depth = Int(map.pointee.pixelSize)
    guard let base = map.pointee.baseAddr, let format = PixelFormat(depth: depth), !bounds.isEmpty,
          rowBytes >= (bounds.width * depth + 7) / 8 else { return nil }
    let table = format.isIndexed ? colors(of: map.pointee.pmTable).map { Graphite2D.ColorTable(colors: $0) } : nil
    let buffer = PixelBuffer(wrapping: UnsafeMutableRawPointer(base), rowBytes: rowBytes, bounds: bounds,
                             format: format, colorTable: table)
    buffer.alphaByte = 0
    return buffer
}

/// The bytes a row of a world's pixels takes: its pixels in longs, one long
/// more, in sixteens.
private func rowBytes(width: Int, depth: Int) -> Int {
    ((width * depth + 31) / 32 * 4 + 4 + 15) / 16 * 16
}

/// A pixel map and the memory and table that go with it.
struct MapStorage {

    let map: PixMapHandle
    let memory: UnsafeMutableRawPointer
    let table: CTabHandle

    /// White indexed pixels or black direct ones, in a map as NewGWorld
    /// makes it.
    init?(bounds: CRect, depth: Int, colorTable: CTabHandle?) {
        let rect = GraphiteCore.Rect(bounds)
        let row = rowBytes(width: rect.width, depth: depth)
        // rowBytes shares its word with the flags.
        guard row < 0x4000 else { return nil }
        let size = row * rect.height
        memory = UnsafeMutableRawPointer.allocate(byteCount: size, alignment: 16)
        memory.initializeMemory(as: UInt8.self, repeating: 0, count: size)
        if depth <= 8 {
            let standard = Graphite2D.ColorTable.standard(depth: depth)?.colors ?? []
            let theirs = colors(of: colorTable)
            table = newTable(theirs ?? standard, flags: 0x8000, seed: theirs == nil ? Int32(depth) : 1024)
        } else {
            table = newTable([.black], flags: 0, seed: 0)
            table.pointee!.pointee.ctSize = 0
        }
        var record = CPixMap()
        record.baseAddr = memory.assumingMemoryBound(to: CChar.self)
        record.rowBytes = Int16(bitPattern: UInt16(row) | 0x8000)
        record.bounds = bounds
        record.pmVersion = 2
        record.hRes = 72 << 16
        record.vRes = 72 << 16
        record.pixelType = depth <= 8 ? 0 : 16
        record.pixelSize = Int16(depth)
        record.cmpCount = depth <= 8 ? 1 : 3
        record.cmpSize = Int16(depth <= 8 ? depth : depth == 16 ? 5 : 8)
        record.pmTable = table
        map = newHandle(record)
    }

    func free() {
        dispose(map)
        dispose(table)
        memory.deallocate()
    }
}

// MARK: Devices

private func newDevice(map: PixMapHandle, type: Int16, flags: UInt16, rect: CRect, mode: Int32) -> GDHandle {
    var record = CGDevice()
    record.gdType = type
    record.gdFlags = Int16(bitPattern: flags)
    record.gdPMap = map
    record.gdRect = rect
    record.gdMode = .init(truncatingIfNeeded: mode)
    return newHandle(record)
}

/// A world's device: its pixel map is another, over the same pixels.
private func newDevice(for storage: MapStorage) -> GDHandle {
    let record = storage.map.pointee!.pointee
    return newDevice(map: newHandle(record), type: record.pixelSize <= 8 ? 0 : 2,
                     flags: record.pixelSize == 1 ? 0x4000 : 0x4001, rect: record.bounds, mode: -1)
}

private func disposeDevice(_ handle: GDHandle) {
    if let map = handle.pointee?.pointee.gdPMap { dispose(map) }
    dispose(handle)
}

enum Devices {

    /// The screen's: 1 bit, over the memory qd.screenBits points at.
    nonisolated(unsafe) static let main: GDHandle = {
        var record = CPixMap()
        record.baseAddr = Screen.pixels
        record.rowBytes = Int16(bitPattern: UInt16(Screen.rowBytes) | 0x8000)
        record.bounds = Screen.bounds
        record.pmVersion = 2
        record.hRes = 72 << 16
        record.vRes = 72 << 16
        record.pixelSize = 1
        record.cmpCount = 1
        record.cmpSize = 1
        record.pmTable = newTable([.white, .black], flags: 0x8000, seed: 1)
        // screenDevice, mainScreen and screenActive.
        return newDevice(map: newHandle(record), type: 0, flags: 0xA800, rect: Screen.bounds, mode: 128)
    }()

    nonisolated(unsafe) private static var chosen: GDHandle?

    /// SetGDevice's and SetGWorld's.
    static var current: GDHandle {
        get { chosen ?? main }
        set { chosen = newValue }
    }

    static func depth(of device: GDHandle) -> Int {
        Int(device.pointee?.pointee.gdPMap?.pointee?.pointee.pixelSize ?? 1)
    }
}

// MARK: Worlds

final class World {

    let port: CGrafPtr
    var storage: MapStorage
    /// The device a program gave with noNewDevice; otherwise the world's own,
    /// which is disposed with it.
    var device: GDHandle
    let ownsDevice: Bool
    /// pixelsLocked and pixelsPurgeable.
    var state: UInt32 = 0
    private let patterns: [PixPatHandle]
    private let variables: UnsafeMutableRawPointer

    /// A color port as NewGWorld leaves it.
    init(storage: MapStorage, device: GDHandle?) {
        self.storage = storage
        ownsDevice = device == nil
        self.device = device ?? newDevice(for: storage)

        func pattern(_ value: Graphite2D.Pattern) -> PixPatHandle {
            var record = CPixPat()
            record.pat1Data = value.c
            return newHandle(record)
        }
        patterns = [pattern(.white), pattern(.black), pattern(.black)]
        variables = UnsafeMutableRawPointer.allocate(byteCount: 32, alignment: 8)
        variables.initializeMemory(as: UInt8.self, repeating: 0, count: 32)
        let master = UnsafeMutablePointer<UnsafeMutablePointer<CChar>?>.allocate(capacity: 1)
        master.initialize(to: variables.assumingMemoryBound(to: CChar.self))

        let bounds = storage.map.pointee!.pointee.bounds
        let visible = RegionStorage.make(), clip = RegionStorage.make()
        RegionStorage.store(Graphite2D.Region(rect: GraphiteCore.Rect(bounds)), in: visible)
        RegionStorage.store(Graphite2D.Region(rect: GraphiteCore.Rect(top: -32767, left: -32767, bottom: 32767, right: 32767)),
                            in: clip)
        var record = CQuickDraw.CGrafPort()
        record.portPixMap = storage.map
        record.portVersion = Int16(bitPattern: 0xC001)
        record.grafVars = master
        record.pnLocHFrac = Int16(bitPattern: 0x8000)
        record.portRect = bounds
        record.visRgn = visible
        record.clipRgn = clip
        record.bkPixPat = patterns[0]
        record.pnPixPat = patterns[1]
        record.fillPixPat = patterns[2]
        record.rgbFgColor = Graphite2D.RGBColor.black.c
        record.rgbBkColor = Graphite2D.RGBColor.white.c
        record.pnSize = CPoint(v: 1, h: 1)
        record.pnMode = TransferMode.patCopy.rawValue
        record.txMode = TransferMode.srcOr.rawValue
        port = CGrafPtr.allocate(capacity: 1)
        port.initialize(to: record)
        colorsChanged()
    }

    /// fgColor and bkColor are the pixel values of the port's colors.
    func colorsChanged() {
        guard let buffer = pixels(ofMap: storage.map.pointee!) else { return }
        port.pointee.fgColor = .init(truncatingIfNeeded: buffer.value(for: Graphite2D.RGBColor(port.pointee.rgbFgColor)))
        port.pointee.bkColor = .init(truncatingIfNeeded: buffer.value(for: Graphite2D.RGBColor(port.pointee.rgbBkColor)))
    }

    /// Gives the world other pixels, and its own device with them.
    func replace(_ new: MapStorage) {
        let old = storage
        // The pixel map's handle stays the one the program has.
        let record = new.map.pointee!.pointee
        old.map.pointee!.pointee = record
        dispose(new.map)
        storage = MapStorage(map: old.map, memory: new.memory, table: new.table)
        old.memory.deallocate()
        dispose(old.table)
        deviceChanged()
        colorsChanged()
    }

    /// Keeps the world's own device with its pixel map.
    func deviceChanged() {
        guard ownsDevice, let device = device.pointee, let map = device.pointee.gdPMap else { return }
        let record = storage.map.pointee!.pointee
        map.pointee!.pointee = record
        device.pointee.gdRect = record.bounds
        device.pointee.gdType = record.pixelSize <= 8 ? 0 : 2
        device.pointee.gdFlags = record.pixelSize == 1 ? 0x4000 : 0x4001
    }

    func free() {
        if let visible = port.pointee.visRgn { RegionStorage.dispose(visible) }
        if let clip = port.pointee.clipRgn { RegionStorage.dispose(clip) }
        if let master = port.pointee.grafVars { master.deallocate() }
        variables.deallocate()
        for pattern in patterns { dispose(pattern) }
        if ownsDevice { disposeDevice(device) }
        storage.free()
        port.deallocate()
    }
}

extension MapStorage {
    init(map: PixMapHandle, memory: UnsafeMutableRawPointer, table: CTabHandle) {
        self.map = map
        self.memory = memory
        self.table = table
    }
}

enum Worlds {

    nonisolated(unsafe) private static var all: [UnsafeMutableRawPointer: World] = [:]

    static func add(_ world: World) {
        all[UnsafeMutableRawPointer(world.port)] = world
    }

    /// The world a port is; nil for a port that is none.
    static func world(_ port: UnsafeMutableRawPointer) -> World? {
        all.isEmpty ? nil : all[port]
    }

    /// The world a pixel map's handle belongs to.
    static func world(map: PixMapHandle) -> World? {
        all.values.first { $0.storage.map == map }
    }

    static func remove(_ world: World) {
        all[UnsafeMutableRawPointer(world.port)] = nil
    }
}
