// Color ports and pixel patterns. A color port's record is the program's, or a
// graphics world's; what hangs from it (its patterns, variables, regions and,
// for OpenCPort, its pixel map) is the library's, and is kept here by the
// port's address. What a new one holds is what Mac OS 9.2.2 gave
// (ReferenceTests/Retro68/ColorManager-macos-9.2.2-ppc.txt).

import CQuickDraw
import GraphiteCore
import Graphite2D

/// The record grafVars holds, as far as these calls use it.
struct CGrafVariables {
    var opColor: CRGBColor
    var hiliteColor: CRGBColor
}

/// A block a handle's master pointer is given, so that it can be given
/// another.
func newBytes(_ count: Int) -> UnsafeMutablePointer<CChar> {
    let block = UnsafeMutablePointer<CChar>.allocate(capacity: max(1, count))
    block.initialize(repeating: 0, count: max(1, count))
    return block
}

func newByteHandle(_ bytes: [UInt8]) -> CHandle {
    let block = newBytes(bytes.count)
    bytes.withUnsafeBytes { UnsafeMutableRawPointer(block).copyMemory(from: $0.baseAddress!, byteCount: $0.count) }
    let handle = CHandle.allocate(capacity: 1)
    handle.initialize(to: block)
    return handle
}

func disposeByteHandle(_ handle: CHandle?) {
    guard let handle else { return }
    handle.pointee?.deallocate()
    handle.deallocate()
}

// MARK: Pixel patterns

enum PixPats {

    /// The library's own patterns, with the length of the data each holds.
    nonisolated(unsafe) private static var lengths: [PixPatHandle: Int] = [:]

    static func isOurs(_ handle: PixPatHandle) -> Bool { lengths[handle] != nil }

    private static func make(type: Int16, map: PixMapHandle, data: [UInt8], bits: Graphite2D.Pattern) -> PixPatHandle {
        var record = CPixPat()
        record.patType = type
        record.patMap = map
        record.patData = newByteHandle(data)
        record.patXData = newByteHandle([])
        record.patXValid = -1
        record.patXMap = newByteHandle([])
        record.pat1Data = bits.c
        let handle: PixPatHandle = newHandle(record)
        lengths[handle] = data.count
        return handle
    }

    /// A pattern of bits, as a port's own are: an 8 by 8 map of 1 bit.
    static func bits(_ pattern: Graphite2D.Pattern) -> PixPatHandle {
        var map = CPixMap()
        map.rowBytes = 1
        map.bounds = CRect(top: 0, left: 0, bottom: 8, right: 8)
        map.hRes = 72 << 16
        map.vRes = 72 << 16
        map.pixelSize = 1
        map.cmpCount = 1
        map.cmpSize = 1
        map.pmTable = newTable([.white, .black], flags: 0, seed: 1)
        return make(type: 0, map: newHandle(map), data: pattern.rows, bits: pattern)
    }

    /// NewPixPat's: a full color pattern the program has yet to fill in.
    static func empty() -> PixPatHandle {
        make(type: 1, map: PixMaps.make(), data: [UInt8](repeating: 0, count: 8), bits: .gray)
    }

    /// Sets a port's own pattern of bits.
    static func set(_ handle: PixPatHandle, _ pattern: CPattern) {
        guard let record = handle.pointee else { return }
        record.pointee.pat1Data = pattern
        record.pointee.patType = 0
        if let data = record.pointee.patData?.pointee, (lengths[handle] ?? 0) >= 8 {
            Graphite2D.Pattern(pattern).rows.withUnsafeBytes {
                UnsafeMutableRawPointer(data).copyMemory(from: $0.baseAddress!, byteCount: 8)
            }
        }
    }

    /// Gives a pattern's data handle other bytes.
    static func replaceData(of handle: PixPatHandle, with bytes: [UInt8]) {
        guard let record = handle.pointee else { return }
        if let data = record.pointee.patData {
            // A block the program put there is its own to free.
            if lengths[handle] != nil { data.pointee?.deallocate() }
            let block = newBytes(bytes.count)
            bytes.withUnsafeBytes { UnsafeMutableRawPointer(block).copyMemory(from: $0.baseAddress!, byteCount: $0.count) }
            data.pointee = block
        } else {
            record.pointee.patData = newByteHandle(bytes)
        }
        lengths[handle] = bytes.count
    }

