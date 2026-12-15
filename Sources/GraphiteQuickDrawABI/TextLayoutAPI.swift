// The calls that lay out a line of text in the current port's font, over
// GraphiteText's JustifiedText, and QuickDraw's text flags. The scaling
// factors stretch the positions, and text itself is drawn at its own size.

import CQuickDraw
import GraphiteCore
import Graphite2D
import GraphiteText

private func bytes(_ text: UnsafePointer<CChar>?, _ count: Int) -> [UInt8] {
    guard let text, count > 0 else { return [] }
    return Array(UnsafeRawBufferPointer(start: text, count: count))
}

/// A run of a program's text measured in the current port; nil with QDError
/// set without either.
private func justified(_ text: UnsafePointer<CChar>?, _ length: Int, _ slop: Int32, _ numer: CPoint, _ denom: CPoint) -> JustifiedText? {
    guard let text, length >= 0 else {
        fail()
        return nil
    }
    guard let record = currentPort() else { return nil }
    return JustifiedText(bytes(text, length), slop: GraphiteCore.Fixed(rawValue: slop), numerator: numer.h, denominator: denom.h,
                         port: enginePort(record), fonts: Fonts.registry)
}

/// `widthRemaining` is -1, a whole pixel, where the pixel isn't past the text.
@c @implementation
public func PixelToChar(_ textBuf: UnsafeMutablePointer<CChar>?, _ textLength: Int, _ slop: Int32, _ pixelWidth: Int32,
                        _ leadingEdge: UnsafeMutablePointer<QDStoredBoolean>?, _ widthRemaining: UnsafeMutablePointer<Int32>?,
                        _ styleRunPosition: Int16, _ numer: CQuickDraw.Point, _ denom: CQuickDraw.Point) -> Int16 {
    guard let line = justified(textBuf, textLength, slop, numer, denom) else { return 0 }
    let hit = line.hit(at: Double(pixelWidth) / 65536)
    leadingEdge?.pointee = QDStoredBoolean(hit.isLeading)
    widthRemaining?.pointee = hit.remaining.map { GraphiteCore.Fixed($0).rawValue } ?? -(1 << 16)
    return Int16(clamping: hit.offset)
}

/// `direction` picks a caret where text of two directions meets; there is one
/// here.
@c @implementation
public func CharToPixel(_ textBuf: UnsafeMutablePointer<CChar>?, _ textLength: Int, _ slop: Int32, _ offset: Int,
                        _ direction: Int16, _ styleRunPosition: Int16, _ numer: CQuickDraw.Point, _ denom: CQuickDraw.Point) -> Int16 {
    guard let line = justified(textBuf, textLength, slop, numer, denom) else { return 0 }
    return Int16(clamping: line.pixel(of: offset))
}

@c @implementation
public func MeasureJustified(_ textPtr: UnsafeMutablePointer<CChar>?, _ textLength: Int, _ slop: Int32,
                             _ charLocs: UnsafeMutablePointer<CChar>?, _ styleRunPosition: Int16, _ numer: CQuickDraw.Point,
                             _ denom: CQuickDraw.Point) {
    guard let charLocs, let line = justified(textPtr, textLength, slop, numer, denom) else { return fail() }
    for index in line.positions.indices {
        UnsafeMutableRawPointer(charLocs).storeBytes(of: Int16(clamping: line.pixel(of: index)), toByteOffset: index * 2, as: Int16.self)
    }
}

/// Draws each word through the port's text procedure, where MeasureJustified
/// puts it.
@c @implementation
public func DrawJustified(_ textPtr: UnsafeMutablePointer<CChar>?, _ textLength: Int, _ slop: Int32, _ styleRunPosition: Int16,
                          _ numer: CQuickDraw.Point, _ denom: CQuickDraw.Point) {
    guard let textPtr, let line = justified(textPtr, textLength, slop, numer, denom), let record = currentPort() else { return fail() }
    let start = record.pnLoc
    func move(to offset: Int) { record.pnLoc.h = start.h &+ Int16(clamping: line.pixel(of: offset)) }
    var word = 0
    for index in 0 ... line.bytes.count where index == line.bytes.count || line.bytes[index] == 0x20 {
        if index > word {
            move(to: word)
            drawText(Int16(clamping: index - word), textPtr + word)
        }
        word = index + 1
    }
    move(to: line.bytes.count)
}

