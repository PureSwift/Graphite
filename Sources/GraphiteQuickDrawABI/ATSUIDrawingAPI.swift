// ATSUI's measuring, line breaks, carets, drawing and highlighting
// (ATSUnicodeDrawing.h): each call sets the layout's text (Typeset) and gives
// the typesetter's answer.

import CQuickDraw
import GraphiteCore
import GraphiteText
import Graphite2D

private func withText(_ layout: OpaquePointer?, _ body: (Typeset) throws(ATSUError) -> Void) -> Int32 {
    ATSUI.status { () throws(ATSUError) in try body(try Typeset(layout)) }
}

// MARK: Drawing and measuring

@c @implementation
public func ATSUDrawText(_ iTextLayout: OpaquePointer?, _ iLineOffset: UInt, _ iLineLength: UInt, _ iLocationX: Int32, _ iLocationY: Int32) -> Int32 {
    withText(iTextLayout) { set throws(ATSUError) in
        let characters = try set.characters(iLineOffset, iLineLength)
        let origin = place(iLocationX, iLocationY)
        painting { $0.draw(set.typesetter, characters: characters, origin: origin, inks: set.inks) }
    }
}

@c @implementation
public func ATSUGetUnjustifiedBounds(_ iTextLayout: OpaquePointer?, _ iLineStart: UInt, _ iLineLength: UInt, _ oTextBefore: UnsafeMutablePointer<Int32>?,
                                     _ oTextAfter: UnsafeMutablePointer<Int32>?, _ oAscent: UnsafeMutablePointer<Int32>?,
                                     _ oDescent: UnsafeMutablePointer<Int32>?) -> Int32 {
    withText(iTextLayout) { set throws(ATSUError) in
        let bounds = set.typesetter.bounds(of: try set.characters(iLineStart, iLineLength))
        oTextBefore?.pointee = fixed(bounds.before)
        oTextAfter?.pointee = fixed(bounds.after)
        oAscent?.pointee = fixed(bounds.ascent)
        oDescent?.pointee = fixed(bounds.descent)
    }
}

/// The name ATSUGetUnjustifiedBounds had first.
@c @implementation
public func ATSUMeasureText(_ iTextLayout: OpaquePointer?, _ iLineStart: UInt, _ iLineLength: UInt, _ oTextBefore: UnsafeMutablePointer<Int32>?,
                            _ oTextAfter: UnsafeMutablePointer<Int32>?, _ oAscent: UnsafeMutablePointer<Int32>?,
                            _ oDescent: UnsafeMutablePointer<Int32>?) -> Int32 {
    ATSUGetUnjustifiedBounds(iTextLayout, iLineStart, iLineLength, oTextBefore, oTextAfter, oAscent, oDescent)
}

/// The pixels ATSUDrawText would cover, of the one line; empty for no ink.
@c @implementation
public func ATSUMeasureTextImage(_ iTextLayout: OpaquePointer?, _ iLineOffset: UInt, _ iLineLength: UInt, _ iLocationX: Int32, _ iLocationY: Int32,
                                 _ oTextImageRect: UnsafeMutablePointer<CQuickDraw.Rect>?) -> Int32 {
    withText(iTextLayout) { set throws(ATSUError) in
        guard let oTextImageRect else { throw .parameter }
        let characters = set.typesetter.onFirstLine(try set.characters(iLineOffset, iLineLength))
        let origin = place(iLocationX, iLocationY)
        let y = Int(origin.y.rounded(.down)) - Int(set.baseline(of: characters.lowerBound))
        let ink = set.typesetter.inkBounds(of: characters, origin: (Int(origin.x.rounded(.down)), y))
        oTextImageRect.pointee = (ink ?? GraphiteCore.Rect(top: 0, left: 0, bottom: 0, right: 0)).c
    }
}

