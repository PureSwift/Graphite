// Color tables and the Color Manager, which work on the current device: the
// table of its indexed pixels, or the bits of its direct ones. What the calls
// give is what Mac OS 9.2.2 gave
// (ReferenceTests/Retro68/ColorManager-macos-9.2.2-ppc.txt).

import CQuickDraw
import GraphiteCore
import Graphite2D

/// QuickDraw's color errors.
private enum ColorError {
    static let range: Int16 = -153
    static let protect: Int16 = -154
    static let resolution: Int16 = -156
    /// A device with no driver, as SetEntries found an off screen one.
    static let noDriver: Int16 = -21
}

enum ColorSeeds {
    /// minSeed: the seeds below it are the resources' own.
    nonisolated(unsafe) private static var last: Int32 = 1023

    static func next() -> Int32 {
        last &+= 1
        return last
    }
}

/// A program's search and complement procedures, which Color2Index and
/// InvertColor call.
private enum Procedures {
    typealias Proc = @convention(c) () -> Int
    typealias Search = @convention(c) (UnsafeMutablePointer<CRGBColor>, UnsafeMutablePointer<Int32>) -> UInt8
    typealias Complement = @convention(c) (UnsafeMutablePointer<CRGBColor>) -> Void

    nonisolated(unsafe) static var search: [(device: GDHandle, proc: Proc)] = []
    nonisolated(unsafe) static var complement: [(device: GDHandle, proc: Proc)] = []
    /// SetClientID's, which ProtectEntry and ReserveEntry mark entries with.
    nonisolated(unsafe) static var client: UInt8 = 0
}

private func devicePixels(_ device: GDHandle = Devices.current) -> PixelBuffer? {
    device.pointee?.pointee.gdPMap?.pointee.flatMap { pixels(ofMap: $0) }
}

private func deviceTable(_ device: GDHandle = Devices.current) -> CTabHandle? {
    guard let map = device.pointee?.pointee.gdPMap?.pointee, map.pointee.pixelSize <= 8 else { return nil }
    return map.pointee.pmTable
}

private func count(_ table: CTabHandle) -> Int {
    table.pointee.map { max(0, Int($0.pointee.ctSize) + 1) } ?? 0
}

// MARK: Color tables

/// The gray ramp of a depth, white first.
private func grays(_ number: Int) -> [Graphite2D.RGBColor] {
    (0 ..< number).map { index in
        let level = UInt16(0xFFFF - index * (0xFFFF / (number - 1)))
        return Graphite2D.RGBColor(red: level, green: level, blue: level)
    }
}

/// The system's 'clut' resources: those of a depth, with it added to 32 for
/// grays and to 64 for colors, and 127, the old QuickDraw colors. There is no
/// Resource Manager for others.
@c @implementation
public func GetCTable(_ p0: Int16) -> CTabHandle? {
    succeed()
    let id = Int(p0)
    func standard(_ depth: Int) -> [Graphite2D.RGBColor] { Graphite2D.ColorTable.standard(depth: depth)!.colors }
    func numbered(_ table: CTabHandle) -> CTabHandle {
        for index in 0 ..< count(table) { entries(table.pointee!)[index].value = Int16(index) }
        return table
    }
    switch id {
    case 1, 2, 4, 8:
        return newTable(standard(id), flags: 0x8000, seed: Int32(id))
    case 33:
        return numbered(newTable(standard(1), flags: 0x8000, seed: 1))
    case 34:
        return numbered(newTable(grays(4), flags: 0x8000, seed: 2))
    case 36:
        return numbered(newTable(grays(16), flags: 0x8000, seed: 36))
    case 40:
        return numbered(newTable(grays(256), flags: 0x8000, seed: 40))
    case 65, 68, 72:
        return newTable(standard(id - 64), flags: 0x8000, seed: ColorSeeds.next())
    case 66:
        let colors: [Graphite2D.RGBColor] = [.white, Graphite2D.RGBColor(red: 0x7FFF, green: 0x7FFF, blue: 0x7FFF),
                                             Graphite2D.RGBColor(red: 0xCCCC, green: 0xCCCC, blue: 0xFFFF), .black]
        return newTable(colors, flags: 0x8000, seed: ColorSeeds.next())
    case 127:
        // Black, yellow, magenta, red, cyan, green, blue and white.
        let colors = [33, 69, 137, 205, 273, 341, 409, 30].map { Graphite2D.RGBColor(classic: Int32($0))! }
        return numbered(newTable(colors, flags: 0, seed: ColorSeeds.next()))
    default:
        return nil
    }
}

@c @implementation
public func DisposeCTable(_ p0: CTabHandle?) {
    guard let p0 else { return fail() }
    disposeHandle(p0)
    succeed()
}