@c @implementation
public func PortionLine(_ textPtr: UnsafeMutablePointer<CChar>?, _ textLen: Int, _ styleRunPosition: Int16,
                        _ numer: CQuickDraw.Point, _ denom: CQuickDraw.Point) -> Int32 {
    guard let record = currentPort() else { return 0 }
    return justifiedPortion(bytes(textPtr, textLen), size: characterSize(record), numerator: numer.h, denominator: denom.h).rawValue
}

@c @implementation
public func VisibleLength(_ textPtr: UnsafeMutablePointer<CChar>?, _ textLength: Int) -> Int {
    visibleLength(bytes(textPtr, textLength))
}

/// The characters to highlight for a selection: one range, as it was given,
/// and two that are empty, as text of one direction needs no more.
@c @implementation
public func HiliteText(_ textPtr: UnsafeMutablePointer<CChar>?, _ textLength: Int16, _ firstOffset: Int16, _ secondOffset: Int16,
                       _ offsets: UnsafeMutablePointer<OffPair>?) {
    guard let offsets else { return fail() }
    offsets[0] = OffPair(offFirst: firstOffset, offSecond: secondOffset)
    offsets[1] = OffPair(offFirst: 0, offSecond: 0)
    offsets[2] = OffPair(offFirst: 0, offSecond: 0)
}

/// Without a procedure every run reads left to right.
@c @implementation
public func GetFormatOrder(_ ordering: FormatOrderPtr?, _ firstFormat: Int16, _ lastFormat: Int16, _ lineRight: QDBoolean,
                           _ rlDirProc: StyleRunDirectionUPP?, _ dirParam: UnsafeMutablePointer<CChar>?) {
    guard let ordering else { return fail() }
    let order = formatOrder(from: firstFormat, to: lastFormat, lineIsRightToLeft: lineRight != boolean(false)) { format in
        rlDirProc.map { boolean($0(format, dirParam)) != boolean(false) } ?? false
    }
    for (index, format) in order.enumerated() {
        UnsafeMutableRawPointer(ordering).storeBytes(of: format, toByteOffset: index * 2, as: Int16.self)
    }
}

/// `textWidth` is the room left on the line, and comes back as what there is
/// after the run, or -1 pixel if the line breaks for want of it. `textOffset`
/// is not zero for a line's first run.
@c @implementation
public func StyledLineBreak(_ textPtr: UnsafeMutablePointer<CChar>?, _ textLen: Int32, _ textStart: Int32, _ textEnd: Int32,
                            _ flags: Int32, _ textWidth: UnsafeMutablePointer<Int32>?, _ textOffset: UnsafeMutablePointer<Int32>?) -> Int8 {
    guard let textWidth, let textOffset, let textPtr, textStart >= 0, textEnd >= textStart, textEnd <= textLen,
          let record = currentPort() else {
        fail()
        return LineBreakKind.overflow.rawValue
    }
    let found = enginePort(record).lineBreak(bytes(textPtr, Int(textLen)), from: Int(textStart), to: Int(textEnd),
                                             width: Double(textWidth.pointee) / 65536, isFirstRun: textOffset.pointee != 0,
                                             fonts: Fonts.registry)
    textOffset.pointee = Int32(found.offset)
    textWidth.pointee = found.remaining.map { GraphiteCore.Fixed($0).rawValue } ?? -(1 << 16)
    return found.kind.rawValue
}

// MARK: Cutting text short

/// The text cut to fit, and the result code for it; none of it, with an error,
/// where there is no room.
private func cut(_ text: [UInt8], _ width: Int16, _ truncWhere: Int16) -> (text: [UInt8], code: Int16) {
    guard let record = currentPort(),
          let short = enginePort(record).truncated(text, to: Int(width), middle: truncWhere & Int16(truncMiddle) != 0,
                                                   fonts: Fonts.registry) else { return ([], Int16(truncErr)) }
    return (short, Int16(short == text ? notTruncated : truncated))
}

