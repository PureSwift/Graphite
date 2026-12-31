// Cursors of any size and depth, which a program registers by name, and the
// other calls Mac OS X added for the cursor. There is no display, so what is
// set is kept, and nothing is shown.

import CQuickDraw
import GraphiteCore
import Graphite2D

/// The system's cursors by number (kQDXArrowCursor and so on). The names are
/// the library's own; a program is to ask for them. Only the arrow has an
/// image here, which the others share.
private enum SystemCursors {
    nonisolated(unsafe) static let names: [UnsafePointer<CChar>] = [
        "graphite.cursor.arrow", "graphite.cursor.ibeam", "graphite.cursor.ibeam-xor",
        "graphite.cursor.alias", "graphite.cursor.copy", "graphite.cursor.move",
    ].map { (name: StaticString) in UnsafeRawPointer(name.utf8Start).assumingMemoryBound(to: CChar.self) }

    /// Registers them the first time a cursor is asked for by name.
    static let registered: Void = {
        for name in names { try? Cursors.state.register(.arrow, name: String(cString: name)) }
    }()
}

/// The largest cursor's side, and the longest name.
private let largestSide = 64, longestName = 127

private func text(_ name: UnsafePointer<CChar>?) -> String? {
    _ = SystemCursors.registered
    guard let name else { return nil }
    let bytes = UnsafeRawPointer(name).assumingMemoryBound(to: UInt8.self)
    guard let count = (0 ... longestName).first(where: { bytes[$0] == 0 }), count > 0 else { return nil }
    return String(decoding: UnsafeBufferPointer(start: bytes, count: count), as: UTF8.self)
}

@c @implementation
public func QDIsNamedPixMapCursorRegistered(_ name: UnsafePointer<CChar>?) -> QDBoolean {
    boolean(text(name).map(Cursors.state.isRegistered) ?? false)
}

/// The mask's black is what shows of the cursor; without one, a 32-bit
/// cursor's alpha is.
@c @implementation
public func QDRegisterNamedPixMapCursor(_ crsrData: PixMapHandle?, _ crsrMask: PixMapHandle?, _ hotSpot: CQuickDraw.Point,
                                        _ name: UnsafePointer<CChar>?) -> Int32 {
    guard let name = text(name), let map = crsrData?.pointee, let image = pixels(ofMap: map),
          image.width <= largestSide, image.height <= largestSide else { return Int32(QuickDrawError.parameter) }
    var mask: PixelBuffer?
    if let crsrMask {
        guard let map = crsrMask.pointee, let buffer = pixels(ofMap: map), buffer.bounds == image.bounds else {
            return Int32(QuickDrawError.parameter)
        }
        mask = buffer
    } else if image.format != .argb32 {
        return Int32(QuickDrawError.parameter)
    }
    guard !Cursors.state.isRegistered(name) else { return Int32(QuickDrawError.cursorAlreadyRegistered) }
    var argb: [UInt32] = []
    argb.reserveCapacity(image.width * image.height)
    for row in 0 ..< image.height {
        for column in 0 ..< image.width {
            let value = image.value(column: column, row: row)
            guard let mask else {
                argb.append(value)
                continue
            }
            let color = image.color(for: value), shade = mask.color(for: mask.value(column: column, row: row))
            let alpha = 0xFF - (UInt32(shade.red8) + UInt32(shade.green8) + UInt32(shade.blue8)) / 3
            argb.append(alpha << 24 | UInt32(color.red8) << 16 | UInt32(color.green8) << 8 | UInt32(color.blue8))
        }
    }
    let cursor = Graphite2D.Cursor(data: [], mask: [], hotSpot: GraphiteCore.Point(hotSpot), colorImage: argb, colorWidth: image.width)
    do {
        try Cursors.state.register(cursor, name: name)
    } catch {
        return error.code
    }
    return 0
}

private func changing(_ name: UnsafePointer<CChar>?, _ change: (String) throws(MacError) -> Void) -> Int32 {
    guard let name = text(name) else { return Int32(QuickDrawError.parameter) }
    guard Cursors.state.isRegistered(name) else { return Int32(QuickDrawError.cursorNotRegistered) }
    do {
        try change(name)
    } catch {
        return error.code
    }
    return 0
}