/// A trapezoid for each line; the count is all of them.
@c @implementation
public func ATSUGetGlyphBounds(_ iTextLayout: OpaquePointer?, _ iTextBasePointX: Int32, _ iTextBasePointY: Int32, _ iBoundsCharStart: UInt,
                               _ iBoundsCharLength: UInt, _ iTypeOfBounds: UInt16, _ iMaxNumberOfBounds: UInt,
                               _ oGlyphBounds: UnsafeMutablePointer<ATSTrapezoid>?, _ oActualNumberOfBounds: UnsafeMutablePointer<UInt>?) -> Int32 {
    withText(iTextLayout) { set throws(ATSUError) in
        guard iTypeOfBounds <= UInt16(kATSUseFractionalOrigins) else { throw .parameter }
        let found = set.typesetter.glyphBounds(of: try set.characters(iBoundsCharStart, iBoundsCharLength), origin: place(iTextBasePointX, iTextBasePointY),
                                               fractional: iTypeOfBounds == UInt16(kATSUseFractionalOrigins))
        fill(oGlyphBounds, iMaxNumberOfBounds, with: found.map(trapezoid))
        oActualNumberOfBounds?.pointee = UInt(found.count)
    }
}

private func trapezoid(_ found: ATSUTypesetter.Trapezoid) -> ATSTrapezoid {
    func corner(_ x: Double, _ y: Double) -> QDFixedPoint { QDFixedPoint(x: fixed(x), y: fixed(y)) }
    return ATSTrapezoid(upperLeft: corner(found.upperLeft.x, found.upperLeft.y), upperRight: corner(found.upperRight.x, found.upperRight.y),
                        lowerRight: corner(found.lowerRight.x, found.lowerRight.y), lowerLeft: corner(found.lowerLeft.x, found.lowerLeft.y))
}

// MARK: Line breaks

@c @implementation
public func ATSUBatchBreakLines(_ iTextLayout: OpaquePointer?, _ iRangeStart: UInt, _ iRangeLength: UInt, _ iLineWidth: Int32,
                                _ oBreakCount: UnsafeMutablePointer<UInt>?) -> Int32 {
    withText(iTextLayout) { set throws(ATSUError) in
        let range = try set.characters(iRangeStart, iRangeLength)
        let offset = UInt32(truncatingIfNeeded: iRangeStart), length = UInt32(truncatingIfNeeded: iRangeLength)
        let kept = try set.layout.keptBreaks(offset: offset, length: length)
        let breaks = set.typesetter.batchBreaks(in: range, width: set.width(iLineWidth, line: range.lowerBound), kept: kept)
        var layout = set.layout
        let result = try layout.batchBreaks(breaks, offset: offset, length: length)
        ATSUI.layouts[ATSUI.key(iTextLayout)] = layout
        oBreakCount?.pointee = UInt(result.count)
    }
}

/// A break in a word is given, and kATSULineBreakInWord.
@c @implementation
public func ATSUBreakLine(_ iTextLayout: OpaquePointer?, _ iLineStart: UInt, _ iLineWidth: Int32, _ iUseAsSoftLineBreak: QDBoolean,
                          _ oLineBreak: UnsafeMutablePointer<UInt>?) -> Int32 {
    withText(iTextLayout) { set throws(ATSUError) in
        let start = try set.offset(iLineStart)
        let found = set.typesetter.breakLine(from: start, width: set.width(iLineWidth, line: start))
        if iUseAsSoftLineBreak != boolean(false), found.offset > start, found.offset < set.text.end {
            _ = ATSUSetSoftLineBreak(iTextLayout, UInt(found.offset))
        }
        oLineBreak?.pointee = UInt(found.offset)
        if found.inWord { throw .lineBreakInWord }
    }
}

@c @implementation
public func ATSUSetSoftLineBreak(_ iTextLayout: OpaquePointer?, _ iLineBreak: UInt) -> Int32 {
    ATSUI.change(layout: iTextLayout) { layout throws(ATSUError) in
        guard let offset = UInt32(exactly: iLineBreak) else { throw .invalidTextRange }
        try layout.setSoftBreak(at: offset)
    }
}

@c @implementation
public func ATSUGetSoftLineBreaks(_ iTextLayout: OpaquePointer?, _ iRangeStart: UInt, _ iRangeLength: UInt, _ iMaximumBreaks: UInt,
                                  _ oBreaks: UnsafeMutablePointer<UInt>?, _ oBreakCount: UnsafeMutablePointer<UInt>?) -> Int32 {
    ATSUI.status { () throws(ATSUError) in
        let found = try ATSUI.layout(iTextLayout).softBreaks(offset: UInt32(truncatingIfNeeded: iRangeStart), length: UInt32(truncatingIfNeeded: iRangeLength))
        fill(oBreaks, iMaximumBreaks, with: found.map { UInt($0) })
        oBreakCount?.pointee = UInt(found.count)
    }
}

