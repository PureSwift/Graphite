// Graphics devices beyond those of worlds. There is one screen, 1 bit deep,
// with no driver behind it, so it has one depth.

import CQuickDraw
import GraphiteCore
import Graphite2D

private enum Made {
    nonisolated(unsafe) static var devices: Set<GDHandle> = []
    nonisolated(unsafe) static var buffers: [PixMapHandle: MapStorage] = [:]
    nonisolated(unsafe) static var windowManagerPort: CGrafPtr?
}

/// A device with an empty pixel map and inverse table, as Mac OS 9.2.2 made
/// one with mode -1.
@c @implementation
public func NewGDevice(_ p0: Int16, _ p1: Int32) -> GDHandle? {
    var map = CPixMap()
    let table = newTable([.black], flags: 0, seed: 0)
    table.pointee!.pointee.ctSize = 0
    map.pmTable = table
    var record = CGDevice()
    record.gdPMap = newHandle(map)
    let inverse = UnsafeMutablePointer<CQuickDraw.ITab>.allocate(capacity: 1)
    inverse.initialize(to: CQuickDraw.ITab())
    let handle = ITabHandle.allocate(capacity: 1)
    handle.initialize(to: inverse)
    record.gdITable = handle
    let device: GDHandle = newHandle(record)
    Made.devices.insert(device)
    if p1 != -1 { InitGDevice(p0, p1, device) }
    succeed()
    return device
}

/// With no driver to ask, only the numbers given are set.
@c @implementation
public func InitGDevice(_ p0: Int16, _ p1: Int32, _ p2: GDHandle?) {
    guard let device = p2?.pointee else { return fail() }
    device.pointee.gdRefNum = p0
    device.pointee.gdMode = .init(truncatingIfNeeded: p1)
    succeed()
}

@c @implementation
public func DisposeGDevice(_ p0: GDHandle?) {
    guard let p0, Made.devices.remove(p0) != nil, let record = p0.pointee else { return fail() }
    if Devices.current == p0 { Devices.current = Devices.main }
    if let map = record.pointee.gdPMap {
        if let table = map.pointee?.pointee.pmTable { disposeHandle(table) }
        disposeHandle(map)
    }
    if let inverse = record.pointee.gdITable { disposeHandle(inverse) }
    disposeHandle(p0)
    succeed()
}

@c @implementation
public func SetDeviceAttribute(_ p0: GDHandle?, _ p1: Int16, _ p2: QDBoolean) {
    guard let device = p0?.pointee, (0 ..< 16).contains(p1) else { return fail() }
    var flags = UInt16(bitPattern: device.pointee.gdFlags)
    if p2 != boolean(false) { flags |= 1 << p1 } else { flags &= ~(1 << p1) }
    device.pointee.gdFlags = Int16(bitPattern: flags)
    succeed()
}

@c @implementation
public func TestDeviceAttribute(_ p0: GDHandle?, _ p1: Int16) -> QDBoolean {
    guard let device = p0?.pointee, (0 ..< 16).contains(p1) else {
        fail()
        return boolean(false)
    }
    succeed()
    return boolean(UInt16(bitPattern: device.pointee.gdFlags) & (1 << p1) != 0)
}

private func onScreen(_ rect: CRect) -> Bool {
    !GraphiteCore.Rect(rect).intersection(GraphiteCore.Rect(Screen.bounds)).isEmpty
}

/// The screen, if the rectangle in global coordinates is on it.
@c @implementation
public func GetMaxDevice(_ p0: UnsafePointer<CQuickDraw.Rect>?) -> GDHandle? {
    guard let p0 else {
        fail()
        return nil
    }
    succeed()
    return onScreen(p0.pointee) ? Devices.main : nil
}

