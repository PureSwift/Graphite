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

/// A Pascal string's bytes, past its length.
private func bytes(of string: UnsafePointer<UInt8>) -> UnsafeMutablePointer<CChar> {
    UnsafeMutableRawPointer(mutating: UnsafeRawPointer(string + 1)).assumingMemoryBound(to: CChar.self)
}

/// `count` characters from `first` bytes into a buffer.
private func characters(_ text: UnsafeMutablePointer<CChar>, _ first: Int16, _ count: Int16) -> String.UnicodeScalarView {
    let start = UnsafeRawPointer(text).assumingMemoryBound(to: UInt8.self) + Int(first)
    return scalars(UnsafeBufferPointer(start: start, count: max(0, Int(count))))
}

/// A character, as the byte the procedures are given.
private func withCharacter<Result>(_ code: Int16, _ body: (UnsafeMutablePointer<CChar>) -> Result) -> Result {
    var byte = CChar(truncatingIfNeeded: code)
    return withUnsafeMutablePointer(to: &byte, body)
}

@c @implementation
public func DrawChar(_ thec: Int16) {
    withCharacter(thec) { drawText(1, $0) }
}

@c @implementation
public func DrawString(_ s: UnsafePointer<UInt8>?) {
    guard let s else { return fail() }
    drawText(Int16(s.pointee), bytes(of: s))
}

@c @implementation
public func DrawText(_ tb: UnsafeMutablePointer<CChar>?, _ fb: Int16, _ bc: Int16) {
    guard let tb else { return fail() }
    drawText(max(0, bc), tb + Int(fb))
}

@c @implementation
public func CharWidth(_ thec: Int16) -> Int16 {
    withCharacter(thec) { measuredWidth(1, $0) }
}

@c @implementation
public func StringWidth(_ s: UnsafePointer<UInt8>?) -> Int16 {
    guard let s else {
        fail()
        return 0
    }
    return measuredWidth(Int16(s.pointee), bytes(of: s))
}

@c @implementation
public func TextWidth(_ tb: UnsafeMutablePointer<CChar>?, _ fb: Int16, _ bc: Int16) -> Int16 {
    guard let tb else {
        fail()
        return 0
    }
    return measuredWidth(max(0, bc), tb + Int(fb))
}

@c @implementation
public func MeasureText(_ n: Int16, _ text: UnsafeMutablePointer<CChar>?, _ chars: UnsafeMutablePointer<CChar>?) {
    guard let text, let chars, let record = currentPort() else { return fail() }
    let positions = enginePort(record).measureText(characters(text, 0, n), fonts: Fonts.registry)
    for (index, position) in positions.enumerated() {
        UnsafeMutableRawPointer(chars).storeBytes(of: Int16(clamping: position), toByteOffset: index * 2, as: Int16.self)
    }
}

@c @implementation
public func GetFontInfo(_ ip: UnsafeMutablePointer<CQuickDraw.FontInfo>?) {
    guard let ip, let record = currentPort() else { return fail() }
    let metrics = enginePort(record).fontInfo(fonts: Fonts.registry)
    ip.pointee = CQuickDraw.FontInfo(ascent: metrics.ascent, descent: metrics.descent, widMax: metrics.widMax, leading: metrics.leading)
}

/// A black and white port has nowhere to keep it. A color port's chExtra is in
/// 4.12 fixed point, for each point of the text's size, so that it widens as
/// the text does.
@c @implementation
public func CharExtra(_ Extra: Int32) {
    guard let record = currentPort(), record.isColor else { return }
    // To the nearest, so that a whole number of pixels stays one.
    let unit = 16 * Double(characterSize(record))
    record.color.pointee.chExtra = Int16(clamping: Int((Double(Extra) / unit).rounded()))
}

/// The size text is drawn at: a TextSize of zero is 12 points.
private func characterSize(_ record: PortRef) -> Int16 { record.txSize > 0 ? record.txSize : 12 }

extension PortRef {
    /// What CharExtra adds to each character at the port's size.
    var characterExtra: GraphiteCore.Fixed {
        isColor ? GraphiteCore.Fixed(rawValue: Int32(color.pointee.chExtra) * 16 * Int32(characterSize(self))) : GraphiteCore.Fixed(rawValue: 0)
    }
}
