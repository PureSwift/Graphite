// Graphics worlds and devices. The flags, errors and rules are those Mac OS
// 9.2.2 showed (ReferenceTests/Retro68/GWorld-macos-9.2.2-ppc.txt). A world's
// pixels never move or purge, and UpdateGWorld keeps the world and its pixel
// map where they are.

import CQuickDraw
import GraphiteCore
import Graphite2D

private enum Flag {
    static let pixPurge: UInt32 = 1 << 0
    static let noNewDevice: UInt32 = 1 << 1
    static let pixelsPurgeable: UInt32 = 1 << 6
    static let pixelsLocked: UInt32 = 1 << 7
    static let mapPix: UInt32 = 1 << 16
    static let newDepth: UInt32 = 1 << 17
    static let alignPix: UInt32 = 1 << 18
    static let newRowBytes: UInt32 = 1 << 19
    static let reallocPix: UInt32 = 1 << 20
    static let clipPix: UInt32 = 1 << 28
    static let stretchPix: UInt32 = 1 << 29
}

/// cDepthErr.
private let depthError: Int16 = -157

/// The depth NewGWorld makes for the one asked: 0 and, as Mac OS 9.2.2 did,
/// 24 for the device's; or the error.
private func resolve(_ depth: Int16, device: GDHandle?) -> (depth: Int, error: Int16) {
    switch depth {
    case 0, 24: return (Devices.depth(of: device ?? Devices.main), 0)
    case 1, 2, 4, 8, 16, 32: return (Int(depth), 0)
    default: return (0, depth < 0 ? QuickDrawError.parameter : depthError)
    }
}

private func result(_ code: Int16) -> Int16 {
    cquickdraw_set_error(code)
    return code
}

@c @implementation
public func NewGWorld(_ p0: UnsafeMutablePointer<GWorldPtr?>?, _ p1: Int16, _ p2: UnsafePointer<CQuickDraw.Rect>?,
                      _ p3: CTabHandle?, _ p4: GDHandle?, _ p5: Int32) -> Int16 {
    makeWorld(p0, p1, p2, p3, p4, p5, pixels: nil)
}

/// A world over the program's pixels, which are left as they are and stay its
/// own. `PixelFormat` is a depth: the four-character formats, which are other
/// layouts of the same depths, give cDepthErr.
@c @implementation
public func NewGWorldFromPtr(_ offscreenGWorld: UnsafeMutablePointer<GWorldPtr?>?, _ PixelFormat: UInt32,
                             _ boundsRect: UnsafePointer<CQuickDraw.Rect>?, _ cTable: CTabHandle?, _ aGDevice: GDHandle?,
                             _ flags: Int32, _ newBuffer: UnsafeMutablePointer<CChar>?, _ rowBytes: Int32) -> Int16 {
    guard let newBuffer, rowBytes > 0 else { return result(QuickDrawError.parameter) }
    guard PixelFormat > 0, PixelFormat <= 32 else { return result(depthError) }
    return makeWorld(offscreenGWorld, Int16(PixelFormat), boundsRect, cTable, aGDevice, flags,
                     pixels: (UnsafeMutableRawPointer(newBuffer), Int(rowBytes)))
}

private func makeWorld(_ p0: UnsafeMutablePointer<GWorldPtr?>?, _ p1: Int16, _ p2: UnsafePointer<CQuickDraw.Rect>?,
                       _ p3: CTabHandle?, _ p4: GDHandle?, _ p5: Int32,
                       pixels: (base: UnsafeMutableRawPointer, rowBytes: Int)?) -> Int16 {
    guard let p0, let p2 else { return result(QuickDrawError.parameter) }
    let flags = UInt32(truncatingIfNeeded: p5)
    p0.pointee = nil
    let device = flags & Flag.noNewDevice != 0 ? p4 : nil
    if flags & Flag.noNewDevice != 0, p4 == nil { return result(QuickDrawError.parameter) }
    let (depth, error) = resolve(p1, device: p4)
    if error != 0 { return result(error) }
    if GraphiteCore.Rect(p2.pointee).isEmpty { return result(QuickDrawError.parameter) }
    guard let storage = MapStorage(bounds: p2.pointee, depth: depth, colorTable: p3, pixels: pixels) else {
        return result(QuickDrawError.parameter)
    }
    let world = World(storage: storage, device: device)
    if flags & Flag.pixPurge != 0 { world.state = Flag.pixelsPurgeable }
    Worlds.add(world)
    p0.pointee = world.port
    return result(QuickDrawError.none)
}

