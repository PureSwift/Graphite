// DrawChar, DrawString and DrawText at the pen of the current port, and the
// calls that measure them, over GraphiteText.
//
// There is no Font Manager here, so a program has no way to add a font: text
// is drawn in the built-in system font, whatever TextFont says, unless one is
// registered with `Fonts.registry`.

import CQuickDraw
import GraphiteCore
import Graphite2D
import GraphiteText

enum Fonts {
    static let registry = FontRegistry()
}

private func scalars(_ bytes: UnsafeBufferPointer<UInt8>) -> String.UnicodeScalarView {
    MacRoman.decode(bytes).unicodeScalars
}

/// A Pascal string's characters.
private func characters(_ string: UnsafePointer<UInt8>) -> String.UnicodeScalarView {
    scalars(UnsafeBufferPointer(start: string + 1, count: Int(string.pointee)))
}

/// `count` characters from `first` bytes into a buffer.
private func characters(_ text: UnsafeMutablePointer<CChar>, _ first: Int16, _ count: Int16) -> String.UnicodeScalarView {
    let start = UnsafeRawPointer(text).assumingMemoryBound(to: UInt8.self) + Int(first)
    return scalars(UnsafeBufferPointer(start: start, count: max(0, Int(count))))
}

private func draw(_ characters: String.UnicodeScalarView) {
    drawing { $0.drawText(characters, fonts: Fonts.registry) }
}

private func width(_ characters: String.UnicodeScalarView) -> Int16 {
    guard let record = currentPort() else { return 0 }
    return Int16(clamping: enginePort(record.pointee).textWidth(characters, fonts: Fonts.registry))
}

private func character(_ code: Int16) -> String.UnicodeScalarView {
    withUnsafeBytes(of: UInt8(truncatingIfNeeded: code)) { scalars($0.bindMemory(to: UInt8.self)) }
}

@c @implementation
public func DrawChar(_ thec: Int16) {
    draw(character(thec))
}

@c @implementation
public func DrawString(_ s: UnsafePointer<UInt8>?) {
    guard let s else { return fail() }
    draw(characters(s))
}

@c @implementation
public func DrawText(_ tb: UnsafeMutablePointer<CChar>?, _ fb: Int16, _ bc: Int16) {
    guard let tb else { return fail() }
    draw(characters(tb, fb, bc))
}

@c @implementation
public func CharWidth(_ thec: Int16) -> Int16 {
    width(character(thec))
}

@c @implementation
public func StringWidth(_ s: UnsafePointer<UInt8>?) -> Int16 {
    guard let s else {
        fail()
        return 0
    }
    return width(characters(s))
}

@c @implementation
public func TextWidth(_ tb: UnsafeMutablePointer<CChar>?, _ fb: Int16, _ bc: Int16) -> Int16 {
    guard let tb else {
        fail()
        return 0
    }
    return width(characters(tb, fb, bc))
}

@c @implementation
public func MeasureText(_ n: Int16, _ text: UnsafeMutablePointer<CChar>?, _ chars: UnsafeMutablePointer<CChar>?) {
    guard let text, let chars, let record = currentPort() else { return fail() }
    let positions = enginePort(record.pointee).measureText(characters(text, 0, n), fonts: Fonts.registry)
    for (index, position) in positions.enumerated() {
        UnsafeMutableRawPointer(chars).storeBytes(of: Int16(clamping: position), toByteOffset: index * 2, as: Int16.self)
    }
}

@c @implementation
public func GetFontInfo(_ ip: UnsafeMutablePointer<CQuickDraw.FontInfo>?) {
    guard let ip, let record = currentPort() else { return fail() }
    let metrics = enginePort(record.pointee).fontInfo(fonts: Fonts.registry)
    ip.pointee = CQuickDraw.FontInfo(ascent: metrics.ascent, descent: metrics.descent, widMax: metrics.widMax, leading: metrics.leading)
}

/// A black and white port has nowhere to keep it.
@c @implementation
public func CharExtra(_ Extra: Int32) {
    _ = currentPort()
}
