// The clock control: a time or a date shown as fields, with little arrows
// that step the field with the keyboard focus. The control keeps its moment
// as a MacDate; the host sends it keys and clicks and draws it. It shows
// the twelve-hour time and the month, day and year in that order, as a
// United States system did; the sizes of the fields are ours.

import GraphiteCore
import Graphite2D
import GraphiteAppearance
import GraphiteText

public extension ControlPart {
    /// kControlClockPart: the clock away from its fields; as a part to
    /// focus, the first field of a clock without the focus.
    static let clock = ControlPart(rawValue: 8)
    /// kControlClockHourDayPart: the hour, or the day of a date.
    static let clockHourDay = ControlPart(rawValue: 9)
    /// kControlClockMinuteMonthPart: the minute, or the month of a date.
    static let clockMinuteMonth = ControlPart(rawValue: 10)
    /// kControlClockSecondYearPart: the second, or the year of a date.
    static let clockSecondYear = ControlPart(rawValue: 11)
    /// kControlClockAMPMPart: the half of the day.
    static let clockAMPM = ControlPart(rawValue: 12)
}

/// What a clock control shows (ControlClockType).
public enum ClockType: UInt8, Hashable, Sendable {
    case hourMinute, hourMinuteSecond, monthDayYear, monthYear

    /// Whether it shows a date, not a time.
    public var isDate: Bool { self == .monthDayYear || self == .monthYear }

    /// Its fields, from the left.
    public var fields: [ControlPart] {
        switch self {
        case .hourMinute: return [.clockHourDay, .clockMinuteMonth, .clockAMPM]
        case .hourMinuteSecond: return [.clockHourDay, .clockMinuteMonth, .clockSecondYear, .clockAMPM]
        case .monthDayYear: return [.clockMinuteMonth, .clockHourDay, .clockSecondYear]
        case .monthYear: return [.clockMinuteMonth, .clockSecondYear]
        }
    }
}

/// A clock control's moment, and the number being typed into a field.
struct ClockState {
    var date = MacDate.now
    var isLive = false
    var isDisplayOnly = false
    /// The digits typed into the focused field so far, 0 for none.
    var typed = 0
}

public extension Control {

    /// What the control shows, for a clock.
    var clockType: ClockType? {
        if case .clock(let type) = kind { return type }
        return nil
    }

    /// The moment a clock shows: now, for one that is live.
    var clockDate: MacDate {
        get { clock.isLive ? .now : clock.date }
        set {
            clock.date = newValue
            clock.typed = 0
        }
    }

    /// Whether a clock shows the time now, which can't be edited.
    var isLiveClock: Bool {
        get { clock.isLive }
        set { clock.isLive = newValue }
    }

    /// Whether a clock can't be edited; it has no arrows then.
    var isDisplayOnlyClock: Bool {
        get { clock.isDisplayOnly }
        set { clock.isDisplayOnly = newValue }
    }

    /// Whether the control is a clock the user can set.
    var isEditableClock: Bool { clockType != nil && !clock.isLive && !clock.isDisplayOnly }

    // MARK: Layout

    /// The width of a clock's arrows, with the gap before them.
    private static let clockArrowsWidth: Int16 = 18

    /// The rectangle of a clock's arrows, nil for one that has none.
    var clockArrows: Rect? {
        guard isEditableClock else { return nil }
        return Rect(top: bounds.top, left: max(bounds.left, bounds.right &- 15), bottom: bounds.bottom, right: bounds.right)
    }

    /// The theme's button a clock's arrows are: the largest pair the clock
    /// is tall enough for.
    internal var clockArrowButton: ThemeButton? {
        clockArrows.map { ThemeButton(kind: bounds.height >= 27 ? .incDec : bounds.height >= 22 ? .incDecSmall : .incDecMini, bounds: $0) }
    }

    /// The rectangles of a clock's fields, from the left; a field that
    /// passes the right edge is cut off there.
    var clockFields: [(part: ControlPart, rect: Rect)] {
        guard let type = clockType else { return [] }
        let limit = max(bounds.left, bounds.right &- (isEditableClock ? Self.clockArrowsWidth : 0))
        var left = bounds.left &+ 3
        return type.fields.map { part in
            let width: Int16 = part == .clockAMPM ? 26 : type.isDate && part == .clockSecondYear ? 36 : 20
            let start = min(left, limit)
            // A separator is drawn in the six points between two fields.
            left = left &+ width &+ 6
            return (part, Rect(top: bounds.top, left: start, bottom: bounds.bottom, right: min(start &+ width, limit)))
        }
    }

