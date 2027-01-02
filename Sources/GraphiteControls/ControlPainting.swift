// Drawing the standard controls in a port, as the Control Manager draws
// them over the Appearance Manager: a button, checkbox, radio button or
// pop-up menu is the theme's button of its kind with its title in the
// system font, unless it has a font style; a scroll bar is the Platinum bar. A control of the host's
// own definition draws itself, and is left alone here.

import GraphiteCore
import Graphite2D
import GraphiteAppearance
import GraphiteText

public extension Control {

    /// The fonts the controls' titles are drawn in, the system font's.
    static let titleFonts = FontRegistry()

    /// The theme's state the control is drawn in: inactive while it or
    /// its container is, unavailable while disabled, pressed while a part
    /// is highlighted.
    var drawState: ThemeDrawState {
        if !isActiveInHierarchy { return isEnabled ? .inactive : .unavailableInactive }
        if !isEnabled { return .unavailable }
        return hilitedPart == .none ? .active : .pressed
    }

    /// kThemeAdornmentArrowLeftArrow: a disclosure triangle that points
    /// left when closed.
    static let leftArrow = ThemeButtonAdornment(rawValue: 1 << 6)

    /// The theme's button a control of a standard kind but the scroll bar
    /// is drawn as.
    var themeButton: ThemeButton? {
        switch kind {
        case .button: return ThemeButton(kind: .push, bounds: bounds)
        case .checkBox: return ThemeButton(kind: .checkBox, bounds: bounds)
        case .radioButton: return ThemeButton(kind: .radio, bounds: bounds)
        case .popUpMenu: return ThemeButton(kind: .popup, bounds: bounds)
        case .littleArrows: return ThemeButton(kind: .incDec, bounds: bounds)
        case .bevelButton(let bevel):
            return ThemeButton(kind: [.bevelSmall, .bevel, .bevelLarge][Int(min(bevel, 2))], bounds: bounds)
        case .disclosureTriangle(let isLeftFacing):
            return ThemeButton(kind: .disclosureTriangle, bounds: bounds, adornment: isLeftFacing ? Control.leftArrow : [])
        case .disclosureButton: return ThemeButton(kind: .arrow, bounds: disclosureButtonBox)
        case .roundButton(let isLarge): return ThemeButton(kind: isLarge ? .roundLarge : .round, bounds: bounds)
        case .scrollBar, .userPane, .groupBox, .secondaryGroupBox, .staticText, .editText, .separator, .progressBar, .relevanceBar,
             .chasingArrows, .placard, .windowHeader, .windowListViewHeader, .slider, .popupArrow, .radioGroup,
             .checkGroupBox, .popUpGroupBox, .clock, .scrollingText, .listBox, .imageWell, .picture, .icon, .tabs, .segmented, .comboBox,
             .searchField, .imageView, .scrollView, .dataBrowser, .textView, nil:
            return nil
        }
    }

    /// Where a disclosure button's arrow button lies: at the left of the
    /// control's rectangle and, being of one height, halfway down it.
    var disclosureButtonBox: Rect {
        let drawn = ThemeButton(kind: .arrow, bounds: bounds).backgroundBounds
        let down = (Int(bounds.height) - Int(drawn.height)) / 2 - (Int(drawn.top) - Int(bounds.top))
        return bounds.offsetBy(dh: 0, dv: Int16(clamping: down))
    }

    /// The theme's track a progress or relevance bar is drawn as, lying
    /// along the longer side of its rectangle.
    var progressTrack: ThemeTrack {
        ThemeTrack(kind: kind == .relevanceBar ? .relevanceBar : .progressBar, bounds: bounds, minimum: minimum,
                   maximum: maximum, value: value, attributes: bounds.width >= bounds.height ? .horizontal : [])
    }