@c @implementation
public func DisposeGWorld(_ p0: GWorldPtr?) {
    guard let p0, let world = Worlds.world(UnsafeMutableRawPointer(p0)) else { return fail() }
    let port = GrafPtr(OpaquePointer(p0))
    // With its world gone there is no current port, and drawing does nothing
    // until one is set.
    if CurrentPort.port == port { CurrentPort.port = nil }
    if Devices.current == world.device { Devices.current = Devices.main }
    Recordings.forget(port)
    Worlds.remove(world)
    world.free()
    succeed()
}

/// Remakes a world's pixels for other bounds or another depth or color table.
/// The result says what changed, or is the error. With neither clipPix nor
/// stretchPix the Macintosh left new pixels as it found the memory; here they
/// keep what they had, as clipPix does.
@c @implementation
public func UpdateGWorld(_ p0: UnsafeMutablePointer<GWorldPtr?>?, _ p1: Int16, _ p2: UnsafePointer<CQuickDraw.Rect>?,
                         _ p3: CTabHandle?, _ p4: GDHandle?, _ p5: Int32) -> Int32 {
    func failed(_ code: Int16) -> Int32 {
        cquickdraw_set_error(code)
        return Int32(code)
    }
    guard let p0, let port = p0.pointee, let world = Worlds.world(UnsafeMutableRawPointer(port)), let p2 else {
        return failed(QuickDrawError.parameter)
    }
    let (depth, error) = resolve(p1, device: p4)
    if error != 0 { return failed(error) }
    let new = GraphiteCore.Rect(p2.pointee)
    if new.isEmpty { return failed(QuickDrawError.parameter) }

    let record = world.storage.map.pointee!.pointee
    let old = GraphiteCore.Rect(record.bounds)
    let flags = UInt32(truncatingIfNeeded: p5)
    let sized = new.width != old.width || new.height != old.height
    let deepened = depth != Int(record.pixelSize)
    var changes: UInt32 = 0
    if deepened { changes |= Flag.mapPix | Flag.newDepth }
    if p3 != nil { changes |= Flag.mapPix }
    if new.left != old.left || new.top != old.top { changes |= Flag.alignPix }
    if sized { changes |= flags & Flag.clipPix != 0 ? Flag.clipPix : Flag.stretchPix }

    let ref = PortRef(GrafPtr(OpaquePointer(port)))
    if sized || deepened || p3 != nil {
        guard let storage = MapStorage(bounds: p2.pointee, depth: depth, colorTable: p3),
              let source = pixels(ofMap: world.storage.map.pointee!), let destination = pixels(ofMap: storage.map.pointee!) else {
            return failed(QuickDrawError.parameter)
        }
        changes |= Flag.reallocPix
        if storage.map.pointee!.pointee.rowBytes != record.rowBytes { changes |= Flag.newRowBytes }
        // Top left to top left, whatever the coordinates, unless stretched.
        let into = Graphite2D.Port(pixels: destination)
        let from = flags & Flag.stretchPix != 0 ? old
            : GraphiteCore.Rect(top: old.top, left: old.left,
                                bottom: old.top &+ Int16(truncatingIfNeeded: new.height),
                                right: old.left &+ Int16(truncatingIfNeeded: new.width))
        into.copyBits(from: source, sourceRect: from, destinationRect: new)
        world.replace(storage)
    } else {
        ref.bounds = p2.pointee
        world.deviceChanged()
    }
    ref.portRect = p2.pointee
    if let visible = ref.visRgn { RegionStorage.store(Graphite2D.Region(rect: new), in: visible) }
    cquickdraw_set_error(QuickDrawError.none)
    return Int32(bitPattern: changes)
}