    /// The bytes a pattern's data holds: what the library put there, or what
    /// its map calls for.
    static func data(of handle: PixPatHandle) -> [UInt8] {
        guard let record = handle.pointee, let data = record.pointee.patData?.pointee else { return [] }
        let count: Int
        if let known = lengths[handle] {
            count = known
        } else if let map = record.pointee.patMap?.pointee {
            count = Int(UInt16(bitPattern: map.pointee.rowBytes) & 0x3FFF) * GraphiteCore.Rect(map.pointee.bounds).height
        } else {
            count = 0
        }
        return Array(UnsafeRawBufferPointer(start: data, count: max(0, count)))
    }

    static func dispose(_ handle: PixPatHandle) {
        guard lengths.removeValue(forKey: handle) != nil, let record = handle.pointee else { return }
        if let map = record.pointee.patMap { PixMaps.dispose(map) }
        disposeByteHandle(record.pointee.patData)
        disposeByteHandle(record.pointee.patXData)
        disposeByteHandle(record.pointee.patXMap)
        disposeHandle(handle)
    }

    /// What the engine draws with: the bits, or the colors of a map whose
    /// pixels are the pattern's data. A map no data has been given for, such
    /// as a new pattern's, leaves the bits.
    static func pattern(_ handle: PixPatHandle) -> Graphite2D.Pattern {
        guard let record = handle.pointee else { return .black }
        var pattern = Graphite2D.Pattern(record.pointee.pat1Data)
        guard record.pointee.patType != 0, let map = record.pointee.patMap?.pointee,
              let data = record.pointee.patData?.pointee else { return pattern }
        let bounds = GraphiteCore.Rect(map.pointee.bounds)
        let row = Int(UInt16(bitPattern: map.pointee.rowBytes) & 0x3FFF)
        guard !bounds.isEmpty, bounds.width <= 256, bounds.height <= 256,
              row * bounds.height <= (lengths[handle] ?? Int.max) else { return pattern }
        var source = map.pointee
        source.baseAddr = data
        guard let buffer = withUnsafePointer(to: &source, { pixels(ofMap: $0) }) else { return pattern }
        var colors: [Graphite2D.RGBColor] = []
        colors.reserveCapacity(bounds.width * bounds.height)
        for v in bounds.top ..< bounds.bottom {
            for h in bounds.left ..< bounds.right {
                colors.append(buffer.color(at: GraphiteCore.Point(v: v, h: h)) ?? .black)
            }
        }
        // An RGB pattern keeps the color it is of after the four it dithers.
        if record.pointee.patType == 2, let table = map.pointee.pmTable?.pointee, table.pointee.ctSize == 4 {
            colors = colors.map { _ in Graphite2D.RGBColor(entries(table)[4].rgb) }
        }
        pattern.tile = PixelTile(width: bounds.width, height: bounds.height, colors: colors)
        return pattern
    }
}

// MARK: Pixel maps

enum PixMaps {

    /// The library's own maps, each with its table.
    nonisolated(unsafe) private static var tables: [PixMapHandle: CTabHandle] = [:]

    /// NewPixMap's: the current device's format over the screen, with an
    /// empty color table.
    static func make() -> PixMapHandle {
        var record = Devices.current.pointee?.pointee.gdPMap?.pointee?.pointee ?? CPixMap()
        let table = newTable([.black], flags: 0, seed: 0)
        table.pointee!.pointee.ctSize = 0
        record.pmVersion = 0
        record.pmTable = table
        let map: PixMapHandle = newHandle(record)
        tables[map] = table
        return map
    }

    /// Copies a map's record and its table's colors, keeping the
    /// destination's own table handle.
    static func copy(_ source: PixMapHandle, to destination: PixMapHandle) {
        guard let from = source.pointee, let to = destination.pointee else { return }
        let table = to.pointee.pmTable
        to.pointee = from.pointee
        to.pointee.pmTable = table
        guard let table, let original = from.pointee.pmTable?.pointee else {
            to.pointee.pmTable = from.pointee.pmTable
            return
        }
        let size = 8 + max(1, Int(original.pointee.ctSize) + 1) * MemoryLayout<CColorSpec>.stride
        let block = UnsafeMutableRawPointer.allocate(byteCount: size, alignment: 8)
        block.copyMemory(from: original, byteCount: size)
        if tables[destination] == table, let old = table.pointee { UnsafeMutableRawPointer(old).deallocate() }
        table.pointee = block.assumingMemoryBound(to: CColorTable.self)
    }

