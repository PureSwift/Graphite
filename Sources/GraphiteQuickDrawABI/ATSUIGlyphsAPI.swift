// ATSUI's glyphs (ATSUnicodeGlyphs.h), and styles as a stream of bytes
// (ATSUnicodeFlattening.h).

import CQuickDraw
import GraphiteCore
import GraphiteText

// MARK: Metrics

private func glyphs(of style: OpaquePointer?) throws(ATSUError) -> (glyphs: SfntGlyphs?, size: Double, face: any FontFace) {
    let found = ATSUI.font(of: try ATSUI.style(style))
    return (SfntGlyphs { found.face.table($0) }, found.size, found.face)
}

/// The glyph IDs of an array whose items are `stride` bytes apart; 0 is next
/// to each other.
private func glyphIDs(_ count: UInt, _ array: UnsafePointer<UInt16>?, _ stride: UInt) -> [UInt16] {
    guard let array else { return [] }
    let step = stride == 0 ? 2 : Int(clamping: stride)
    return (0 ..< Int(clamping: count)).map { UnsafeRawPointer(array).loadUnaligned(fromByteOffset: $0 * step, as: UInt16.self) }
}

private func across(_ x: Double) -> QDFloatPoint { QDFloatPoint(x: Float(x), y: 0) }

/// A glyph the font hasn't is as wide as nothing.
@c @implementation
public func ATSUGlyphGetIdealMetrics(_ iATSUStyle: OpaquePointer?, _ iNumOfGlyphs: UInt, _ iGlyphIDs: UnsafeMutablePointer<UInt16>?, _ iInputOffset: UInt,
                                     _ oIdealMetrics: UnsafeMutablePointer<ATSGlyphIdealMetrics>?) -> Int32 {
    ATSUI.status { () throws(ATSUError) in
        let font = try glyphs(of: iATSUStyle)
        guard iNumOfGlyphs == 0 || (iGlyphIDs != nil && oIdealMetrics != nil) else { throw .parameter }
        fill(oIdealMetrics, iNumOfGlyphs, with: glyphIDs(iNumOfGlyphs, iGlyphIDs, iInputOffset).map { glyph in
            let found = font.glyphs?.idealMetrics(glyph, size: font.size)
            return ATSGlyphIdealMetrics(advance: across(found?.advance ?? 0), sideBearing: across(found?.sideBearing ?? 0),
                                        otherSideBearing: across(found?.otherSideBearing ?? 0))
        })
    }
}

@c @implementation
public func ATSUGlyphGetScreenMetrics(_ iATSUStyle: OpaquePointer?, _ iNumOfGlyphs: UInt, _ iGlyphIDs: UnsafeMutablePointer<UInt16>?, _ iInputOffset: UInt,
                                      _ iForcingAntiAlias: QDBoolean, _ iAntiAliasSwitch: QDBoolean,
                                      _ oScreenMetrics: UnsafeMutablePointer<ATSGlyphScreenMetrics>?) -> Int32 {
    ATSUI.status { () throws(ATSUError) in
        let font = try glyphs(of: iATSUStyle)
        guard iNumOfGlyphs == 0 || (iGlyphIDs != nil && oScreenMetrics != nil) else { throw .parameter }
        fill(oScreenMetrics, iNumOfGlyphs, with: glyphIDs(iNumOfGlyphs, iGlyphIDs, iInputOffset).map { glyph in
            guard let found = font.glyphs?.screenMetrics(glyph, size: font.size, wholePixels: true) else { return ATSGlyphScreenMetrics() }
            return ATSGlyphScreenMetrics(deviceAdvance: across(Double(found.advance)), topLeft: QDFloatPoint(x: Float(found.left), y: Float(found.top)),
                                         height: UInt32(found.height), width: UInt32(found.width), sideBearing: across(Double(found.sideBearing)),
                                         otherSideBearing: across(Double(found.otherSideBearing)))
        })
    }
}

// MARK: Outlines

@c @implementation
public func ATSUGetNativeCurveType(_ iATSUStyle: OpaquePointer?, _ oCurveType: UnsafeMutablePointer<UInt16>?) -> Int32 {
    ATSUI.status { () throws(ATSUError) in
        let face = try glyphs(of: iATSUStyle).face
        let isCubic = face.table("glyf") == nil && face.table("CFF ") != nil
        oCurveType?.pointee = UInt16(isCubic ? kATSCubicCurveType : kATSQuadCurveType)
    }
}