    /// Draws the control, if it is shown, in a port whose local
    /// coordinates are its owner's. The port's pen, text settings and
    /// colors are left as they were.
    func draw(in port: Port, fonts: FontRegistry = Control.titleFonts) {
        guard isVisibleInHierarchy, let kind else { return }
        if kind == .scrollBar {
            let appearance: PlatinumScrollBar.Appearance =
                !isActiveInHierarchy ? .inactive : (isEnabled ? .active : .disabled)
            PlatinumScrollBar(appearance: appearance, value: value, minimum: minimum, maximum: maximum)
                .draw(bounds: bounds, in: port)
            return
        }
        switch kind {
        case .userPane:
            // A pane's drawing is the host's.
            return
        case .groupBox, .secondaryGroupBox:
            drawGroupBox(in: port, isPrimary: kind == .groupBox, fonts: fonts)
            return
        case .staticText:
            drawStaticText(in: port, fonts: fonts)
            return
        case .editText:
            let state = drawState
            drawEditText(in: port, fonts: fonts, frame: ThemeDrawing.piece(.editTextFrame, in: bounds, state: state),
                         textColor: state == .active ? .black : RGBColor(red: 0x7777, green: 0x7777, blue: 0x7777))
            return
        case .separator:
            paint(ThemeDrawing.piece(.separator, in: bounds, state: drawState), in: port)
            return
        case .placard:
            paint(ThemeDrawing.piece(.placard, in: bounds, state: drawState), in: port)
            return
        case .windowHeader:
            paint(ThemeDrawing.piece(.windowHeader, in: bounds, state: drawState), in: port)
            return
        case .windowListViewHeader:
            paint(ThemeDrawing.piece(.windowListViewHeader, in: bounds, state: drawState), in: port)
            return
        case .progressBar, .relevanceBar:
            paint(ThemeDrawing.track(progressTrack, state: drawState), in: port)
            return
        case .comboBox:
            drawComboBox(in: port, fonts: fonts)
            return
        case .searchField:
            drawSearchField(in: port, fonts: fonts)
            return
        case .segmented:
            drawSegments(in: port, fonts: fonts)
            return
        case .radioGroup:
            // A group shows only its buttons.
            return
        case .tabs(let direction, _):
            let state = drawState
            let side = ThemeTabDirection(rawValue: UInt16(direction & 3)) ?? .north
            paint(ThemeDrawing.piece(.tabPane, in: tabPane, state: state), in: port)
            for (index, rect) in tabRects.enumerated() {
                let tab = tabs[index]
                let tabState: ThemeDrawState = tab.isEnabled ? state : (isActiveInHierarchy ? .unavailable : .unavailableInactive)
                paint(ThemeDrawing.tab(bounds: rect, direction: side, isFront: Int32(index + 1) == value, state: tabState),
                      in: port)
                // A title is drawn level, where it fits its tab.
                withFont(port, tabState) {
                    let width = port.textWidth(macRoman: tab.title, fonts: fonts)
                    guard !tab.title.isEmpty, width <= Int(rect.width) - 4 else { return }
                    let metrics = port.fontInfo(fonts: fonts)
                    let baseline = Int(rect.top) + (Int(rect.height) + Int(metrics.ascent) - Int(metrics.descent)) / 2
                    port.move(to: Point(v: Int16(clamping: baseline),
                                        h: Int16(clamping: Int(rect.left) + (Int(rect.width) - width) / 2)))
                    port.drawText(macRoman: tab.title, fonts: fonts)
                }
            }
            return
        case .imageWell:
            paint(ThemeDrawing.piece(.genericWell(filled: false), in: bounds, state: drawState), in: port)
            drawGraphic(in: port, area: bounds.insetBy(dh: 3, dv: 3))
            return
        case .picture:
            if let picture, let destination = pictureDestination { picture.draw(in: port, destination: destination) }
            return
        case .icon:
            drawGraphic(in: port, area: bounds)
            return
        case .imageView, .scrollView, .dataBrowser, .textView:
            // A view's image, a browser's items and a text view's text are the host's to draw, and a scroll view shows only what is in it.
            return
        case .checkGroupBox(let isSecondary):
            let state = drawState
            var frame = bounds
            frame.top = min(frame.bottom, frame.top &+ 8)
            paint(ThemeDrawing.piece(isSecondary ? .secondaryGroup : .primaryGroup, in: frame, state: state), in: port)
            let row = Control.checkGroupTitle(in: bounds)
            guard !row.isEmpty else { return }
            // The checkbox and its title lie over the frame's top edge.
            let box = ThemeButton(kind: .checkBox, bounds: row)
            let saved = port.text
            port.text = textSettings(in: port)
            let width = Int16(clamping: port.textWidth(macRoman: title.bytes, fonts: fonts))
            port.text = saved
            let labelled = box.contentBounds.left &+ width &+ 2
            port.perform(.erase, rect: Rect(top: row.top, left: row.left &- 2, bottom: row.bottom, right: min(row.right, labelled)))
            paint(ThemeDrawing.button(box, state: state, isOn: isOn), in: port)
            drawTitle(in: port, area: box.contentBounds, centered: false, state: state, fonts: fonts)
            return
        case .popUpGroupBox(let isSecondary):
            let state = drawState
            var frame = bounds
            frame.top = min(frame.bottom, frame.top &+ 12)
            paint(ThemeDrawing.piece(isSecondary ? .secondaryGroup : .primaryGroup, in: frame, state: state), in: port)
            let place = Control.popUpGroupButton(in: bounds)
            guard !place.isEmpty else { return }
            // The button lies over the frame's top edge.
            port.perform(.erase, rect: Rect(top: bounds.top, left: place.left &- 2, bottom: place.bottom, right: min(bounds.right, place.right &+ 2)))
            let button = ThemeButton(kind: .popup, bounds: place)
            paint(ThemeDrawing.button(button, state: state, isOn: false), in: port)
            drawTitle(text.isEmpty ? title.bytes : text, in: port, area: button.contentBounds, centered: false, state: state, fonts: fonts)
            return
        case .listBox:
            let savedColor = port.foreColor, savedBack = port.backColor
            defer {
                port.foreColor = savedColor
                port.backColor = savedBack
            }
            let inside = bounds.insetBy(dh: 1, dv: 1)
            port.backColor = .white
            port.perform(.erase, rect: inside)
            for fill in ThemeDrawing.piece(.listBoxFrame, in: inside, state: drawState) {
                port.foreColor = fill.color
                port.draw(fill.region, pattern: .black, mode: .patCopy)
            }
            return
        case .scrollingText:
            let state = drawState
            drawScrollingText(in: port, fonts: fonts, frame: { ThemeDrawing.piece(.editTextFrame, in: $0, state: state) },
                              textColor: state == .active || state == .pressed ? .black : RGBColor(red: 0x7777, green: 0x7777, blue: 0x7777))
            if let bar = textScrollBar {
                PlatinumScrollBar(appearance: !isActiveInHierarchy ? .inactive : (isEnabled && bar.maximum > 0 ? .active : .disabled),
                                  value: bar.value, minimum: 0, maximum: bar.maximum).draw(bounds: bar.bounds, in: port)
            }
            return
        case .clock:
            let state = drawState
            drawClock(in: port, fonts: fonts, frame: ThemeDrawing.piece(.editTextFrame, in: clockBox, state: state),
                      textColor: state == .active || state == .pressed ? .black : RGBColor(red: 0x7777, green: 0x7777, blue: 0x7777))
            if let arrows = clockArrowButton {
                paint(ThemeDrawing.button(arrows, state: state, isOn: false), in: port)
            }
            return
        case .slider:
            let track = sliderTrack
            paint(ThemeDrawing.track(track, state: drawState), in: port)
            paint(ThemeDrawing.tickMarks(track, count: tickMarkCount, state: drawState), in: port)
            return
        case .popupArrow(let orientation, let isSmall):
            // The theme's arrows point left (0), down (1), right (2) and up
            // (3). The sizes, 7 points and 5 for the small arrow, are a
            // guess: no capture says which the control uses.
            let direction: UInt16 = [2, 0, 3, 1][Int(orientation & 3)]
            paint(ThemeDrawing.popupArrow(in: bounds, orientation: direction, size: isSmall ? 1 : 2, state: drawState), in: port)
            return
        case .chasingArrows:
            // The theme's arrows are one size; a smaller control shows the
            // part of them that fits.
            let inside = Region(rect: bounds)
            paint(ThemeDrawing.chasingArrows(in: bounds, index: 0, state: drawState).map {
                ThemeFill($0.region.intersection(inside), $0.color)
            }, in: port)
            return
        default:
            break
        }
        guard let button = themeButton else { return }
        let state = drawState
        // A disclosure button's value turns its arrow, and doesn't light it.
        // A push button is the Platinum one, but while pressed, which wasn't measured.
        let fills = kind == .button && state != .pressed
            ? PlatinumPushButton(bounds: bounds, isActive: state == .active).fills
            : ThemeDrawing.button(button, state: state, isOn: isOn && kind != .disclosureButton)
        for fill in fills {
            let saved = port.foreColor
            port.foreColor = fill.color
            port.draw(fill.region, pattern: .black, mode: .patCopy)
            port.foreColor = saved
        }
        if case .roundButton = kind, let circle = button.circleRegion {
            // Inside the circle, a place of our own choice.
            return drawGraphic(in: port, area: circle.bounds.insetBy(dh: 4, dv: 4))
        }
        switch kind {
        case .button, .bevelButton: return drawGraphicAndTitle(in: port, area: button.contentBounds, fonts: fonts)
        default: break
        }
        if kind == .disclosureButton {
            // The arrow points down while closed and up once disclosed.
            let face = button.backgroundBounds
            let middle = Point(v: face.top &+ Int16(face.height / 2), h: face.left &+ Int16(face.width / 2))
            // The theme's arrow of size 2 is 7 pixels across and 5 deep;
            // its orientation 1 points down and 3 up.
            let glyph = Rect(top: middle.v &- 2, left: middle.h &- 3, bottom: middle.v &+ 3, right: middle.h &+ 4)
            paint(ThemeDrawing.popupArrow(in: glyph, orientation: isOn ? 3 : 1, size: 2, state: state), in: port)
            return
        }
        // A pop-up menu shows its chosen item's text where it has one.
        let shown = kind == .popUpMenu && !text.isEmpty ? text : title.bytes
        drawTitle(shown, in: port, area: button.contentBounds, centered: false, state: state, fonts: fonts)
    }