    /// The part of a clock a point is on: an arrow, a field, or the clock
    /// itself. A clock that can't be edited is only itself.
    internal func clockPart(at point: Point) -> ControlPart {
        guard bounds.contains(point) else { return .none }
        guard isEnabled else { return .disabled }
        guard let arrows = clockArrows else { return .clock }
        if arrows.contains(point) {
            return point.v < bounds.top &+ Int16(bounds.height / 2) ? .upButton : .downButton
        }
        return clockFields.first { $0.rect.contains(point) }?.part ?? .clock
    }

    // MARK: Focus

    /// The field a clock focuses when asked for a part, none past its ends.
    internal func clockFocus(for part: ControlPart) -> ControlPart {
        guard isEditableClock, let fields = clockType?.fields else { return .none }
        clock.typed = 0
        let current = fields.firstIndex(of: focusedPart)
        switch part {
        case .nextPart:
            guard let current else { return fields[0] }
            return current + 1 < fields.count ? fields[current + 1] : .none
        case .previousPart:
            guard let current else { return fields[fields.count - 1] }
            return current > 0 ? fields[current - 1] : .none
        case .clock, .upButton, .downButton:
            return current.map { fields[$0] } ?? fields[0]
        default:
            return fields.contains(part) ? part : .none
        }
    }

    // MARK: Editing

    /// Steps a field of an editable clock up or down, around its ends. The
    /// other fields stay, but for a day the new month or year is too short
    /// for, which becomes its last. False for a part the clock hasn't.
    @discardableResult
    func stepClock(_ part: ControlPart, up: Bool) -> Bool {
        guard isEditableClock, let type = clockType, type.fields.contains(part) else { return false }
        let by = up ? 1 : -1
        var parts = clock.date.parts
        func around(_ value: Int16, _ low: Int, _ high: Int) -> Int16 {
            let count = high - low + 1
            return Int16(((Int(value) - low + by) % count + count) % count + low)
        }
        switch (type.isDate, part) {
        case (false, .clockHourDay): parts.hour = around(parts.hour, 0, 23)
        case (false, .clockMinuteMonth): parts.minute = around(parts.minute, 0, 59)
        case (false, .clockSecondYear): parts.second = around(parts.second, 0, 59)
        case (false, _): parts.hour = (parts.hour + 12) % 24
        case (true, .clockHourDay): parts.day = around(parts.day, 1, Self.days(in: parts))
        case (true, .clockMinuteMonth): parts.month = around(parts.month, 1, 12)
        case (true, _): parts.year = around(parts.year, 1, 9999)
        }
        setClock(parts)
        clock.typed = 0
        return true
    }

    /// Steps the focused field of an editable clock, as a click on an
    /// arrow does.
    @discardableResult
    func stepClock(arrow: ControlPart) -> Bool {
        guard arrow == .upButton || arrow == .downButton else { return false }
        return stepClock(focusedPart, up: arrow == .upButton)
    }

    /// A key typed into the focused field of an editable clock. The up and
    /// down arrows step it; a digit adds to the number typed, or starts
    /// another when that would be too large; A and P choose the half of
    /// the day. False for a key the field has no use for.
    @discardableResult
    func typeIntoClock(_ character: UInt8) -> Bool {
        guard isEditableClock, let type = clockType, type.fields.contains(focusedPart) else { return false }
        if character == 0x1E || character == 0x1F { return stepClock(focusedPart, up: character == 0x1E) }
        var parts = clock.date.parts
        if focusedPart == .clockAMPM {
            switch character {
            case 0x41, 0x61: parts.hour %= 12
            case 0x50, 0x70: parts.hour = parts.hour % 12 + 12
            default: return false
            }
            setClock(parts)
            return true
        }
        guard (0x30 ... 0x39).contains(character) else { return false }
        let digit = Int(character - 0x30)
        let range: ClosedRange<Int>
        switch (type.isDate, focusedPart) {
        case (false, .clockHourDay): range = 1 ... 12
        case (false, _): range = 0 ... 59
        case (true, .clockHourDay): range = 1 ... Self.days(in: parts)
        case (true, .clockMinuteMonth): range = 1 ... 12
        case (true, _): range = 1 ... 9999
        }
        let longer = clock.typed * 10 + digit
        let number = range.contains(longer) || longer == 0 ? longer : digit
        clock.typed = number
        // A zero that begins a number is taken, and changes nothing yet.
        guard range.contains(number) else { return true }
        let value = Int16(number)
        switch (type.isDate, focusedPart) {
        case (false, .clockHourDay): parts.hour = value % 12 + (parts.hour >= 12 ? 12 : 0)
        case (false, .clockMinuteMonth): parts.minute = value
        case (false, _): parts.second = value
        case (true, .clockHourDay): parts.day = value
        case (true, .clockMinuteMonth): parts.month = value
        case (true, _): parts.year = value
        }
        setClock(parts)
        return true
    }