private func outlines(_ style: OpaquePointer?, _ glyph: UInt16) throws(ATSUError) -> [SfntGlyphs.Outline] {
    let font = try glyphs(of: style)
    guard let found = font.glyphs?.outlines(glyph, size: font.size) else { throw .invalidFont }
    return found
}

private func point(_ position: SfntGlyphs.Outline.Position) -> QDFloatPoint { QDFloatPoint(x: Float(position.x), y: Float(position.y)) }

/// Runs the steps until one gives a status that isn't 0.
private func first(_ steps: () -> Int32...) -> Int32 {
    for step in steps {
        let status = step()
        if status != 0 { return status }
    }
    return 0
}

private func each<Item>(_ items: [Item], _ body: (Item) -> Int32) -> Int32 {
    for item in items {
        let status = body(item)
        if status != 0 { return status }
    }
    return 0
}

/// A procedure's status other than 0 ends the outline, and is the result.
@c @implementation
public func ATSUGlyphGetQuadraticPaths(_ iATSUStyle: OpaquePointer?, _ iGlyphID: UInt16, _ iNewPathProc: ATSQuadraticNewPathUPP?,
                                       _ iLineProc: ATSQuadraticLineUPP?, _ iCurveProc: ATSQuadraticCurveUPP?,
                                       _ iClosePathProc: ATSQuadraticClosePathUPP?, _ iCallbackDataPtr: UnsafeMutableRawPointer?,
                                       _ oCallbackResult: UnsafeMutablePointer<Int32>?) -> Int32 {
    ATSUI.status { () throws(ATSUError) in
        let outlines = try outlines(iATSUStyle, iGlyphID)
        guard let iNewPathProc, let iLineProc, let iCurveProc, let iClosePathProc else { throw .parameter }
        let status = each(outlines) { outline in
            first({ iNewPathProc(iCallbackDataPtr) }, {
                each(outline.segments) { segment in
                    var start = point(segment.start), end = point(segment.end)
                    guard let control = segment.control else { return iLineProc(&start, &end, iCallbackDataPtr) }
                    var through = point(control)
                    return iCurveProc(&start, &through, &end, iCallbackDataPtr)
                }
            }, { iClosePathProc(iCallbackDataPtr) })
        }
        oCallbackResult?.pointee = status
    }
}

/// Each quadratic curve is the cubic one of the same shape.
@c @implementation
public func ATSUGlyphGetCubicPaths(_ iATSUStyle: OpaquePointer?, _ iGlyphID: UInt16, _ iMoveToProc: ATSCubicMoveToUPP?, _ iLineToProc: ATSCubicLineToUPP?,
                                   _ iCurveToProc: ATSCubicCurveToUPP?, _ iClosePathProc: ATSCubicClosePathUPP?,
                                   _ iCallbackDataPtr: UnsafeMutableRawPointer?, _ oCallbackResult: UnsafeMutablePointer<Int32>?) -> Int32 {
    ATSUI.status { () throws(ATSUError) in
        let outlines = try outlines(iATSUStyle, iGlyphID)
        guard let iMoveToProc, let iLineToProc, let iCurveToProc, let iClosePathProc else { throw .parameter }
        let status = each(outlines) { outline in
            first({
                var start = point(outline.start)
                return iMoveToProc(&start, iCallbackDataPtr)
            }, {
                each(outline.segments) { segment in
                    var end = point(segment.end)
                    guard let controls = segment.cubicControls else { return iLineToProc(&end, iCallbackDataPtr) }
                    var one = point(controls.0), two = point(controls.1)
                    return iCurveToProc(&one, &two, &end, iCallbackDataPtr)
                }
            }, { iClosePathProc(iCallbackDataPtr) })
        }
        oCallbackResult?.pointee = status
    }
}

/// With no buffer, the size the paths take.
@c @implementation
public func ATSUGlyphGetCurvePaths(_ iATSUStyle: OpaquePointer?, _ iGlyphID: UInt16, _ ioBufferSize: UnsafeMutablePointer<UInt>?,
                                   _ oPaths: UnsafeMutablePointer<ATSUCurvePaths>?) -> Int32 {
    ATSUI.status { () throws(ATSUError) in
        let font = try glyphs(of: iATSUStyle)
        guard let ioBufferSize else { throw .parameter }
        guard let bytes = font.glyphs?.curvePaths(iGlyphID, size: font.size, bigEndian: ATSUI.format.bigEndian) else { throw .invalidFont }
        let capacity = ioBufferSize.pointee
        ioBufferSize.pointee = UInt(bytes.count)
        guard let oPaths else { return }
        guard capacity >= UInt(bytes.count) else { throw .parameter }
        UnsafeMutableRawPointer(oPaths).copyMemory(from: bytes, byteCount: bytes.count)
    }
}