    internal func paint(_ fills: [ThemeFill], in port: Port) {
        for fill in fills {
            let saved = port.foreColor
            port.foreColor = fill.color
            port.draw(fill.region, pattern: .black, mode: .patCopy)
            port.foreColor = saved
        }
    }

    /// Runs a drawing with the control's font, the port's pen, text settings
    /// and colors kept.
    internal func withFont(_ port: Port, _ state: ThemeDrawState, _ body: () -> Void) {
        let savedText = port.text, savedPen = port.pen, savedColor = port.foreColor
        defer {
            port.text = savedText
            port.pen = savedPen
            port.foreColor = savedColor
        }
        port.text = textSettings(in: port)
        port.foreColor = state == .active || state == .pressed
            ? .black : RGBColor(red: 0x7777, green: 0x7777, blue: 0x7777)
        body()
    }

    /// A group box: the theme's group frame, starting halfway down the
    /// title's line, and the title over the frame's top edge near its left,
    /// on the frame's background.
    private func drawGroupBox(in port: Port, isPrimary: Bool, fonts: FontRegistry) {
        let state = drawState
        let bytes = title.bytes
        withFont(port, state) {
            let metrics = port.fontInfo(fonts: fonts)
            let lineHeight = Int16(metrics.ascent + metrics.descent)
            var frame = bounds
            if !bytes.isEmpty { frame.top = min(frame.bottom, frame.top &+ lineHeight / 2) }
            paint(ThemeDrawing.piece(isPrimary ? .primaryGroup : .secondaryGroup, in: frame, state: state), in: port)
            guard !bytes.isEmpty else { return }
            let width = Int16(clamping: port.textWidth(macRoman: bytes, fonts: fonts))
            let left = bounds.left &+ 8
            let behind = Rect(top: bounds.top, left: left &- 2, bottom: bounds.top &+ lineHeight,
                              right: min(bounds.right, left &+ width &+ 2))
            port.perform(.erase, rect: behind)
            port.move(to: Point(v: bounds.top &+ Int16(metrics.ascent), h: left))
            port.drawText(macRoman: bytes, fonts: fonts)
        }
    }

