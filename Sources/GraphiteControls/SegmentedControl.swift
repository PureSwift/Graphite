// A segmented view as a control: a row of buttons, its segments, that are
// numbered from 1. A segment's number is its part, and the control's value
// is the number of the radio segment that is on.

import GraphiteCore
import Graphite2D
import GraphiteAppearance
import GraphiteText
import GraphiteViews

public extension Control {

    /// How far a segment goes past what is in it on each side, its frame
    /// included. Our choice, as is the height: Mac OS X draws its own.
    private static let segmentMargin = 8
    private static let segmentHeight = 20
    /// The room between a segment's picture and its label.
    private static let pictureGap = 4

    /// A port with the control's text settings, to measure text with.
    private var measuringPort: Port {
        let port = Port(pixels: PixelBuffer(bounds: Rect(top: 0, left: 0, bottom: 1, right: 1), format: .argb32))
        port.text = fontStyle.textSettings
        return port
    }

    /// HISegmentedViewGetSegmentContentWidth: the width a program gave a
    /// segment, or that of its label and picture. 0 for one there isn't.
    func segmentContentWidth(_ number: Int, fonts: FontRegistry? = nil) -> Double {
        guard let segment = segments[number] else { return 0 }
        if let given = segment.contentWidth { return max(0, given) }
        return Double(naturalWidth(of: segment, number, in: measuringPort, fonts: fonts ?? Control.titleFonts))
    }

    private func naturalWidth(of segment: Segments.Segment, _ number: Int, in port: Port, fonts: FontRegistry) -> Int {
        let label = Self.bytes(of: segment.label)
        let words = label.isEmpty ? 0 : port.textWidth(macRoman: label, fonts: fonts)
        let graphic = graphicWidth(number)
        return graphic == 0 ? words : graphic + (words == 0 ? 0 : words + Self.pictureGap)
    }

    /// The width of a segment's picture or graphic, 0 for none.
    private func graphicWidth(_ number: Int) -> Int {
        if let picture = segmentPictures[number] { return Int(picture.frame.width) }
        guard let graphic = partGraphics[number] else { return 0 }
        // The height between a segment's frames, and any width.
        return Int(graphic.size(Rect(top: 0, left: 0, bottom: Int16(Self.segmentHeight - 4), right: .max)).h)
    }

    /// A label as MacRoman; a character it hasn't is a question mark.
    private static func bytes(of label: String) -> [UInt8] {
        label.flatMap { MacRoman.encode(String($0)) ?? [63] }
    }

    /// Each segment's rectangle, from the control's left. One past its
    /// right edge is cut there.
    var segmentRects: [Rect] {
        guard kind == .segmented else { return [] }
        let port = measuringPort
        var left = Int(bounds.left)
        let bottom = min(Int(bounds.bottom), Int(bounds.top) + Self.segmentHeight)
        return segments.all.enumerated().map { index, segment in
            let content = segment.contentWidth.map { Int(max(0, min($0, 32767)).rounded()) }
                ?? naturalWidth(of: segment, index + 1, in: port, fonts: Control.titleFonts)
            let right = min(Int(bounds.right), left + content + 2 * Self.segmentMargin)
            defer { left = right }
            return Rect(top: bounds.top, left: Int16(clamping: left), bottom: Int16(clamping: bottom), right: Int16(clamping: right))
        }
    }

    /// The size that shows every segment whole, and how far the labels'
    /// baseline is from the bottom, below zero for above it.
    var segmentedBestSize: (width: Int16, height: Int16, baseline: Int16) {
        let port = measuringPort
        let width = segments.all.indices.reduce(0) {
            $0 + Int(min(segmentContentWidth($1 + 1), 32767).rounded()) + 2 * Self.segmentMargin
        }
        let metrics = port.fontInfo(fonts: Control.titleFonts)
        let baseline = (Self.segmentHeight + Int(metrics.ascent) - Int(metrics.descent)) / 2
        return (Int16(clamping: width), Int16(Self.segmentHeight), Int16(baseline - Self.segmentHeight))
    }

    /// The segment at a point, if it can be clicked.
    internal func segmentPart(at point: Point) -> ControlPart {
        guard bounds.contains(point) else { return .none }
        guard isEnabled else { return .disabled }
        guard let index = segmentRects.firstIndex(where: { $0.contains(point) }), segments.all[index].isEnabled else { return .none }
        return ControlPart(rawValue: Int16(clamping: index + 1))
    }

    /// A click in a segment does what its behavior says. False for a part
    /// that is no segment, or one that is disabled.
    @discardableResult
    func clickSegment(part: ControlPart) -> Bool {
        guard kind == .segmented, isEnabled else { return false }
        return segments.click(Int(part.rawValue))
    }

    internal func drawSegments(in port: Port, fonts: FontRegistry) {
        let state = drawState
        for (index, rect) in segmentRects.enumerated() where !rect.isEmpty {
            let segment = segments.all[index], number = index + 1
            let isPressed = Int(hilitedPart.rawValue) == number
            let shown: ThemeDrawState = !segment.isEnabled ? (isActiveInHierarchy ? .unavailable : .unavailableInactive)
                : state == .pressed && !isPressed ? .active : state
            let room = rect.insetBy(dh: 2, dv: 2)
            paint(ThemeDrawing.piece(.placard, in: rect, state: shown), in: port)
            // A momentary segment is never shown on, whatever its value.
            if segment.value != 0, segment.behavior != .momentary, shown == .active || shown == .pressed {
                paint(ThemeDrawing.menuItem(room, isSelected: true), in: port)
            }
            let label = Self.bytes(of: segment.label)
            withFont(port, shown) {
                let words = label.isEmpty ? 0 : port.textWidth(macRoman: label, fonts: fonts)
                let picture = segmentPictures[number]
                let natural = naturalWidth(of: segment, number, in: port, fonts: fonts)
                var left = Int(room.left) + max(0, (Int(room.width) - natural) / 2)
                if let picture {
                    let width = min(Int(picture.frame.width), Int(room.right) - left), height = min(Int(picture.frame.height), Int(room.height))
                    let top = Int(room.top) + (Int(room.height) - height) / 2
                    if width > 0, height > 0 {
                        picture.draw(in: port, destination: Rect(top: Int16(clamping: top), left: Int16(clamping: left),
                                                                 bottom: Int16(clamping: top + height), right: Int16(clamping: left + width)))
                    }
                    left += Int(picture.frame.width) + Self.pictureGap
                } else if let graphic = partGraphics[number] {
                    let width = graphicWidth(number)
                    let size = graphic.size(Rect(top: room.top, left: 0, bottom: room.bottom, right: .max))
                    let top = Int(room.top) + (Int(room.height) - Int(size.v)) / 2
                    draw(graphic, at: Rect(top: Int16(clamping: top), left: Int16(clamping: left), bottom: Int16(clamping: top + Int(size.v)),
                                           right: Int16(clamping: left + width)), within: room, state: shown, in: port)
                    if width > 0 { left += width + Self.pictureGap }
                }
                // A label is drawn where it fits its segment.
                guard words > 0, left + words <= Int(rect.right) else { return }
                let metrics = port.fontInfo(fonts: fonts)
                let baseline = Int(rect.top) + (Int(rect.height) + Int(metrics.ascent) - Int(metrics.descent)) / 2
                port.move(to: Point(v: Int16(clamping: baseline), h: Int16(clamping: left)))
                port.drawText(macRoman: label, fonts: fonts)
            }
        }
    }
}