// MARK: Glyphs of a layout

/// With no array, the size it takes; one too small is an error.
@c @implementation
public func ATSUGetGlyphInfo(_ iTextLayout: OpaquePointer?, _ iLineStart: UInt, _ iLineLength: UInt, _ ioBufferSize: UnsafeMutablePointer<UInt>?,
                             _ oGlyphInfoPtr: UnsafeMutablePointer<ATSUGlyphInfoArray>?) -> Int32 {
    ATSUI.status { () throws(ATSUError) in
        let set = try Typeset(iTextLayout)
        guard let ioBufferSize else { throw .parameter }
        let found = set.typesetter.glyphInfo(of: try set.characters(iLineStart, iLineLength))
        let needed = UInt(glyphsStart + found.count * MemoryLayout<ATSUGlyphInfo>.stride)
        guard let oGlyphInfoPtr else { return ioBufferSize.pointee = needed }
        guard ioBufferSize.pointee >= needed else { throw .bufferTooSmall }
        ioBufferSize.pointee = needed
        oGlyphInfoPtr.pointer(to: \.layout)?.pointee = iTextLayout
        oGlyphInfoPtr.pointer(to: \.numGlyphs)?.pointee = UInt(found.count)
        let runs = set.layout.runs
        fill(entries(oGlyphInfoPtr), UInt(found.count), with: found.map { glyph in
            let style = (runs.first { $0.start <= glyph.offset && glyph.offset < $0.end } ?? runs.last)?.style
            return ATSUGlyphInfo(glyphID: glyph.glyphID, reserved: 0, layoutFlags: glyph.flags, charIndex: UInt(glyph.offset),
                                 style: OpaquePointer(bitPattern: style ?? 0), deltaY: 0, idealX: Float(glyph.idealX),
                                 screenX: Int16(clamping: glyph.screenX), caretX: Int16(clamping: glyph.caretX))
        })
    }
}

private let glyphsStart = MemoryLayout<ATSUGlyphInfoArray>.size - MemoryLayout<ATSUGlyphInfo>.size

private func entries(_ info: UnsafeMutablePointer<ATSUGlyphInfoArray>) -> UnsafeMutablePointer<ATSUGlyphInfo> {
    (UnsafeMutableRawPointer(info) + glyphsStart).assumingMemoryBound(to: ATSUGlyphInfo.self)
}

/// Draws the characters the glyphs are of: a glyph the program changed is
/// drawn as the layout has it.
@c @implementation
public func ATSUDrawGlyphInfo(_ iGlyphInfoArray: UnsafeMutablePointer<ATSUGlyphInfoArray>?, _ iLocation: QDFloatPoint) -> Int32 {
    guard let iGlyphInfoArray else { return ATSUI.parameter }
    let offsets = items(UnsafePointer(entries(iGlyphInfoArray)), iGlyphInfoArray.pointee.numGlyphs).map(\.charIndex)
    guard let first = offsets.min(), let last = offsets.max() else { return 0 }
    return ATSUDrawText(iGlyphInfoArray.pointee.layout, first, last - first + 1, fixed(Double(iLocation.x)), fixed(Double(iLocation.y)))
}

// MARK: Streams

/// A font's full name, its Macintosh one if it has it.
private func fullName(_ font: UInt32) -> [UInt8]? {
    let names = ATSUI.installed.names(font)
    return names?.find(code: 4, platform: 1)?.record.bytes ?? names?.find(code: 4).map { Array($0.record.text.utf8) }
}

private func font(_ name: ATSUFlattenedFontName) -> UInt32? {
    ATSUI.installed.font(named: name.name, code: name.code, platform: name.platform, script: name.script, language: name.language)
        ?? ATSUI.installed.font(named: name.name, code: name.code)
}