@c @implementation
public func GetCTSeed() -> Int32 {
    succeed()
    return ColorSeeds.next()
}

/// A program changed a table, which gets a new seed.
@c @implementation
public func CTabChanged(_ p0: CTabHandle?) {
    guard let table = p0?.pointee else { return fail() }
    table.pointee.ctSeed = .init(truncatingIfNeeded: ColorSeeds.next())
    succeed()
}

// MARK: Matching

private enum InverseTables {
    /// The blocks MakeITable put in programs' handles.
    nonisolated(unsafe) static var made: [UnsafeMutableRawPointer: UnsafeMutableRawPointer] = [:]
}

/// An inverse table: for each color of `res` bits a component, the nearest
/// entry. The program's handle gets a new block, as resizing it would; the
/// block it had is left to the program.
@c @implementation
public func MakeITable(_ p0: CTabHandle?, _ p1: ITabHandle?, _ p2: Int16) {
    let resolution = p2 == 0 ? 4 : Int(p2)
    guard (3 ... 5).contains(resolution) else { return fail(ColorError.resolution) }
    guard let p1, let table = p0 ?? deviceTable(), let theirs = colors(of: table) else { return fail() }
    let colorTable = Graphite2D.ColorTable(colors: theirs)
    let cells = 1 << (3 * resolution)
    let block = UnsafeMutableRawPointer.allocate(byteCount: 6 + cells, alignment: 4)
    block.storeBytes(of: UInt32(truncatingIfNeeded: table.pointee!.pointee.ctSeed), toByteOffset: 0, as: UInt32.self)
    block.storeBytes(of: Int16(resolution), toByteOffset: 4, as: Int16.self)
    for cell in 0 ..< cells {
        func level(_ shift: Int) -> UInt16 {
            UInt16((cell >> shift) & ((1 << resolution) - 1)) << (16 - resolution)
        }
        let color = Graphite2D.RGBColor(red: level(2 * resolution), green: level(resolution), blue: level(0))
        block.storeBytes(of: UInt8(truncatingIfNeeded: colorTable.index(of: color)), toByteOffset: 6 + cell, as: UInt8.self)
    }
    let key = UnsafeMutableRawPointer(p1)
    InverseTables.made[key]?.deallocate()
    InverseTables.made[key] = block
    p1.pointee = block.assumingMemoryBound(to: CQuickDraw.ITab.self)
    succeed()
}

/// The pixel value a color is drawn with: what a search procedure answers, or
/// the nearest entry, or on a direct device its bits.
@c @implementation
public func Color2Index(_ p0: UnsafeMutablePointer<CQuickDraw.RGBColor>?) -> Int32 {
    guard let p0, let pixels = devicePixels() else {
        fail()
        return 0
    }
    succeed()
    for entry in Procedures.search where entry.device == Devices.current {
        var color = p0.pointee
        var position: Int32 = 0
        if unsafeBitCast(entry.proc, to: Procedures.Search.self)(&color, &position) != 0 { return position }
    }
    return Int32(bitPattern: pixels.value(for: Graphite2D.RGBColor(p0.pointee)))
}

/// Black for an index an indexed device has not.
@c @implementation
public func Index2Color(_ p0: Int32, _ p1: UnsafeMutablePointer<CQuickDraw.RGBColor>?) {
    guard let p1, let pixels = devicePixels() else { return fail() }
    if pixels.format.isIndexed {
        p1.pointee = pixels.colorTable[Int(p0)].c
    } else {
        p1.pointee = pixels.color(for: UInt32(bitPattern: p0)).c
    }
    succeed()
}

/// Gives each of a table's colors the index it matches in another table, or in
/// the device's.
@c @implementation
public func GetSubTable(_ p0: CTabHandle?, _ p1: Int16, _ p2: CTabHandle?) {
    if p2 != nil, !(3 ... 5).contains(p1) { return fail(ColorError.resolution) }
    guard let p0, let table = p0.pointee, let target = p2 ?? deviceTable(), let theirs = colors(of: target) else {
        return fail()
    }
    let matching = Graphite2D.ColorTable(colors: theirs)
    for index in 0 ..< count(p0) {
        entries(table)[index].value = Int16(matching.index(of: Graphite2D.RGBColor(entries(table)[index].rgb)))
    }
    succeed()
}

/// The complement: what a complement procedure makes of the color, or each
/// component's.
@c @implementation
public func InvertColor(_ p0: UnsafeMutablePointer<CQuickDraw.RGBColor>?) {
    guard let p0 else { return fail() }
    succeed()
    if let entry = Procedures.complement.last(where: { $0.device == Devices.current }) {
        return unsafeBitCast(entry.proc, to: Procedures.Complement.self)(p0)
    }
    let color = p0.pointee
    p0.pointee = CRGBColor(red: ~color.red, green: ~color.green, blue: ~color.blue)
}

