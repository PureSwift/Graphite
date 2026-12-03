import Testing
import Foundation
import CQuickDraw
import GraphiteCore
@testable import GraphiteQuickDrawABI

private typealias CRect = CQuickDraw.Rect
private typealias CColor = CQuickDraw.RGBColor
private typealias CPixMapRecord = CQuickDraw.PixMap

private let retro68 = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
    .deletingLastPathComponent().deletingLastPathComponent().appendingPathComponent("ReferenceTests/Retro68")

private func rect(_ top: Int16, _ left: Int16, _ bottom: Int16, _ right: Int16) -> CRect {
    CRect(top: top, left: left, bottom: bottom, right: right)
}

private func rgb(_ red: UInt16, _ green: UInt16, _ blue: UInt16) -> CColor {
    CColor(red: red, green: green, blue: blue)
}

private func hex(_ value: some BinaryInteger, _ digits: Int) -> String {
    let text = String(value, radix: 16, uppercase: true)
    return String(repeating: "0", count: max(0, digits - text.count)) + text
}

private func described(_ name: String, _ r: CRect) -> String { " \(name) (\(r.top),\(r.left),\(r.bottom),\(r.right))" }

private func described(_ name: String, _ c: CColor) -> String { " \(name) \(hex(c.red, 4)),\(hex(c.green, 4)),\(hex(c.blue, 4))" }

private func described(_ name: String, region: RgnHandle?) -> String {
    guard let region = region?.pointee else { return " \(name) nil" }
    return " \(name) size \(region.pointee.rgnSize)" + described("box", region.pointee.rgnBBox)
}

private func described(_ name: String, pattern: PixPatHandle?) -> String {
    guard let pattern = pattern?.pointee else { return " \(name) nil" }
    let data = withUnsafeBytes(of: pattern.pointee.pat1Data.pat) { $0.map { hex($0, 2) }.joined() }
    return " \(name) type \(pattern.pointee.patType) data \(data)"
}

private func isSet(_ pointer: (some Any)?) -> String { pointer == nil ? "nil" : "set" }

private let stripeColors: [CColor] = [
    rgb(0xFFFF, 0xFFFF, 0xFFFF), rgb(0, 0, 0), rgb(0xFFFF, 0, 0), rgb(0, 0xFFFF, 0),
    rgb(0, 0, 0xFFFF), rgb(0xFFFF, 0xFFFF, 0), rgb(0x9999, 0x9999, 0x9999), rgb(0x6666, 0x6666, 0x6666),
]

private let depths: [Int16] = [1, 2, 4, 8, 16, 32]

/// GWorldCapture.c's calls, made through the C API, and the lines the probe
/// wrote.
private final class Probe {
    let globals = UnsafeMutablePointer<QDGlobals>.allocate(capacity: 1)
    let port = UnsafeMutablePointer<GrafPort>.allocate(capacity: 1)
    let bits = UnsafeMutablePointer<UInt8>.allocate(capacity: 4 * 16)
    let screen: GDHandle
    var lines: [String] = []

    init() {
        globals.initialize(to: QDGlobals())
        port.initialize(to: GrafPort())
        bits.initialize(repeating: 0, count: 4 * 16)
        InitGraf(UnsafeMutableRawPointer(globals)
            .advanced(by: MemoryLayout<QDGlobals>.offset(of: \.thePort)!).assumingMemoryBound(to: GrafPtr?.self))
        OpenPort(port)
        port.pointee.portBits.baseAddr = UnsafeMutableRawPointer(bits).assumingMemoryBound(to: CChar.self)
        port.pointee.portBits.rowBytes = 4
        port.pointee.portBits.bounds = rect(0, 0, 16, 32)
        port.pointee.portRect = port.pointee.portBits.bounds
        var bounds = port.pointee.portRect
        RectRgn(port.pointee.visRgn, &bounds)
        screen = GetMainDevice()!
        SetGDevice(screen)
    }

    deinit {
        SetGDevice(screen)
        ClosePort(port)
        CurrentPort.global = nil
        CurrentPort.port = nil
        port.deallocate()
        bits.deallocate()
        globals.deallocate()
    }