/// Calls the procedure once, for the screen or the current port's world, with
/// the port's visible region cut down to the region given.
@c @implementation
public func DeviceLoop(_ p0: RgnHandle?, _ p1: DeviceLoopDrawingUPP?, _ p2: Int32, _ p3: DeviceLoopFlags) {
    guard let p1, let port = currentPort(), let visible = port.visRgn, let seen = RegionStorage.load(visible) else {
        return fail()
    }
    var area = seen
    if let p0, let asked = RegionStorage.load(p0) { area = area.intersection(asked) }
    let device = Devices.current
    guard !area.isEmpty, let record = device.pointee else { return }
    RegionStorage.store(area, in: visible)
    p1(record.pointee.gdPMap.pointee!.pointee.pixelSize, record.pointee.gdFlags, device, .init(truncatingIfNeeded: p2))
    RegionStorage.store(seen, in: visible)
    succeed()
}

@c @implementation
public func ScreenRes(_ p0: UnsafeMutablePointer<Int16>?, _ p1: UnsafeMutablePointer<Int16>?) {
    p0?.pointee = 72
    p1?.pointee = 72
    succeed()
}

/// The screen's mode for the one depth it has, and 0 for the others.
@c @implementation
public func HasDepth(_ p0: GDHandle?, _ p1: Int16, _ p2: Int16, _ p3: Int16) -> Int16 {
    succeed()
    guard p0 == Devices.main, p1 == 1 || p1 == 128 else { return 0 }
    return 128
}

@c @implementation
public func SetDepth(_ p0: GDHandle?, _ p1: Int16, _ p2: Int16, _ p3: Int16) -> Int16 {
    let code: Int16 = HasDepth(p0, p1, p2, p3) != 0 ? QuickDrawError.none : -157
    cquickdraw_set_error(code)
    return code
}

private func newBuffer(_ bounds: UnsafePointer<CRect>?, _ device: UnsafeMutablePointer<GDHandle?>?,
                       _ map: UnsafeMutablePointer<PixMapHandle?>?) -> Int16 {
    guard let bounds, let device, let map, onScreen(bounds.pointee),
          let storage = MapStorage(bounds: bounds.pointee, depth: 1, colorTable: nil) else {
        fail()
        return QuickDrawError.parameter
    }
    Made.buffers[storage.map] = storage
    device.pointee = Devices.main
    map.pointee = storage.map
    succeed()
    return QuickDrawError.none
}

/// Pixels as deep as the screen's, for a rectangle in global coordinates.
@c @implementation
public func NewScreenBuffer(_ p0: UnsafePointer<CQuickDraw.Rect>?, _ p1: QDBoolean, _ p2: UnsafeMutablePointer<GDHandle?>?,
                            _ p3: UnsafeMutablePointer<PixMapHandle?>?) -> Int16 {
    newBuffer(p0, p2, p3)
}

@c @implementation
public func NewTempScreenBuffer(_ p0: UnsafePointer<CQuickDraw.Rect>?, _ p1: QDBoolean, _ p2: UnsafeMutablePointer<GDHandle?>?,
                                _ p3: UnsafeMutablePointer<PixMapHandle?>?) -> Int16 {
    newBuffer(p0, p2, p3)
}

@c @implementation
public func DisposeScreenBuffer(_ p0: PixMapHandle?) {
    guard let p0, let storage = Made.buffers.removeValue(forKey: p0) else { return fail() }
    storage.free()
    succeed()
}

/// A color port over the screen, made when first asked for.
@c @implementation
public func GetCWMgrPort(_ p0: UnsafeMutablePointer<CGrafPtr?>?) {
    guard let p0 else { return fail() }
    if Made.windowManagerPort == nil {
        let port = CGrafPtr.allocate(capacity: 1)
        port.initialize(to: CQuickDraw.CGrafPort())
        let current = CurrentPort.port
        OpenCPort(port)
        CurrentPort.port = current
        Made.windowManagerPort = port
    }
    p0.pointee = Made.windowManagerPort
    succeed()
}

/// Nothing is kept from a device between calls.
@c @implementation
public func GDeviceChanged(_ p0: GDHandle?) {
    succeed()
}

/// There is no one to ask, so the color picker is as if canceled.
@c @implementation
public func GetColor(_ p0: CQuickDraw.Point, _ p1: UnsafeMutablePointer<UInt8>?, _ p2: UnsafeMutablePointer<CQuickDraw.RGBColor>?,
                     _ p3: UnsafeMutablePointer<CQuickDraw.RGBColor>?) -> QDBoolean {
    succeed()
    return boolean(false)
}
