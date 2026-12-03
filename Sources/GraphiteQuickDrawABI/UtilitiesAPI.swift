// Random, StuffHex, PtToAngle, the color conversions and the accessors of a
// port, a region and QuickDraw's globals.

import CQuickDraw
import GraphiteCore
import Graphite2D

private enum Seed {
    /// randSeed before InitGraf.
    nonisolated(unsafe) static var unbound: UInt32 = 1
}

/// The program's globals, which lie around its thePort; nil before InitGraf.
private func globals() -> UnsafeMutablePointer<CQuickDraw.QDGlobals>? {
    guard let thePort = CurrentPort.global,
          let offset = MemoryLayout<CQuickDraw.QDGlobals>.offset(of: \.thePort) else { return nil }
    return (UnsafeMutableRawPointer(thePort) - offset).assumingMemoryBound(to: CQuickDraw.QDGlobals.self)
}

/// The next number from the program's randSeed, which it may set.
@c @implementation
public func Random() -> Int16 {
    let globals = globals()
    var random = QuickDrawRandom(seed: globals.map { UInt32(truncatingIfNeeded: $0.pointee.randSeed) } ?? Seed.unbound)
    let value = random.next()
    if let globals { globals.pointee.randSeed = .init(truncatingIfNeeded: random.seed) } else { Seed.unbound = random.seed }
    succeed()
    return value
}

@c @implementation
public func StuffHex(_ p: UnsafeMutablePointer<CChar>?, _ s: UnsafePointer<UInt8>?) {
    guard let p, let s else { return fail() }
    let bytes = stuffHex(UnsafeBufferPointer(start: s + 1, count: Int(s.pointee)))
    for (index, byte) in bytes.enumerated() { p[index] = CChar(bitPattern: byte) }
    succeed()
}

@c @implementation
public func PtToAngle(_ rp: UnsafePointer<CQuickDraw.Rect>?, _ p: CQuickDraw.Point, _ angle: UnsafeMutablePointer<Int16>?) {
    guard let rp, let angle else { return fail() }
    angle.pointee = GraphiteCore.Rect(rp.pointee).angle(to: GraphiteCore.Point(p))
    succeed()
}

// MARK: Color conversions

@c @implementation
public func Fix2SmallFract(_ p0: Int32) -> UInt16 {
    succeed()
    return smallFract(fixed: .init(truncatingIfNeeded: p0))
}

@c @implementation
public func SmallFract2Fix(_ p0: UInt16) -> Int32 {
    succeed()
    return .init(p0)
}

private func convert<From, To>(_ from: UnsafeMutablePointer<From>?, _ to: UnsafeMutablePointer<To>?,
                               _ conversion: (From) -> To) {
    guard let from, let to else { return fail() }
    to.pointee = conversion(from.pointee)
    succeed()
}

@c @implementation
public func CMY2RGB(_ p0: UnsafeMutablePointer<CQuickDraw.CMYColor>?, _ p1: UnsafeMutablePointer<CQuickDraw.RGBColor>?) {
    convert(p0, p1) { Graphite2D.RGBColor(Graphite2D.CMYColor(cyan: $0.cyan, magenta: $0.magenta, yellow: $0.yellow)).c }
}

@c @implementation
public func RGB2CMY(_ p0: UnsafeMutablePointer<CQuickDraw.RGBColor>?, _ p1: UnsafeMutablePointer<CQuickDraw.CMYColor>?) {
    convert(p0, p1) {
        let color = Graphite2D.RGBColor($0).cmy
        return CQuickDraw.CMYColor(cyan: color.cyan, magenta: color.magenta, yellow: color.yellow)
    }
}

@c @implementation
public func HSL2RGB(_ p0: UnsafeMutablePointer<CQuickDraw.HSLColor>?, _ p1: UnsafeMutablePointer<CQuickDraw.RGBColor>?) {
    convert(p0, p1) {
        Graphite2D.RGBColor(Graphite2D.HSLColor(hue: $0.hue, saturation: $0.saturation, lightness: $0.lightness)).c
    }
}

@c @implementation
public func RGB2HSL(_ p0: UnsafeMutablePointer<CQuickDraw.RGBColor>?, _ p1: UnsafeMutablePointer<CQuickDraw.HSLColor>?) {
    convert(p0, p1) {
        let color = Graphite2D.RGBColor($0).hsl
        return CQuickDraw.HSLColor(hue: color.hue, saturation: color.saturation, lightness: color.lightness)
    }
}

@c @implementation
public func HSV2RGB(_ p0: UnsafeMutablePointer<CQuickDraw.HSVColor>?, _ p1: UnsafeMutablePointer<CQuickDraw.RGBColor>?) {
    convert(p0, p1) {
        Graphite2D.RGBColor(Graphite2D.HSVColor(hue: $0.hue, saturation: $0.saturation, value: $0.value)).c
    }
}

@c @implementation
public func RGB2HSV(_ p0: UnsafeMutablePointer<CQuickDraw.RGBColor>?, _ p1: UnsafeMutablePointer<CQuickDraw.HSVColor>?) {
    convert(p0, p1) {
        let color = Graphite2D.RGBColor($0).hsv
        return CQuickDraw.HSVColor(hue: color.hue, saturation: color.saturation, value: color.value)
    }
}

// MARK: Accessors

private func read<T>(_ port: CGrafPtr?, _ value: (PortRef) -> T) -> T? {
    guard let port else {
        fail()
        return nil
    }
    succeed()
    return value(PortRef(GrafPtr(OpaquePointer(port))))
}

@c @implementation
public func GetPortBounds(_ p: CGrafPtr?, _ r: UnsafeMutablePointer<CQuickDraw.Rect>?) {
    guard let r, let bounds = read(p, { $0.portRect }) else { return fail() }
    r.pointee = bounds
}

@c @implementation
public func GetPortVisibleRegion(_ p: CGrafPtr?, _ rgn: RgnHandle?) {
    guard let rgn, let handle = read(p, { $0.visRgn }), let visible = handle.flatMap(RegionStorage.load) else {
        return fail()
    }
    RegionStorage.store(visible, in: rgn)
}

@c @implementation
public func GetPortTextFont(_ p: CGrafPtr?) -> Int16 { read(p) { $0.txFont } ?? 0 }

@c @implementation
public func GetPortTextSize(_ p: CGrafPtr?) -> Int16 { read(p) { $0.txSize } ?? 0 }

@c @implementation
public func GetPortTextFace(_ p: CGrafPtr?) -> Int16 { read(p) { Int16($0.txFace) } ?? 0 }

@c @implementation
public func GetPortBitMapForCopyBits(_ p: CGrafPtr?) -> UnsafeMutablePointer<CQuickDraw.BitMap>? {
    guard let p, let offset = MemoryLayout<CGrafPortRecord>.offset(of: \.portBits) else {
        fail()
        return nil
    }
    succeed()
    return (UnsafeMutableRawPointer(p) + offset).assumingMemoryBound(to: CQuickDraw.BitMap.self)
}

@c @implementation
public func GetRegionBounds(_ rgn: RgnHandle?, _ r: UnsafeMutablePointer<CQuickDraw.Rect>?) {
    guard let r, let region = rgn?.pointee else { return fail() }
    r.pointee = region.pointee.rgnBBox
    succeed()
}

@c @implementation
public func GetQDGlobalsScreenBits(_ bm: UnsafeMutablePointer<CQuickDraw.BitMap>?) {
    guard let bm else { return fail() }
    bm.pointee = globals()?.pointee.screenBits ?? Screen.bitMap
    succeed()
}