    var mine: CGrafPtr { UnsafeMutableRawPointer(port).assumingMemoryBound(to: CQuickDraw.CGrafPort.self) }
    var thePort: GrafPtr? { globals.pointee.thePort }

    func line(_ label: String, _ rest: String) { lines.append("\(label) ->\(rest)") }

    func newWorld(_ depth: Int16, _ bounds: CRect, _ flags: Int32 = 0) -> (Int16, GWorldPtr?) {
        var world: GWorldPtr?
        var bounds = bounds
        let result = NewGWorld(&world, depth, &bounds, nil, nil, flags)
        return (result, world)
    }

    func world(_ depth: Int16, _ bounds: CRect) -> GWorldPtr { newWorld(depth, bounds).1! }

    func where_(_ label: String, _ world: GWorldPtr?) {
        var current: CGrafPtr?
        var device: GDHandle?
        GetGWorld(&current, &device)
        let port = current == mine ? "mine" : world != nil && current == world ? "world" : "other"
        let which = device == screen ? "main" : world != nil && device == GetGWorldDevice(world) ? "world" : "other"
        let same = thePort.map { UnsafeMutableRawPointer($0) } == current.map { UnsafeMutableRawPointer($0) }
        line(label, " port \(port) device \(which) thePort \(same ? "same" : "differs")")
    }

    func map(_ world: GWorldPtr) -> UnsafeMutablePointer<CPixMapRecord> { GetGWorldPixMap(world)!.pointee! }

    func dumpPixMap(_ label: String, _ world: GWorldPtr) {
        let m = map(world).pointee
        line(label, " rowBytes 0x\(hex(UInt16(bitPattern: m.rowBytes), 4))" + described("bounds", m.bounds)
            + " version \(m.pmVersion) packType \(m.packType) packSize \(m.packSize) hRes \(m.hRes) vRes \(m.vRes)"
            + " pixelType \(m.pixelType) pixelSize \(m.pixelSize) cmpCount \(m.cmpCount) cmpSize \(m.cmpSize)"
            + " planeBytes \(m.planeBytes) reserved \(m.pmReserved) table \(isSet(m.pmTable))")
        guard let table = m.pmTable?.pointee else { return }
        let count = Int(table.pointee.ctSize) + 1
        let seed = Int(table.pointee.ctSeed)
        var text = " flags 0x\(hex(table.pointee.ctFlags, 4)) size \(table.pointee.ctSize) seed "
            + (seed == Int(m.pixelSize) ? "depth" : seed < 1024 ? "small" : "large")
        let entries = (UnsafeMutableRawPointer(table) + 8).assumingMemoryBound(to: CQuickDraw.ColorSpec.self)
        for i in 0 ..< min(count, 256) where !(count > 16 && i > 3 && i < count - 2) {
            text += " [\(i)] \(entries[i].value)" + described("", entries[i].rgb)
        }
        line("\(label), color table", text)
    }

    func dumpPort(_ label: String, _ world: GWorldPtr) {
        let p = world.pointee
        line("\(label), port", " device \(p.device) portVersion 0x\(hex(UInt16(bitPattern: p.portVersion), 4))"
            + " grafVars \(isSet(p.grafVars)) chExtra \(p.chExtra) pnLocHFrac \(UInt16(bitPattern: p.pnLocHFrac))"
            + described("portRect", p.portRect) + described("visRgn", region: p.visRgn) + described("clipRgn", region: p.clipRgn)
            + described("bkPixPat", pattern: p.bkPixPat) + described("pnPixPat", pattern: p.pnPixPat)
            + described("fillPixPat", pattern: p.fillPixPat) + described("rgbFg", p.rgbFgColor) + described("rgbBk", p.rgbBkColor))
        var rest = " pnLoc (\(p.pnLoc.v),\(p.pnLoc.h)) pnSize (\(p.pnSize.v),\(p.pnSize.h)) pnMode \(p.pnMode) pnVis \(p.pnVis)"
        rest += " txFont \(p.txFont) txFace \(p.txFace) txMode \(p.txMode) txSize \(p.txSize) spExtra \(p.spExtra)"
        rest += " fgColor \(p.fgColor) bkColor \(p.bkColor) colrBit \(p.colrBit) patStretch \(p.patStretch)"
        rest += " picSave \(isSet(p.picSave)) rgnSave \(isSet(p.rgnSave)) polySave \(isSet(p.polySave))"
        rest += " grafProcs \(isSet(p.grafProcs))"
        line("\(label), pen and text", rest)
    }