    /// The lines static text is broken into to fit a width: at returns
    /// (13) and, past the width, after the last space that fits.
    public static func lines(of text: [UInt8], width: Int, measure: ([UInt8]) -> Int) -> [[UInt8]] {
        var lines: [[UInt8]] = []
        for paragraph in text.split(separator: 13, omittingEmptySubsequences: false) {
            var line: [UInt8] = []
            for word in paragraph.split(separator: 32, omittingEmptySubsequences: false) {
                let candidate = line.isEmpty ? Array(word) : line + [32] + word
                if !line.isEmpty, measure(candidate) > width {
                    lines.append(line)
                    line = Array(word)
                } else {
                    line = candidate
                }
            }
            lines.append(line)
        }
        return lines
    }

    /// Static text: its text from the top left, in lines that fit the
    /// width, as far down as the bounds go. Its font style's colors are
    /// used while the control is active; the text is grey otherwise.
    private func drawStaticText(in port: Port, fonts: FontRegistry) {
        if fontStyle.flags.contains(.backColor) {
            let saved = port.backColor
            port.backColor = fontStyle.backColor
            port.perform(.erase, rect: bounds)
            port.backColor = saved
        }
        guard !text.isEmpty else { return }
        let state = drawState
        withFont(port, state) {
            if state == .active, fontStyle.flags.contains(.foreColor) { port.foreColor = fontStyle.foreColor }
            let metrics = port.fontInfo(fonts: fonts)
            let lineHeight = Int(metrics.ascent) + Int(metrics.descent) + Int(metrics.leading)
            let lines = Self.lines(of: text, width: Int(bounds.width)) { port.textWidth(macRoman: $0, fonts: fonts) }
            var baseline = Int(bounds.top) + Int(metrics.ascent)
            for line in lines {
                guard baseline - Int(metrics.ascent) < Int(bounds.bottom) else { break }
                let room = fontStyle.alignment == .center || fontStyle.alignment == .flushRight
                    ? Int(bounds.width) - port.textWidth(macRoman: line, fonts: fonts) : 0
                let left = Int(bounds.left) + (fontStyle.alignment == .center ? room / 2 : room)
                port.move(to: Point(v: Int16(clamping: baseline), h: Int16(clamping: left)))
                port.drawText(macRoman: line, fonts: fonts)
                baseline += max(lineHeight, 1)
            }
        }
    }