/// With no buffer, the size of the stream.
@c @implementation
public func ATSUFlattenStyleRunsToStream(_ iStreamFormat: UInt32, _ iFlattenOptions: UInt32, _ iNumberOfRunInfo: UInt,
                                         _ iRunInfoArray: UnsafePointer<ATSUStyleRunInfo>?, _ iNumberOfStyleObjects: UInt,
                                         _ iStyleArray: UnsafePointer<OpaquePointer?>?, _ iStreamBufferSize: UInt,
                                         _ oStreamBuffer: UnsafeMutableRawPointer?, _ oActualStreamBufferSize: UnsafeMutablePointer<UInt>?) -> Int32 {
    ATSUI.status { () throws(ATSUError) in
        guard iStreamFormat == ATSUStyledText.format else { throw .unsupportedStreamFormat }
        guard iNumberOfRunInfo == 0 || iRunInfoArray != nil, iNumberOfStyleObjects == 0 || iStyleArray != nil else { throw .parameter }
        let runs = items(iRunInfoArray, iNumberOfRunInfo).map {
            ATSUStyledText.Run(length: UInt32(truncatingIfNeeded: $0.runLength), style: UInt32(truncatingIfNeeded: $0.styleObjectIndex))
        }
        var styles: [ATSUI.Style] = []
        for object in items(iStyleArray, iNumberOfStyleObjects) {
            guard let style = ATSUI.styles[ATSUI.key(object)] else { throw .invalidStyle }
            styles.append(style)
        }
        let bytes = ATSUStyledText.flatten(runs: runs, styles: styles, format: ATSUI.format, fontName: fullName)
        oActualStreamBufferSize?.pointee = UInt(bytes.count)
        guard let oStreamBuffer else { return }
        guard iStreamBufferSize >= UInt(bytes.count) else { throw .streamBufferTooSmall }
        oStreamBuffer.copyMemory(from: bytes, byteCount: bytes.count)
    }
}

/// The program's styles become the stream's.
@c @implementation
public func ATSUUnflattenStyleRunsFromStream(_ iStreamFormat: UInt32, _ iUnflattenOptions: UInt32, _ iStreamBufferSize: UInt,
                                             _ iStreamBuffer: UnsafeRawPointer?, _ iNumberOfRunInfo: UInt, _ iNumberOfStyleObjects: UInt,
                                             _ oRunInfoArray: UnsafeMutablePointer<ATSUStyleRunInfo>?,
                                             _ oStyleArray: UnsafeMutablePointer<OpaquePointer?>?,
                                             _ oActualNumberOfRunInfo: UnsafeMutablePointer<UInt>?,
                                             _ oActualNumberOfStyleObjects: UnsafeMutablePointer<UInt>?) -> Int32 {
    ATSUI.status { () throws(ATSUError) in
        guard iStreamFormat == ATSUStyledText.format else { throw .unsupportedStreamFormat }
        guard let iStreamBuffer else { throw .parameter }
        let bytes = Array(UnsafeRawBufferPointer(start: iStreamBuffer, count: Int(clamping: iStreamBufferSize)))
        let found = try ATSUStyledText.unflatten(bytes, format: ATSUI.format, font: font)
        fill(oRunInfoArray, iNumberOfRunInfo, with: found.runs.map { ATSUStyleRunInfo(runLength: UInt($0.length), styleObjectIndex: UInt($0.style)) })
        for (object, style) in zip(items(oStyleArray.map { UnsafePointer($0) }, iNumberOfStyleObjects), found.styles) {
            _ = try ATSUI.style(object)
            ATSUI.styles[ATSUI.key(object)] = style
        }
        oActualNumberOfRunInfo?.pointee = UInt(found.runs.count)
        oActualNumberOfStyleObjects?.pointee = UInt(found.styles.count)
    }
}

/// What ATSUCopyToHandle puts in the handle.
@c @implementation
public func GraphiteATSUCopyStyleData(_ style: OpaquePointer?, _ buffer: UnsafeMutableRawPointer?, _ capacity: UInt,
                                      _ size: UnsafeMutablePointer<UInt>?) -> Int32 {
    ATSUI.status { () throws(ATSUError) in
        let bytes = try ATSUI.style(style).handleBytes(format: ATSUI.format, fontName: fullName)
        size?.pointee = UInt(bytes.count)
        guard let buffer else { return }
        guard capacity >= UInt(bytes.count) else { throw .bufferTooSmall }
        buffer.copyMemory(from: bytes, byteCount: bytes.count)
    }
}

/// The style becomes the one ATSUCopyToHandle's bytes are of.
@c @implementation
public func GraphiteATSUPasteStyleData(_ style: OpaquePointer?, _ data: UnsafeRawPointer?, _ size: UInt) -> Int32 {
    guard let data else { return ATSUI.parameter }
    let bytes = Array(UnsafeRawBufferPointer(start: data, count: Int(clamping: size)))
    return ATSUI.change(style: style) { style throws(ATSUError) in try style.paste(handle: bytes, format: ATSUI.format, font: font) }
}