    func dumpDevice(_ label: String, _ world: GWorldPtr) {
        let handle = GetGWorldDevice(world)
        let own = GetGWorldPixMap(world)!
        if handle == screen { return line("\(label), device", " main") }
        guard let d = handle?.pointee?.pointee else { return line("\(label), device", " nil") }
        var rest = " refNum \(d.gdRefNum) id \(d.gdID) type \(d.gdType) resPref \(d.gdResPref)"
        rest += " flags 0x\(hex(UInt16(bitPattern: d.gdFlags), 4)) refCon \(d.gdRefCon) mode \(d.gdMode) next \(isSet(d.gdNextGD))"
        rest += described("rect", d.gdRect) + " gdPMap \(d.gdPMap == own ? "the world's" : "another")"
        if let m = d.gdPMap?.pointee?.pointee {
            rest += " depth \(m.pixelSize) rowBytes 0x\(hex(UInt16(bitPattern: m.rowBytes), 4))"
            rest += " base \(m.baseAddr == own.pointee!.pointee.baseAddr ? "same" : "differs")"
            rest += " table \(m.pmTable == own.pointee!.pointee.pmTable ? "same" : "differs")"
        }
        line("\(label), device", rest)
    }

    func locking(_ label: String, _ world: GWorldPtr) {
        let handle = GetGWorldPixMap(world)!
        var rest = " pixmap \(handle == world.pointee.portPixMap ? "the port's" : "another")"
        rest += " state 0x\(hex(GetPixelsState(handle), 1).lowercased())"
        let before = GetPixBaseAddr(handle)
        rest += " baseAddr \(handle.pointee!.pointee.baseAddr == before ? "pixels" : "not pixels")"
        let locked = LockPixels(handle)
        rest += " lock \(locked == boolean(false) ? 0 : 1) state 0x\(hex(GetPixelsState(handle), 1).lowercased()) error \(QDError())"
        rest += " baseAddr \(handle.pointee!.pointee.baseAddr == GetPixBaseAddr(handle) ? "pixels" : "not pixels")"
        rest += " moved \(GetPixBaseAddr(handle) != before ? 1 : 0)"
        rest += " aligned4 \(UInt(bitPattern: GetPixBaseAddr(handle)) & 3 == 0 ? 1 : 0)"
        UnlockPixels(handle)
        rest += " unlock state 0x\(hex(GetPixelsState(handle), 1).lowercased())"
        AllowPurgePixels(handle)
        rest += " allow 0x\(hex(GetPixelsState(handle), 1).lowercased())"
        NoPurgePixels(handle)
        rest += " disallow 0x\(hex(GetPixelsState(handle), 1).lowercased())"
        line("\(label), pixels", rest)
    }

    func creation() {
        for depth in depths {
            let (result, made) = newWorld(depth, rect(0, 0, 16, 35))
            line("depth \(depth), NewGWorld", " \(result) error \(QDError()) world \(isSet(made))")
            guard let world = made else { continue }
            where_("depth \(depth), after NewGWorld", world)
            dumpPort("depth \(depth)", world)
            dumpPixMap("depth \(depth)", world)
            dumpDevice("depth \(depth)", world)
            locking("depth \(depth)", world)
            DisposeGWorld(world)
        }
    }

    func widths() {
        for depth in depths {
            var rest = ""
            for width: Int16 in [1, 2, 3, 4, 5, 7, 8, 9, 15, 16, 17, 31, 32, 33, 63, 64, 65, 100, 127, 128, 129, 640] {
                let (result, made) = newWorld(depth, rect(0, 0, 2, width))
                guard result == 0, let world = made else { rest += " \(width):error"; continue }
                rest += " \(width):\(map(world).pointee.rowBytes & 0x3FFF)"
                DisposeGWorld(world)
            }
            line("rowBytes at depth \(depth)", rest)
        }
    }