@c @implementation
public func ATSUClearSoftLineBreaks(_ iTextLayout: OpaquePointer?, _ iRangeStart: UInt, _ iRangeLength: UInt) -> Int32 {
    ATSUI.change(layout: iTextLayout) { layout throws(ATSUError) in
        try layout.clearSoftBreaks(offset: UInt32(truncatingIfNeeded: iRangeStart), length: UInt32(truncatingIfNeeded: iRangeLength))
    }
}

// MARK: Highlighting

/// Puts the region a highlight of the characters covers in a handle; false,
/// and the handle as it was, for no characters.
private func highlight(_ set: Typeset, _ x: Int32, _ y: Int32, _ offset: UInt, _ length: UInt, in region: RgnHandle) throws(ATSUError) -> Bool {
    let rects = set.typesetter.highlight(of: try set.characters(offset, length), origin: place(x, y))
    guard !rects.isEmpty else { return false }
    RegionStorage.store(rects.reduce(Graphite2D.Region()) { $0.union(Graphite2D.Region(rect: $1)) }, in: region)
    return true
}

private func withHighlight(_ layout: OpaquePointer?, _ x: Int32, _ y: Int32, _ offset: UInt, _ length: UInt, _ draw: (Typeset, RgnHandle) -> Void) -> Int32 {
    withText(layout) { set throws(ATSUError) in
        guard let region = NewRgn() else { return }
        defer { DisposeRgn(region) }
        if try highlight(set, x, y, offset, length, in: region) { draw(set, region) }
    }
}

/// kRedrawHighlighting needs what to draw the text on.
@c @implementation
public func ATSUSetHighlightingMethod(_ iTextLayout: OpaquePointer?, _ iMethod: UInt32, _ iUnhighlightData: UnsafePointer<ATSUUnhighlightData>?) -> Int32 {
    ATSUI.status { () throws(ATSUError) in
        _ = try ATSUI.layout(iTextLayout)
        let key = ATSUI.key(iTextLayout)
        if iMethod == UInt32(kInvertHighlighting) {
            ATSUI.backgrounds[key] = nil
            return
        }
        guard iMethod == UInt32(kRedrawHighlighting), let data = iUnhighlightData?.pointee else { throw .parameter }
        switch Int(data.dataType) {
        case Int(kATSUBackgroundColor):
            let color = data.unhighlightData.backgroundColor
            func whole(_ value: Float) -> UInt16 { UInt16((min(1, max(0, value)) * 65535).rounded()) }
            ATSUI.backgrounds[key] = .color(.init(red: whole(color.red), green: whole(color.green), blue: whole(color.blue)))
        case Int(kATSUBackgroundCallback):
            guard let routine = data.unhighlightData.backgroundUPP else { throw .parameter }
            ATSUI.backgrounds[key] = .routine(routine)
        default: throw .parameter
        }
    }
}

@c @implementation
public func ATSUHighlightText(_ iTextLayout: OpaquePointer?, _ iTextBasePointX: Int32, _ iTextBasePointY: Int32, _ iHighlightStart: UInt,
                              _ iHighlightLength: UInt) -> Int32 {
    withHighlight(iTextLayout, iTextBasePointX, iTextBasePointY, iHighlightStart, iHighlightLength) { InvertRgn($1) }
}

/// Inverts the characters again, or draws the background and them anew. A
/// background procedure's true has ATSUI draw the text, false that it has.
@c @implementation
public func ATSUUnhighlightText(_ iTextLayout: OpaquePointer?, _ iTextBasePointX: Int32, _ iTextBasePointY: Int32, _ iHighlightStart: UInt,
                                _ iHighlightLength: UInt) -> Int32 {
    withHighlight(iTextLayout, iTextBasePointX, iTextBasePointY, iHighlightStart, iHighlightLength) { set, region in
        guard let background = ATSUI.backgrounds[ATSUI.key(iTextLayout)] else { return InvertRgn(region) }
        switch background {
        case .color(let color): erase(region, in: color)
        case .routine(let routine):
            guard let characters = try? set.characters(iHighlightStart, iHighlightLength) else { return }
            var areas = set.typesetter.glyphBounds(of: characters, origin: place(iTextBasePointX, iTextBasePointY), fractional: true).map(trapezoid)
            let count = UInt(areas.count)
            guard boolean(routine(iTextLayout, UInt(characters.lowerBound), UInt(characters.count), &areas, count)) != boolean(false) else { return }
        }
        _ = ATSUDrawText(iTextLayout, iHighlightStart, iHighlightLength, iTextBasePointX, iTextBasePointY)
    }
}