@c @implementation
public func TruncString(_ width: Int16, _ theString: UnsafeMutablePointer<UInt8>?, _ truncWhere: Int16) -> Int16 {
    guard let theString else { return Int16(truncErr) }
    let result = cut(Array(UnsafeBufferPointer(start: theString + 1, count: Int(theString.pointee))), width, truncWhere)
    theString.pointee = UInt8(result.text.count)
    for (index, byte) in result.text.enumerated() { theString[index + 1] = byte }
    return result.code
}

@c @implementation
public func TruncText(_ width: Int16, _ textPtr: UnsafeMutablePointer<CChar>?, _ length: UnsafeMutablePointer<Int16>?,
                      _ truncWhere: Int16) -> Int16 {
    guard let textPtr, let length else { return Int16(truncErr) }
    let result = cut(bytes(textPtr, Int(length.pointee)), width, truncWhere)
    length.pointee = Int16(clamping: result.text.count)
    for (index, byte) in result.text.enumerated() { textPtr[index] = CChar(bitPattern: byte) }
    return result.code
}

// MARK: Drawing and bounds

@c @implementation
public func stdtext(_ count: Int16, _ textAddr: UnsafeRawPointer?, _ numer: UnsafePointer<CQuickDraw.Point>?,
                    _ denom: UnsafePointer<CQuickDraw.Point>?) {
    guard let textAddr, let numer, let denom else { return fail() }
    StdText(count, UnsafeMutableRawPointer(mutating: textAddr).assumingMemoryBound(to: CChar.self), numer.pointee, denom.pointee)
}

/// The text's width by the font's ascent and descent, around a pen at (0, 0).
@c @implementation
public func QDTextBounds(_ byteCount: Int16, _ textAddr: UnsafeRawPointer?, _ bounds: UnsafeMutablePointer<CQuickDraw.Rect>?) {
    guard let bounds, let record = currentPort() else { return fail() }
    bounds.pointee = CRect()
    guard let textAddr, byteCount > 0 else { return }
    let port = enginePort(record)
    let metrics = port.fontInfo(fonts: Fonts.registry)
    let text = Array(UnsafeRawBufferPointer(start: textAddr, count: Int(byteCount)))
    bounds.pointee = CRect(top: 0 &- metrics.ascent, left: 0, bottom: metrics.descent,
                           right: Int16(clamping: port.textWidth(macRoman: text, fonts: Fonts.registry)))
}

// MARK: Flags

/// How text would be drawn on Mac OS X. They are kept for a program to read
/// back; there is one way of drawing text here.
private enum TextFlags {
    nonisolated(unsafe) static var global: UInt32 = 0
    nonisolated(unsafe) static var isAntiAliased = false
    nonisolated(unsafe) static var smallestAntiAliased: Int16 = 0

    static let unchanged = UInt32.max
}

@c @implementation
public func QDSwapTextFlags(_ newFlags: UInt32) -> UInt32 {
    let old = TextFlags.global
    if newFlags != TextFlags.unchanged { TextFlags.global = newFlags & UInt32(kQDSupportedFlags) }
    succeed()
    return old
}

@c @implementation
public func SwapQDTextFlags(_ newFlags: UInt32) -> UInt32 { QDSwapTextFlags(newFlags) }

/// The current port's without one. A port has the global flags until it is
/// given its own.
@c @implementation
public func QDSwapPortTextFlags(_ port: CGrafPtr?, _ newFlags: UInt32) -> UInt32 {
    guard let target = port.map({ GrafPtr(OpaquePointer($0)) }) ?? CurrentPort.port else {
        fail()
        return 0
    }
    let old = PortExtras[target].textFlags ?? TextFlags.global
    if newFlags != TextFlags.unchanged { PortExtras[target].textFlags = newFlags & UInt32(kQDSupportedFlags) }
    succeed()
    return old
}

@c @implementation
public func SetAntiAliasedTextEnabled(_ iEnable: QDBoolean, _ iMinFontSize: Int16) -> Int32 {
    TextFlags.isAntiAliased = iEnable != boolean(false)
    TextFlags.smallestAntiAliased = iMinFontSize
    succeed()
    return 0
}

@c @implementation
public func IsAntiAliasedTextEnabled(_ oMinFontSize: UnsafeMutablePointer<Int16>?) -> QDBoolean {
    oMinFontSize?.pointee = TextFlags.smallestAntiAliased
    succeed()
    return boolean(TextFlags.isAntiAliased)
}