    func attempt(_ label: String, _ depth: Int16, _ bounds: CRect, _ flags: Int32 = 0, detail: Bool = false) {
        let (result, made) = newWorld(depth, bounds, flags)
        var rest = " \(result) error \(QDError()) world \(isSet(made))"
        if let world = made {
            let m = map(world).pointee
            let screens = m.pixelSize == screen.pointee!.pointee.gdPMap!.pointee!.pointee.pixelSize
            rest += " depth \(screens ? "screen's" : "own") \(depth != 0 ? m.pixelSize : 0)"
            rest += " rowBytes 0x\(hex(UInt16(bitPattern: m.rowBytes), 4))" + described("bounds", m.bounds)
            rest += " device \(GetGWorldDevice(world) == screen ? "main" : "own")"
            rest += " state 0x\(hex(GetPixelsState(GetGWorldPixMap(world)), 1).lowercased())"
        }
        line("NewGWorld \(label)", rest)
        if let world = made {
            if detail {
                dumpPort(label, world)
                dumpDevice(label, world)
            }
            DisposeGWorld(world)
        }
    }

    func flagsAndErrors() {
        let small = rect(0, 0, 4, 8)
        attempt("away from the origin", 8, rect(10, 20, 26, 53), detail: true)
        attempt("at negative coordinates", 8, rect(-5, -7, 3, 1), detail: true)
        attempt("depth 0", 0, small)
        attempt("pixPurge", 8, small, 1)
        attempt("noNewDevice", 8, small, 2, detail: true)
        attempt("useTempMem", 8, small, 4)
        attempt("keepLocal", 8, small, 8)
        attempt("depth 3", 3, small)
        attempt("depth 24", 24, small)
        attempt("depth -1", -1, small)
        attempt("empty bounds", 8, rect(0, 0, 0, 0))
        attempt("no width", 8, rect(0, 4, 4, 4))
        attempt("inverted bounds", 8, rect(4, 8, 0, 0))
    }

    func switching() {
        let bounds = rect(0, 0, 4, 8)
        SetGWorld(mine, screen)
        where_("at first", nil)
        let a = world(8, bounds), b = world(32, bounds)
        SetGWorld(a, nil); where_("SetGWorld of world, nil", a)
        SetGWorld(mine, screen); where_("SetGWorld of mine, main", a)
        SetPort(GrafPtr(OpaquePointer(a))); where_("SetPort of world", a)
        SetPort(port); where_("SetPort of mine", a)
        SetGWorld(a, screen); where_("SetGWorld of world, main", a)
        SetGWorld(mine, GetGWorldDevice(a)); where_("SetGWorld of mine, world's device", a)
        SetGWorld(mine, nil); where_("SetGWorld of mine, nil", a)
        SetGWorld(a, nil)
        SetGWorld(b, GetGWorldDevice(b)); where_("SetGWorld of other, world's device (world here is other)", b)
        SetGWorld(mine, screen)
        DisposeGWorld(b)
        DisposeGWorld(a)
    }

    func dumpPixels(_ label: String, _ world: GWorldPtr) {
        let handle = GetGWorldPixMap(world)!
        let base = UnsafeRawPointer(GetPixBaseAddr(handle)!).assumingMemoryBound(to: UInt8.self)
        let m = handle.pointee!.pointee
        let row = Int(m.rowBytes & 0x3FFF)
        let length = (Int(m.bounds.right - m.bounds.left) * Int(m.pixelSize) + 7) / 8
        var rest = ""
        for y in 0 ..< Int(m.bounds.bottom - m.bounds.top) {
            rest += " " + (0 ..< length).map { hex(base[y * row + $0], 2) }.joined()
        }
        line(label, rest)
    }

    func colors(_ label: String) {
        let p = UnsafeMutableRawPointer(thePort!).assumingMemoryBound(to: CQuickDraw.CGrafPort.self).pointee
        var fore = CColor(), back = CColor()
        GetForeColor(&fore)
        GetBackColor(&back)
        line(label, " fgColor \(p.fgColor) bkColor \(p.bkColor) error \(QDError())" + described("rgbFg", p.rgbFgColor)
            + described("rgbBk", p.rgbBkColor) + described("GetForeColor", fore) + described("GetBackColor", back))
    }

    func pixel(_ label: String, _ h: Int16, _ v: Int16) {
        var color = CColor()
        GetCPixel(h, v, &color)
        line(label, " GetPixel \(GetPixel(h, v) == boolean(false) ? 0 : 1)" + described("GetCPixel", color))
    }