@c @implementation
public func GetGWorld(_ p0: UnsafeMutablePointer<CGrafPtr?>?, _ p1: UnsafeMutablePointer<GDHandle?>?) {
    p0?.pointee = CurrentPort.port.map { UnsafeMutableRawPointer($0).assumingMemoryBound(to: CQuickDraw.CGrafPort.self) }
    p1?.pointee = Devices.current
    succeed()
}

/// A world brings its own device; for another port it is the one given, or
/// the main one.
@c @implementation
public func SetGWorld(_ p0: CGrafPtr?, _ p1: GDHandle?) {
    guard let p0 else { return fail() }
    CurrentPort.port = GrafPtr(OpaquePointer(p0))
    Devices.current = Worlds.world(UnsafeMutableRawPointer(p0))?.device ?? p1 ?? Devices.main
    succeed()
}

@c @implementation
public func GetGWorldDevice(_ p0: GWorldPtr?) -> GDHandle? {
    guard let p0, let world = Worlds.world(UnsafeMutableRawPointer(p0)) else {
        fail()
        return nil
    }
    succeed()
    return world.device
}

@c @implementation
public func GetGWorldPixMap(_ p0: GWorldPtr?) -> PixMapHandle? {
    guard let p0 else {
        fail()
        return nil
    }
    succeed()
    return p0.pointee.portPixMap
}

@c @implementation
public func GetMainDevice() -> GDHandle? { Devices.main }

@c @implementation
public func GetDeviceList() -> GDHandle? { Devices.main }

/// There is one screen.
@c @implementation
public func GetNextDevice(_ p0: GDHandle?) -> GDHandle? { nil }

@c @implementation
public func GetGDevice() -> GDHandle? { Devices.current }

@c @implementation
public func SetGDevice(_ p0: GDHandle?) {
    guard let p0 else { return fail() }
    Devices.current = p0
    succeed()
}

// MARK: Pixels

private func change(_ map: PixMapHandle?, _ transform: (inout UInt32) -> Void) {
    guard let map, let world = Worlds.world(map: map) else { return fail() }
    transform(&world.state)
    succeed()
}

/// Pixels here are always where they are, and never purged.
@c @implementation
public func LockPixels(_ p0: PixMapHandle?) -> QDBoolean {
    change(p0) { $0 |= Flag.pixelsLocked }
    return boolean(p0 != nil)
}

@c @implementation
public func UnlockPixels(_ p0: PixMapHandle?) {
    change(p0) { $0 &= ~Flag.pixelsLocked }
}

@c @implementation
public func GetPixBaseAddr(_ p0: PixMapHandle?) -> UnsafeMutablePointer<CChar>? {
    p0?.pointee?.pointee.baseAddr
}

@c @implementation
public func GetPixelsState(_ p0: PixMapHandle?) -> Int32 {
    guard let p0, let world = Worlds.world(map: p0) else {
        fail()
        return 0
    }
    succeed()
    return Int32(world.state)
}

@c @implementation
public func SetPixelsState(_ p0: PixMapHandle?, _ p1: Int32) {
    change(p0) { $0 = UInt32(truncatingIfNeeded: p1) & (Flag.pixelsLocked | Flag.pixelsPurgeable) }
}

@c @implementation
public func AllowPurgePixels(_ p0: PixMapHandle?) {
    change(p0) { $0 |= Flag.pixelsPurgeable }
}

@c @implementation
public func NoPurgePixels(_ p0: PixMapHandle?) {
    change(p0) { $0 &= ~Flag.pixelsPurgeable }
}

@c @implementation
public func PixMap32Bit(_ p0: PixMapHandle?) -> QDBoolean { boolean(false) }

@c @implementation
public func QDDone(_ p0: GrafPtr?) -> QDBoolean { boolean(true) }

@c @implementation
public func OffscreenVersion() -> Int32 { 336 }