/// Erases in a color, the port's own background color kept.
private func erase(_ region: RgnHandle, in color: Graphite2D.RGBColor) {
    var old = CQuickDraw.RGBColor(), new = CQuickDraw.RGBColor(red: color.red, green: color.green, blue: color.blue)
    GetBackColor(&old)
    RGBBackColor(&new)
    EraseRgn(region)
    RGBBackColor(&old)
}

/// A highlight in a window that isn't active is its outline.
@c @implementation
public func ATSUHighlightInactiveText(_ iTextLayout: OpaquePointer?, _ iTextBasePointX: Int32, _ iTextBasePointY: Int32, _ iHighlightStart: UInt,
                                      _ iHighlightLength: UInt) -> Int32 {
    withHighlight(iTextLayout, iTextBasePointX, iTextBasePointY, iHighlightStart, iHighlightLength) { FrameRgn($1) }
}

/// No characters leave the region as it was.
@c @implementation
public func ATSUGetTextHighlight(_ iTextLayout: OpaquePointer?, _ iTextBasePointX: Int32, _ iTextBasePointY: Int32, _ iHighlightStart: UInt,
                                 _ iHighlightLength: UInt, _ oHighlightRegion: RgnHandle?) -> Int32 {
    withText(iTextLayout) { set throws(ATSUError) in
        guard let oHighlightRegion else { throw .parameter }
        _ = try highlight(set, iTextBasePointX, iTextBasePointY, iHighlightStart, iHighlightLength, in: oHighlightRegion)
    }
}

// MARK: Carets

private func movement(_ type: UInt16) throws(ATSUError) -> ATSUTypesetter.CursorMovement {
    guard let found = ATSUTypesetter.CursorMovement(rawValue: type) else { throw .parameter }
    return found
}

/// Left to right, a caret is never split: both are the same.
private func give(_ caret: ATSUTypesetter.Caret, _ main: UnsafeMutablePointer<ATSUCaret>?, _ second: UnsafeMutablePointer<ATSUCaret>?,
                  _ isSplit: UnsafeMutablePointer<QDStoredBoolean>?) {
    let caret = ATSUCaret(fX: fixed(caret.x), fY: fixed(caret.y), fDeltaX: fixed(caret.deltaX), fDeltaY: fixed(caret.deltaY))
    main?.pointee = caret
    second?.pointee = caret
    isSplit?.pointee = QDStoredBoolean(false)
}

private func give(_ hit: ATSUTypesetter.Hit, _ primary: UnsafeMutablePointer<UInt>?, _ isLeading: UnsafeMutablePointer<QDStoredBoolean>?,
                  _ secondary: UnsafeMutablePointer<UInt>?) {
    primary?.pointee = UInt(hit.primary)
    isLeading?.pointee = QDStoredBoolean(hit.isLeading)
    secondary?.pointee = UInt(hit.secondary)
}

/// The primary offset comes in as one on the line the point is on.
@c @implementation
public func ATSUPositionToOffset(_ iTextLayout: OpaquePointer?, _ iLocationX: Int32, _ iLocationY: Int32, _ ioPrimaryOffset: UnsafeMutablePointer<UInt>?,
                                 _ oIsLeading: UnsafeMutablePointer<QDStoredBoolean>?, _ oSecondaryOffset: UnsafeMutablePointer<UInt>?) -> Int32 {
    withText(iTextLayout) { set throws(ATSUError) in
        let y = set.baseline(of: ioPrimaryOffset.map { Int(clamping: $0.pointee) } ?? 0)
        give(set.typesetter.hit(x: points(iLocationX), y: y), ioPrimaryOffset, oIsLeading, oSecondaryOffset)
    }
}