    func drawing() {
        for depth in depths {
            var all = rect(0, 0, 4, 8), r = CRect()
            var color = CColor()
            let world = world(depth, all)
            SetGWorld(world, nil)
            _ = LockPixels(GetGWorldPixMap(world))
            func show(_ what: String) { dumpPixels("draw \(depth), \(what)", world) }
            EraseRect(&all); show("erased")
            r = rect(1, 1, 3, 3); PaintRect(&r); show("painted black")
            r = rect(2, 2, 4, 6); InvertRect(&r); show("inverted")
            ForeColor(205)
            colors("draw \(depth), ForeColor red")
            r = rect(0, 0, 2, 4); PaintRect(&r); show("painted red")
            color = rgb(0x8000, 0x4000, 0xC000); RGBForeColor(&color)
            colors("draw \(depth), RGBForeColor")
            r = rect(0, 4, 2, 8); PaintRect(&r); show("painted RGB")
            pixel("draw \(depth), pixel painted RGB", 5, 0)
            color = rgb(0x2000, 0xC000, 0x6000); RGBBackColor(&color)
            colors("draw \(depth), RGBBackColor")
            EraseRect(&all); show("erased with RGB")
            FillRect(&all, &globals.pointee.gray); show("filled gray")
            r = rect(0, 0, 2, 8); PenMode(10); PaintRect(&r); show("pen xor")
            PenNormal()
            r = rect(2, 0, 4, 8); InvertRect(&r); show("inverted colors")
            ForeColor(33); BackColor(30)
            colors("draw \(depth), black and white again")
            MoveTo(0, 0); LineTo(7, 3); show("line")
            color = rgb(0x1234, 0x5678, 0x9ABC); SetCPixel(1, 3, &color); show("SetCPixel")
            pixel("draw \(depth), pixel set", 1, 3)
            SetGWorld(mine, screen)
            DisposeGWorld(world)
        }
    }

    /// Eight columns of colors in a world, which is left locked.
    func striped(_ depth: Int16) -> GWorldPtr {
        let world = world(depth, rect(0, 0, 4, 8))
        SetGWorld(world, nil)
        _ = LockPixels(GetGWorldPixMap(world))
        for (i, stripe) in stripeColors.enumerated() {
            var color = stripe
            RGBForeColor(&color)
            var r = rect(0, Int16(i), 4, Int16(i + 1))
            PaintRect(&r)
        }
        ForeColor(33)
        SetGWorld(mine, screen)
        return world
    }

    func dumpBits(_ label: String) {
        line(label, (0 ..< 4).map { " " + hex(bits[$0 * 4], 2) }.joined())
    }

    private func bitMap(of world: GWorldPtr) -> UnsafeMutablePointer<BitMap> {
        UnsafeMutableRawPointer(map(world)).assumingMemoryBound(to: BitMap.self)
    }

    func copying() {
        var all = rect(0, 0, 4, 8)
        var source: [UInt8] = [0xF0, 0, 0xCC, 0, 0xAA, 0, 0x00, 0]
        source.withUnsafeMutableBytes { bytes in
            var small = BitMap(baseAddr: bytes.baseAddress!.assumingMemoryBound(to: CChar.self), rowBytes: 2,
                               bounds: rect(0, 0, 4, 16))
            let portBits = UnsafeMutableRawPointer(port).advanced(by: MemoryLayout<GrafPort>.offset(of: \.portBits)!)
                .assumingMemoryBound(to: BitMap.self)
            for from in depths {
                let source = striped(from)
                dumpPixels("stripes at \(from)", source)
                bits.update(repeating: 0, count: 4 * 16)
                SetPort(port)
                CopyBits(bitMap(of: source), portBits, &all, &all, 0, nil)
                dumpBits("CopyBits \(from) to a BitMap")
                bits.update(repeating: 0, count: 4 * 16)
                let theirs = UnsafeMutableRawPointer(source).advanced(by: MemoryLayout<GrafPort>.offset(of: \.portBits)!)
                    .assumingMemoryBound(to: BitMap.self)
                CopyBits(theirs, portBits, &all, &all, 0, nil)
                dumpBits("CopyBits \(from) to a BitMap by portBits")
                for to in depths {
                    let into = world(to, all)
                    SetGWorld(into, nil)
                    _ = LockPixels(GetGWorldPixMap(into))
                    EraseRect(&all)
                    CopyBits(bitMap(of: source), bitMap(of: into), &all, &all, 0, nil)
                    dumpPixels("CopyBits \(from) to \(to)", into)
                    SetGWorld(mine, screen)
                    DisposeGWorld(into)
                }
                DisposeGWorld(source)
            }
            for to in depths {
                let into = world(to, all)
                SetGWorld(into, nil)
                _ = LockPixels(GetGWorldPixMap(into))
                EraseRect(&all)
                CopyBits(&small, bitMap(of: into), &all, &all, 0, nil)
                dumpPixels("CopyBits BitMap to \(to)", into)
                var color = rgb(0xFFFF, 0, 0)
                RGBForeColor(&color)
                color = rgb(0, 0, 0xFFFF)
                RGBBackColor(&color)
                CopyBits(&small, bitMap(of: into), &all, &all, 0, nil)
                dumpPixels("CopyBits BitMap to \(to), red on blue", into)
                SetGWorld(mine, screen)
                DisposeGWorld(into)
            }
        }
    }