    /// Takes a date's parts, its day kept inside its month.
    private func setClock(_ parts: DateParts) {
        var parts = parts
        parts.day = min(parts.day, Int16(Self.days(in: parts)))
        clock.date = MacDate(parts)
    }

    /// How many days the month of a date has.
    private static func days(in parts: DateParts) -> Int {
        let first = DateParts(year: parts.year, month: parts.month, day: 1)
        let next = DateParts(year: parts.year, month: parts.month + 1, day: 1)
        return Int((MacDate(next).seconds - MacDate(first).seconds) / 86400)
    }

    // MARK: Drawing

    /// What a field of a clock shows.
    func clockText(_ part: ControlPart) -> String {
        guard let type = clockType else { return "" }
        let parts = clockDate.parts
        func two(_ value: Int16) -> String { value < 10 ? "0\(value)" : "\(value)" }
        switch (type.isDate, part) {
        case (false, .clockHourDay): return "\(parts.hour % 12 == 0 ? 12 : parts.hour % 12)"
        case (false, .clockMinuteMonth): return two(parts.minute)
        case (false, .clockSecondYear): return two(parts.second)
        case (false, .clockAMPM): return parts.hour < 12 ? "AM" : "PM"
        case (true, .clockHourDay): return "\(parts.day)"
        case (true, .clockMinuteMonth): return "\(parts.month)"
        case (true, .clockSecondYear): return "\(parts.year)"
        default: return ""
        }
    }

    /// Draws a clock's fields and what separates them on white, the focused
    /// field inverted, inside a frame. The arrows are the caller's.
    internal func drawClock(in port: Port, fonts: FontRegistry, frame: [ThemeFill], textColor: RGBColor) {
        guard let type = clockType else { return }
        let savedText = port.text, savedPen = port.pen, savedColor = port.foreColor, savedBack = port.backColor
        defer {
            port.text = savedText
            port.pen = savedPen
            port.foreColor = savedColor
            port.backColor = savedBack
        }
        port.backColor = .white
        port.perform(.erase, rect: clockBox)
        for fill in frame {
            port.foreColor = fill.color
            port.draw(fill.region, pattern: .black, mode: .patCopy)
        }
        port.text = TextSettings(font: FontRegistry.systemFont, mode: .srcOr)
        port.foreColor = textColor
        let metrics = port.fontInfo(fonts: fonts)
        let baseline = Int(bounds.top) + (Int(bounds.height) + Int(metrics.ascent) - Int(metrics.descent)) / 2
        func drawCentered(_ text: String, from left: Int16, to right: Int16) {
            let bytes = Array(text.utf8), width = port.textWidth(macRoman: bytes, fonts: fonts)
            // What doesn't fit the control is left out.
            guard Int(right) - Int(left) >= width else { return }
            port.move(to: Point(v: Int16(clamping: baseline), h: left &+ Int16((Int(right) - Int(left) - width) / 2)))
            port.drawText(macRoman: bytes, fonts: fonts)
        }
        let fields = clockFields
        for (index, field) in fields.enumerated() {
            drawCentered(clockText(field.part), from: field.rect.left, to: field.rect.right)
            if index + 1 < fields.count, fields[index + 1].part != .clockAMPM {
                drawCentered(type.isDate ? "/" : ":", from: field.rect.right, to: fields[index + 1].rect.left)
            }
        }
        guard isActiveInHierarchy, let focused = fields.first(where: { $0.part == focusedPart }) else { return }
        let shown = Rect(top: focused.rect.top &+ 2, left: focused.rect.left, bottom: focused.rect.bottom &- 2, right: focused.rect.right)
        port.foreColor = .black
        if !shown.isEmpty { port.perform(.invert, rect: shown) }
    }

    /// The box a clock's fields are in: the control, less its arrows and
    /// the point the theme's frame takes around it.
    internal var clockBox: Rect {
        var box = bounds
        if isEditableClock { box.right = max(box.left, box.right &- Self.clockArrowsWidth) }
        return box.width > 2 && box.height > 2 ? box.insetBy(dh: 1, dv: 1) : box
    }
}