/// Whether the device has the color, as near as four bits a component tell.
@c @implementation
public func RealColor(_ p0: UnsafeMutablePointer<CQuickDraw.RGBColor>?) -> QDBoolean {
    guard let p0, let pixels = devicePixels() else {
        fail()
        return boolean(false)
    }
    succeed()
    if !pixels.format.isIndexed { return boolean(true) }
    let asked = Graphite2D.RGBColor(p0.pointee)
    let nearest = pixels.color(for: pixels.value(for: asked))
    return boolean(asked.red >> 12 == nearest.red >> 12 && asked.green >> 12 == nearest.green >> 12
        && asked.blue >> 12 == nearest.blue >> 12)
}

/// A color midway between two, if the device has one near enough; the
/// foreground becomes it.
@c @implementation
public func GetGray(_ p0: GDHandle?, _ p1: UnsafeMutablePointer<CQuickDraw.RGBColor>?,
                    _ p2: UnsafeMutablePointer<CQuickDraw.RGBColor>?) -> QDBoolean {
    guard let p1, let p2, let pixels = devicePixels(p0 ?? Devices.current) else {
        fail()
        return boolean(false)
    }
    succeed()
    func middle(_ a: UInt16, _ b: UInt16) -> UInt16 { UInt16((Int(a) + Int(b) + 1) / 2) }
    let mean = Graphite2D.RGBColor(red: middle(p1.pointee.red, p2.pointee.red), green: middle(p1.pointee.green, p2.pointee.green),
                                   blue: middle(p1.pointee.blue, p2.pointee.blue))
    let nearest = pixels.color(for: pixels.value(for: mean))
    let far = [(mean.red, nearest.red), (mean.green, nearest.green), (mean.blue, nearest.blue)]
        .contains { abs(Int($0.0) - Int($0.1)) > 0x2000 }
    if far { return boolean(false) }
    p2.pointee = nearest.c
    return boolean(true)
}

@c @implementation
public func AddSearch(_ p0: (@convention(c) () -> Int)?) {
    guard let p0 else { return fail() }
    Procedures.search.append((Devices.current, p0))
    succeed()
}

@c @implementation
public func AddComp(_ p0: (@convention(c) () -> Int)?) {
    guard let p0 else { return fail() }
    Procedures.complement.append((Devices.current, p0))
    succeed()
}

private func address(_ proc: @convention(c) () -> Int) -> UInt { unsafeBitCast(proc, to: UInt.self) }

@c @implementation
public func DelSearch(_ p0: (@convention(c) () -> Int)?) {
    guard let p0 else { return fail() }
    Procedures.search.removeAll { $0.device == Devices.current && address($0.proc) == address(p0) }
    succeed()
}

@c @implementation
public func DelComp(_ p0: (@convention(c) () -> Int)?) {
    guard let p0 else { return fail() }
    Procedures.complement.removeAll { $0.device == Devices.current && address($0.proc) == address(p0) }
    succeed()
}

// MARK: A device's entries

@c @implementation
public func SetClientID(_ p0: Int16) {
    Procedures.client = UInt8(truncatingIfNeeded: p0)
    succeed()
}

/// ProtectEntry and ReserveEntry keep their marks in the entry's value, with
/// the client's number below them.
private func mark(_ index: Int16, _ bit: UInt16, _ on: Bool) {
    guard let table = deviceTable() else { return succeed() }
    guard index >= 0, Int(index) < count(table) else { return fail(ColorError.range) }
    let entry = entries(table.pointee!) + Int(index)
    var value = UInt16(bitPattern: entry.pointee.value)
    value = on ? value & 0xFF00 | bit | UInt16(Procedures.client) : value & ~bit & 0xFF00
    entry.pointee.value = Int16(bitPattern: value)
    succeed()
}

@c @implementation
public func ProtectEntry(_ p0: Int16, _ p1: QDBoolean) {
    mark(p0, 0x8000, p1 != boolean(false))
}

@c @implementation
public func ReserveEntry(_ p0: Int16, _ p1: QDBoolean) {
    mark(p0, 0x4000, p1 != boolean(false))
}