    func updated(_ label: String, _ world: inout GWorldPtr?, _ depth: Int16, _ bounds: CRect, _ flags: Int32) {
        let before = world
        let handle = GetGWorldPixMap(world)
        let base = GetPixBaseAddr(handle)
        var bounds = bounds
        let result = UpdateGWorld(&world, depth, &bounds, nil, nil, flags)
        var rest = " 0x\(hex(UInt32(bitPattern: result), 1)) error \(QDError())"
        if let now = world {
            let map = GetGWorldPixMap(now)!
            let m = map.pointee!.pointee
            rest += " world \(now == before ? "same" : "new") pixmap \(map == handle ? "same" : "new")"
            rest += " base \(GetPixBaseAddr(map) == base ? "same" : "new") depth \(m.pixelSize)"
            rest += " rowBytes 0x\(hex(UInt16(bitPattern: m.rowBytes), 4)) state 0x\(hex(GetPixelsState(map), 1).lowercased())"
            rest += described("bounds", m.bounds) + described("portRect", now.pointee.portRect)
            rest += described("visRgn", region: now.pointee.visRgn) + described("clipRgn", region: now.pointee.clipRgn)
        }
        line("UpdateGWorld \(label)", rest)
        if let now = world {
            _ = LockPixels(GetGWorldPixMap(now))
            dumpPixels("UpdateGWorld \(label), pixels", now)
            UnlockPixels(GetGWorldPixMap(now))
        }
    }

    func updating() {
        let ways: [(String, Int32)] = [("no flags", 0), ("clipPix", 1 << 28), ("stretchPix", 1 << 29)]
        for (name, flags) in ways {
            var world: GWorldPtr? = striped(8)
            UnlockPixels(GetGWorldPixMap(world))
            updated("with the same, \(name)", &world, 8, rect(0, 0, 4, 8), flags)
            updated("offset, \(name)", &world, 8, rect(1, 2, 5, 10), flags)
            updated("larger, \(name)", &world, 8, rect(0, 0, 6, 12), flags)
            updated("smaller, \(name)", &world, 8, rect(0, 0, 3, 5), flags)
            updated("deeper, \(name)", &world, 32, rect(0, 0, 3, 5), flags)
            updated("to depth 3, \(name)", &world, 3, rect(0, 0, 3, 5), flags)
            DisposeGWorld(world)
        }
        var world: GWorldPtr? = striped(8)
        SetGWorld(world, nil)
        updated("of the current world", &world, 16, rect(0, 0, 6, 12), 0)
        where_("after UpdateGWorld of the current world", world)
        SetGWorld(mine, screen)
        DisposeGWorld(world)
    }

    func last() {
        let world = world(8, rect(0, 0, 4, 8))
        line("OffscreenVersion", " \(OffscreenVersion())")
        line("QDDone", " \(QDDone(GrafPtr(OpaquePointer(world))) == boolean(false) ? 0 : 1) \(QDDone(nil) == boolean(false) ? 0 : 1)")
        line("PixMap32Bit", " \(PixMap32Bit(GetGWorldPixMap(world)) == boolean(false) ? 0 : 1)")
        SetGWorld(world, nil)
        DisposeGWorld(world)
        where_("after DisposeGWorld of the current world", nil)
    }