@c @implementation
public func QDUnregisterNamedPixMapCursor(_ name: UnsafePointer<CChar>?) -> Int32 {
    changing(name) { (name) throws(MacError) in try Cursors.state.unregister(name) }
}

/// The name Mac OS X 10.2 gave the call above.
@c @implementation
public func QDUnregisterNamedPixMapCursur(_ name: UnsafePointer<CChar>?) -> Int32 { QDUnregisterNamedPixMapCursor(name) }

@c @implementation
public func QDSetNamedPixMapCursor(_ name: UnsafePointer<CChar>?) -> Int32 {
    changing(name) { (name) throws(MacError) in try Cursors.state.setNamed(name) }
}

@c @implementation
public func QDGetCursorNameForSystemCursor(_ cursorID: UInt32) -> UnsafePointer<CChar>? {
    _ = SystemCursors.registered
    return cursorID < UInt32(SystemCursors.names.count) ? SystemCursors.names[Int(cursorID)] : nil
}

/// The cursor set last, as a pixel map of 32 bits whose alpha is the mask.
/// The caller frees the pixels and the map.
@c @implementation
public func QDGetCursorData(_ contextCursor: QDBoolean, _ crsrData: UnsafeMutablePointer<PixMapHandle?>?,
                            _ hotSpot: UnsafeMutablePointer<CQuickDraw.Point>?) -> Int32 {
    guard let crsrData, let hotSpot else { return Int32(QuickDrawError.parameter) }
    let cursor = Cursors.state.current
    let argb = cursor.argb, width = cursor.colorImage == nil ? 16 : cursor.colorWidth
    let memory = newBytes(argb.count * 4)
    let bytes = UnsafeMutableRawPointer(memory)
    for (index, pixel) in argb.enumerated() { bytes.storeBytes(of: pixel.bigEndian, toByteOffset: index * 4, as: UInt32.self) }
    let map = PixMaps.make()
    guard let record = map.pointee else { return Int32(QuickDrawError.parameter) }
    record.pointee.baseAddr = memory
    record.pointee.rowBytes = Int16(bitPattern: UInt16(width * 4) | 0x8000)
    record.pointee.bounds = CRect(top: 0, left: 0, bottom: Int16(argb.count / width), right: Int16(width))
    record.pointee.pixelType = 16
    record.pointee.pixelSize = 32
    record.pointee.cmpCount = 3
    record.pointee.cmpSize = 8
    crsrData.pointee = map
    hotSpot.pointee = cursor.hotSpot.c
    return 0
}

private enum CursorScale {
    nonisolated(unsafe) static var value: Float = 1
}

/// A scale below a half is refused, as the header asks for one that large.
@c @implementation
public func QDSetCursorScale(_ scale: Float) -> Int32 {
    guard scale >= 0.5, scale.isFinite else { return Int32(QuickDrawError.parameter) }
    CursorScale.value = scale
    return 0
}

@c @implementation
public func QDGetCursorScale(_ outScale: UnsafeMutablePointer<Float>?) -> Int32 {
    guard let outScale else { return Int32(QuickDrawError.parameter) }
    outScale.pointee = CursorScale.value
    return 0
}

@c @implementation
public func QDDisplayWaitCursor(_ forceWaitCursor: QDBoolean) {
    Cursors.state.displayWait(forceWaitCursor != boolean(false))
}

// MARK: Cursor components

/// Mac OS X never had these, by their documentation, and neither does this.
@c @implementation
public func OpenCursorComponent(_ c: Component?, _ ci: UnsafeMutablePointer<ComponentInstance?>?) -> Int16 {
    ci?.pointee = nil
    return QuickDrawError.unimplemented
}

@c @implementation
public func CloseCursorComponent(_ ci: ComponentInstance?) -> Int16 { QuickDrawError.unimplemented }

@c @implementation
public func SetCursorComponent(_ ci: ComponentInstance?) -> Int16 { QuickDrawError.unimplemented }

@c @implementation
public func CursorComponentChanged(_ ci: ComponentInstance?) -> Int16 { QuickDrawError.unimplemented }

@c @implementation
public func CursorComponentSetData(_ ci: ComponentInstance?, _ data: Int) -> Int16 { QuickDrawError.unimplemented }