    /// The title, in the control's font, centered in a button or after a
    /// mark, its baseline centered on the area's height; grey when the
    /// control can't be worked.
    private func drawTitle(in port: Port, area: Rect, centered: Bool, state: ThemeDrawState, fonts: FontRegistry) {
        drawTitle(title.bytes, in: port, area: area, centered: centered, state: state, fonts: fonts)
    }

    private func drawTitle(_ bytes: [UInt8], in port: Port, area: Rect, centered: Bool, state: ThemeDrawState,
                           fonts: FontRegistry) {
        guard !bytes.isEmpty, !area.isEmpty else { return }
        let savedText = port.text, savedPen = port.pen, savedColor = port.foreColor
        defer {
            port.text = savedText
            port.pen = savedPen
            port.foreColor = savedColor
        }
        port.text = textSettings(in: port)
        port.foreColor = state == .active || state == .pressed
            ? .black : RGBColor(red: 0x7777, green: 0x7777, blue: 0x7777)
        let metrics = port.fontInfo(fonts: fonts)
        let width = port.textWidth(macRoman: bytes, fonts: fonts)
        let left = centered ? Int(area.left) + max(0, (Int(area.width) - width) / 2) : Int(area.left)
        let baseline = Int(area.top) + (Int(area.height) + Int(metrics.ascent) - Int(metrics.descent)) / 2
        port.move(to: Point(v: Int16(clamping: baseline), h: Int16(clamping: left)))
        port.drawText(macRoman: bytes, fonts: fonts)
    }
}