    static func dispose(_ map: PixMapHandle) {
        // A table the program put in the map is not freed with it.
        if let table = tables.removeValue(forKey: map) { disposeHandle(table) }
        disposeHandle(map)
    }
}

// MARK: Color ports

enum ColorPorts {

    struct Owned {
        /// The map OpenCPort made; a world's is its storage's.
        var map: PixMapHandle?
        /// The port's own background, pen and fill patterns, which the port
        /// goes back to when a pattern of bits is set.
        let background, pen, fill: PixPatHandle
        let variables: CHandle
    }

    nonisolated(unsafe) private static var all: [UnsafeMutableRawPointer: Owned] = [:]

    static func owned(_ port: UnsafeMutableRawPointer) -> Owned? {
        all.isEmpty ? nil : all[port]
    }

    /// Fills in a record that holds nothing, over a pixel map.
    static func initialize(_ port: CGrafPtr, map: PixMapHandle, version: UInt16, ownsMap: Bool) {
        let variables = newByteHandle([UInt8](repeating: 0, count: 32))
        UnsafeMutableRawPointer(variables.pointee!).storeBytes(
            of: CGrafVariables(opColor: Graphite2D.RGBColor.black.c,
                               hiliteColor: Graphite2D.RGBColor(red: 0xCCCC, green: 0xCCCC, blue: 0xFFFF).c),
            as: CGrafVariables.self)
        let owned = Owned(map: ownsMap ? map : nil, background: PixPats.bits(.white), pen: PixPats.bits(.black),
                          fill: PixPats.bits(.black), variables: variables)
        all[UnsafeMutableRawPointer(port)] = owned

        let bounds = map.pointee!.pointee.bounds
        let visible = RegionStorage.make(), clip = RegionStorage.make()
        RegionStorage.store(Graphite2D.Region(rect: GraphiteCore.Rect(bounds)), in: visible)
        RegionStorage.store(Graphite2D.Region(rect: GraphiteCore.Rect(top: -32767, left: -32767, bottom: 32767, right: 32767)),
                            in: clip)
        var record = CQuickDraw.CGrafPort()
        record.portPixMap = map
        record.portVersion = Int16(bitPattern: version)
        record.grafVars = variables
        record.pnLocHFrac = Int16(bitPattern: 0x8000)
        record.portRect = bounds
        record.visRgn = visible
        record.clipRgn = clip
        record.bkPixPat = owned.background
        record.pnPixPat = owned.pen
        record.fillPixPat = owned.fill
        record.rgbFgColor = Graphite2D.RGBColor.black.c
        record.rgbBkColor = Graphite2D.RGBColor.white.c
        record.pnSize = CPoint(v: 1, h: 1)
        record.pnMode = TransferMode.patCopy.rawValue
        record.txMode = TransferMode.srcOr.rawValue
        port.pointee = record
        PortRef(GrafPtr(OpaquePointer(port))).colorsChanged()
    }

    /// Stops taking a record for a color port, freeing nothing: what it
    /// holds may have been written over.
    static func forget(_ port: UnsafeMutableRawPointer) {
        all[port] = nil
    }

    /// Frees what the port was given; the record stays the caller's.
    static func close(_ port: CGrafPtr) {
        guard let owned = all.removeValue(forKey: UnsafeMutableRawPointer(port)) else { return }
        if let visible = port.pointee.visRgn { RegionStorage.dispose(visible) }
        if let clip = port.pointee.clipRgn { RegionStorage.dispose(clip) }
        for pattern in [owned.background, owned.pen, owned.fill] { PixPats.dispose(pattern) }
        disposeByteHandle(owned.variables)
        if let map = owned.map { PixMaps.dispose(map) }
        port.pointee.visRgn = nil
        port.pointee.clipRgn = nil
    }
}
