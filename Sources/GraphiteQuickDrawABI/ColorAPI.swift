// The colors of the current port, and single pixels by color. A color port
// keeps the RGB color and its pixel value; a GrafPort only has the old color
// constants.

import CQuickDraw
import GraphiteCore
import Graphite2D

private enum ClassicColor {
    static let black: Int32 = 33
    static let white: Int32 = 30
}

private func setColor(_ color: Graphite2D.RGBColor, foreground: Bool) {
    guard let port = currentPort() else { return }
    if let world = port.world {
        if foreground { port.color.pointee.rgbFgColor = color.c } else { port.color.pointee.rgbBkColor = color.c }
        world.colorsChanged()
    } else {
        // In a GrafPort every color but white is black.
        let constant = color == .white ? ClassicColor.white : ClassicColor.black
        if foreground { port.fgColor = constant } else { port.bkColor = constant }
    }
}

@c @implementation
public func ForeColor(_ c: Int32) {
    guard let port = currentPort() else { return }
    guard port.isColor else {
        port.fgColor = c
        return
    }
    if let color = Graphite2D.RGBColor(classic: c) { setColor(color, foreground: true) }
}

@c @implementation
public func BackColor(_ c: Int32) {
    guard let port = currentPort() else { return }
    guard port.isColor else {
        port.bkColor = c
        return
    }
    if let color = Graphite2D.RGBColor(classic: c) { setColor(color, foreground: false) }
}

@c @implementation
public func RGBForeColor(_ p0: UnsafeMutablePointer<CQuickDraw.RGBColor>?) {
    guard let p0 else { return fail() }
    setColor(Graphite2D.RGBColor(p0.pointee), foreground: true)
}

@c @implementation
public func RGBBackColor(_ p0: UnsafeMutablePointer<CQuickDraw.RGBColor>?) {
    guard let p0 else { return fail() }
    setColor(Graphite2D.RGBColor(p0.pointee), foreground: false)
}

@c @implementation
public func GetForeColor(_ p0: UnsafeMutablePointer<CQuickDraw.RGBColor>?) {
    guard let p0, let port = currentPort() else { return fail() }
    p0.pointee = port.isColor ? port.color.pointee.rgbFgColor
        : (Graphite2D.RGBColor(classic: port.fgColor) ?? .black).c
}

@c @implementation
public func GetBackColor(_ p0: UnsafeMutablePointer<CQuickDraw.RGBColor>?) {
    guard let p0, let port = currentPort() else { return fail() }
    p0.pointee = port.isColor ? port.color.pointee.rgbBkColor
        : (Graphite2D.RGBColor(classic: port.bkColor) ?? .white).c
}

/// The color of the pixel right of and below a point, in local coordinates.
@c @implementation
public func GetCPixel(_ h: Int16, _ v: Int16, _ colorp: UnsafeMutablePointer<CQuickDraw.RGBColor>?) {
    guard let colorp, let port = currentPort() else { return fail() }
    guard let color = enginePort(port).pixels?.color(at: GraphiteCore.Point(v: v, h: h)) else { return fail() }
    colorp.pointee = color.c
}

/// Paints one pixel in a color, as clipped as any drawing; the port's own
/// colors and pen stay.
@c @implementation
public func SetCPixel(_ h: Int16, _ v: Int16, _ colorp: UnsafeMutablePointer<CQuickDraw.RGBColor>?) {
    guard let colorp else { return fail() }
    let color = Graphite2D.RGBColor(colorp.pointee)
    let rect = GraphiteCore.Rect(top: v, left: h, bottom: v &+ 1, right: h &+ 1)
    drawing {
        $0.foreColor = color
        $0.perform(.fill(.black), rect: rect)
    }
}