/// Writes colors into the current device's table: from `start`, or with -1
/// each at its value. `count` is one less than how many. A protected entry
/// stops the whole call, and only the screen's table can be changed.
@c @implementation
public func SetEntries(_ p0: Int16, _ p1: Int16, _ cSpecArray: UnsafeMutablePointer<CQuickDraw.ColorSpec>?) {
    guard let specs = cSpecArray, let table = deviceTable(), p1 >= 0 else { return fail(ColorError.range) }
    let places = (0 ... Int(p1)).map { p0 == -1 ? Int(specs[$0].value) : Int(p0) + $0 }
    guard places.allSatisfy({ $0 >= 0 && $0 < count(table) }) else { return fail(ColorError.range) }
    let list = entries(table.pointee!)
    if places.contains(where: { UInt16(bitPattern: list[$0].value) & 0x8000 != 0 }) { return fail(ColorError.protect) }
    guard Devices.current == Devices.main else { return fail(ColorError.noDriver) }
    for (offset, place) in places.enumerated() { list[place].rgb = specs[offset].rgb }
    table.pointee!.pointee.ctSeed = .init(truncatingIfNeeded: ColorSeeds.next())
    succeed()
}

/// Copies the entries a request list names from a table, or the device's, into
/// another, in the list's order.
@c @implementation
public func SaveEntries(_ p0: CTabHandle?, _ p1: CTabHandle?, _ p2: UnsafeMutablePointer<CQuickDraw.ReqListRec>?) {
    guard let source = p0 ?? deviceTable(), let result = p1, result.pointee != nil, let p2 else { return fail() }
    let list = requests(p2)
    var code = QuickDrawError.none
    for index in 0 ... max(-1, Int(p2.pointee.reqLSize)) where index >= 0 && index < count(result) {
        let wanted = Int(list[index])
        guard wanted >= 0, wanted < count(source) else {
            code = ColorError.range
            continue
        }
        entries(result.pointee!)[index] = entries(source.pointee!)[wanted]
    }
    cquickdraw_set_error(code)
}

/// The reverse: a table's entries, in order, go where the list names.
@c @implementation
public func RestoreEntries(_ p0: CTabHandle?, _ p1: CTabHandle?, _ p2: UnsafeMutablePointer<CQuickDraw.ReqListRec>?) {
    guard let source = p0, source.pointee != nil, let result = p1 ?? deviceTable(), let p2 else { return fail() }
    let list = requests(p2)
    var code = QuickDrawError.none
    for index in 0 ... max(-1, Int(p2.pointee.reqLSize)) where index >= 0 && index < count(source) {
        let place = Int(list[index])
        guard place >= 0, place < count(result) else {
            code = ColorError.range
            continue
        }
        entries(result.pointee!)[place].rgb = entries(source.pointee!)[index].rgb
    }
    if p1 == nil { result.pointee!.pointee.ctSeed = .init(truncatingIfNeeded: ColorSeeds.next()) }
    cquickdraw_set_error(code)
}

private func requests(_ list: UnsafeMutablePointer<CQuickDraw.ReqListRec>) -> UnsafeMutablePointer<Int16> {
    (UnsafeMutableRawPointer(list) + 2).assumingMemoryBound(to: Int16.self)
}

/// The standard table of the device's depth again, with nothing protected or
/// reserved.
@c @implementation
public func RestoreDeviceClut(_ p0: GDHandle?) {
    succeed()
    guard let table = deviceTable(p0 ?? Devices.main),
          let depth = (p0 ?? Devices.main).pointee?.pointee.gdPMap?.pointee?.pointee.pixelSize,
          let standard = Graphite2D.ColorTable.standard(depth: Int(depth)) else { return }
    for (index, color) in standard.colors.enumerated() where index < count(table) {
        entries(table.pointee!)[index] = CColorSpec(value: 0, rgb: color.c)
    }
    table.pointee!.pointee.ctSeed = .init(truncatingIfNeeded: ColorSeeds.next())
}

// MARK: Saving the port's colors

private func save(_ spec: UnsafeMutablePointer<CQuickDraw.ColorSpec>?, _ read: (UnsafeMutablePointer<CRGBColor>) -> Void) {
    guard let spec else { return fail() }
    var color = CRGBColor()
    read(&color)
    spec.pointee = CColorSpec(value: 0, rgb: color)
}

@c @implementation
public func SaveFore(_ p0: UnsafeMutablePointer<CQuickDraw.ColorSpec>?) {
    save(p0) { GetForeColor($0) }
}

@c @implementation
public func SaveBack(_ p0: UnsafeMutablePointer<CQuickDraw.ColorSpec>?) {
    save(p0) { GetBackColor($0) }
}

@c @implementation
public func RestoreFore(_ p0: UnsafeMutablePointer<CQuickDraw.ColorSpec>?) {
    guard let p0 else { return fail() }
    var color = p0.pointee.rgb
    RGBForeColor(&color)
}

@c @implementation
public func RestoreBack(_ p0: UnsafeMutablePointer<CQuickDraw.ColorSpec>?) {
    guard let p0 else { return fail() }
    var color = p0.pointee.rgb
    RGBBackColor(&color)
}