    func run() {
        let m = screen.pointee!.pointee
        line("main device", " depth \(m.gdPMap!.pointee!.pointee.pixelSize) type \(m.gdType) flags 0x\(hex(UInt16(bitPattern: m.gdFlags), 4))")
        creation()
        widths()
        flagsAndErrors()
        switching()
        drawing()
        copying()
        updating()
        last()
        line("done", "")
    }
}

extension QuickDrawTests {

    /// Graphics worlds, compared with what Mac OS 9.2.2 did
    /// (ReferenceTests/Retro68/GWorldCapture.c).
    @Suite struct GWorldCaptureTests {

        /// What differs by design is taken out of both: the pixel map's reserved
        /// long, which is whatever the Macintosh had there; its baseAddr before
        /// LockPixels, which there is a handle; and UpdateGWorld's new world and
        /// pixel map, where here both stay. With clipPix Mac OS also left the
        /// clipRgn's box garbled and whatever was in memory outside the old
        /// pixels.
        private static func comparable(_ line: String) -> String {
            var line = line
            func replace(_ pattern: String, _ with: String) {
                line = line.replacingOccurrences(of: pattern, with: with, options: .regularExpression)
            }
            replace("reserved [0-9]+", "reserved")
            replace("baseAddr (not )?pixels lock", "baseAddr lock")
            replace("world (new|same) pixmap (new|same) base (new|same)", "world")
            guard line.hasPrefix("UpdateGWorld"), line.contains("clipPix") else { return line }
            replace("clipRgn size 10 box \\([-0-9,]+\\)", "clipRgn")
            if line.hasPrefix("UpdateGWorld larger, clipPix, pixels -> ") {
                let rows = line.split(separator: " ").suffix(6).prefix(4)
                line = "UpdateGWorld larger, clipPix, pixels -> " + rows.map { $0.prefix(16) }.joined(separator: " ")
            }
            return line
        }

        private static let capture: [String: String] = {
            let data = try! Data(contentsOf: retro68.appendingPathComponent("GWorld-macos-9.2.2-ppc.txt"))
            var lines: [String: String] = [:]
            for line in String(decoding: data, as: UTF8.self).split(separator: "\r").map(String.init) {
                if let arrow = line.range(of: " ->") { lines[String(line[..<arrow.lowerBound])] = comparable(line) }
            }
            return lines
        }()

        /// The screen is another: the Macintosh's was 32 bits deep, so depths 0
        /// and 24 made 32 bit worlds there. UpdateGWorld without clipPix or
        /// stretchPix left new pixels as it found memory, shrank them with
        /// newRowBytes though the rows stayed as long, and stretched colors
        /// other than as CopyBits here does. A line that starts to match fails
        /// the test, to be taken off the list.
        private static let knownDifferences: Set<String> = [
            "main device", "NewGWorld depth 0", "NewGWorld depth 24",
            "UpdateGWorld larger, no flags, pixels", "UpdateGWorld smaller, no flags, pixels",
            "UpdateGWorld deeper, no flags, pixels", "UpdateGWorld to depth 3, no flags, pixels",
            "UpdateGWorld of the current world, pixels",
            "UpdateGWorld smaller, no flags", "UpdateGWorld smaller, clipPix", "UpdateGWorld smaller, stretchPix",
            "UpdateGWorld larger, stretchPix, pixels", "UpdateGWorld smaller, stretchPix, pixels",
            "UpdateGWorld deeper, stretchPix, pixels", "UpdateGWorld to depth 3, stretchPix, pixels",
        ]

        @Test func doesWhatMacOSDid() {
            let probe = Probe()
            probe.run()
            #expect(probe.lines.count == Self.capture.count)
            for line in probe.lines.map(Self.comparable) {
                let label = String(line[..<line.range(of: " ->")!.lowerBound])
                #expect((Self.capture[label] == line) != Self.knownDifferences.contains(label),
                        "DIFF \(label)\n ours \(line)\n mac  \(Self.capture[label] ?? "?")")
            }
        }
    }
}