@c @implementation
public func ATSUPositionToCursorOffset(_ iTextLayout: OpaquePointer?, _ iLocationX: Int32, _ iLocationY: Int32, _ iMovementType: UInt16,
                                       _ ioPrimaryOffset: UnsafeMutablePointer<UInt>?, _ oIsLeading: UnsafeMutablePointer<QDStoredBoolean>?,
                                       _ oSecondaryOffset: UnsafeMutablePointer<UInt>?) -> Int32 {
    withText(iTextLayout) { set throws(ATSUError) in
        let y = set.baseline(of: ioPrimaryOffset.map { Int(clamping: $0.pointee) } ?? 0)
        give(set.typesetter.hit(x: points(iLocationX), y: y, movement: try movement(iMovementType)), ioPrimaryOffset, oIsLeading, oSecondaryOffset)
    }
}

@c @implementation
public func ATSUOffsetToPosition(_ iTextLayout: OpaquePointer?, _ iOffset: UInt, _ iIsLeading: QDBoolean, _ oMainCaret: UnsafeMutablePointer<ATSUCaret>?,
                                 _ oSecondCaret: UnsafeMutablePointer<ATSUCaret>?, _ oCaretIsSplit: UnsafeMutablePointer<QDStoredBoolean>?) -> Int32 {
    withText(iTextLayout) { set throws(ATSUError) in
        give(set.typesetter.caret(at: try set.offset(iOffset)), oMainCaret, oSecondCaret, oCaretIsSplit)
    }
}

@c @implementation
public func ATSUOffsetToCursorPosition(_ iTextLayout: OpaquePointer?, _ iOffset: UInt, _ iIsLeading: QDBoolean, _ iMovementType: UInt16,
                                       _ oMainCaret: UnsafeMutablePointer<ATSUCaret>?, _ oSecondCaret: UnsafeMutablePointer<ATSUCaret>?,
                                       _ oCaretIsSplit: UnsafeMutablePointer<QDStoredBoolean>?) -> Int32 {
    withText(iTextLayout) { set throws(ATSUError) in
        _ = try movement(iMovementType)
        give(set.typesetter.caret(at: try set.offset(iOffset)), oMainCaret, oSecondCaret, oCaretIsSplit)
    }
}

// MARK: Cursor movement

private func move(_ layout: OpaquePointer?, _ old: UInt, _ type: UInt16, _ new: UnsafeMutablePointer<UInt>?, forward: Bool) -> Int32 {
    withText(layout) { set throws(ATSUError) in
        let movement = try movement(type), from = try set.offset(old)
        guard let new else { throw .parameter }
        new.pointee = UInt(forward ? set.typesetter.next(after: from, movement: movement) : set.typesetter.previous(before: from, movement: movement))
    }
}

@c @implementation
public func ATSUNextCursorPosition(_ iTextLayout: OpaquePointer?, _ iOldOffset: UInt, _ iMovementType: UInt16, _ oNewOffset: UnsafeMutablePointer<UInt>?) -> Int32 {
    move(iTextLayout, iOldOffset, iMovementType, oNewOffset, forward: true)
}

@c @implementation
public func ATSUPreviousCursorPosition(_ iTextLayout: OpaquePointer?, _ iOldOffset: UInt, _ iMovementType: UInt16, _ oNewOffset: UnsafeMutablePointer<UInt>?) -> Int32 {
    move(iTextLayout, iOldOffset, iMovementType, oNewOffset, forward: false)
}

/// Text runs left to right, so that rightward is next.
@c @implementation
public func ATSURightwardCursorPosition(_ iTextLayout: OpaquePointer?, _ iOldOffset: UInt, _ iMovementType: UInt16, _ oNewOffset: UnsafeMutablePointer<UInt>?) -> Int32 {
    move(iTextLayout, iOldOffset, iMovementType, oNewOffset, forward: true)
}

@c @implementation
public func ATSULeftwardCursorPosition(_ iTextLayout: OpaquePointer?, _ iOldOffset: UInt, _ iMovementType: UInt16, _ oNewOffset: UnsafeMutablePointer<UInt>?) -> Int32 {
    move(iTextLayout, iOldOffset, iMovementType, oNewOffset, forward: false)
}
