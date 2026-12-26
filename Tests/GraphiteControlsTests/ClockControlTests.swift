import Testing
import GraphiteCore
import Graphite2D
@testable import GraphiteControls

// The clock control's parts, focus, stepping and typing, and the pop-up
// group box beside it. The part codes, the types' order and what focusing
// the whole clock does are documented; the layout is ours.

@Suite struct ClockControlTests {

    private let bounds = Rect(top: 8, left: 8, bottom: 30, right: 148)
    private let area = Rect(top: 0, left: 0, bottom: 40, right: 200)

    private func clock(_ type: ClockType, _ parts: DateParts) -> Control {
        let control = Control(kind: .clock(type), bounds: bounds)
        control.clockDate = MacDate(parts)
        return control
    }

    private func time(_ type: ClockType = .hourMinuteSecond) -> Control {
        clock(type, DateParts(year: 2001, month: 1, day: 31, hour: 23, minute: 59, second: 5))
    }

    private func date() -> Control { clock(.monthDayYear, DateParts(year: 2004, month: 1, day: 31)) }

    private func marks(_ control: Control) -> (inside: Int, outside: Int) {
        let pixels = PixelBuffer(bounds: area, format: .argb32)
        pixels.fill(area, with: pixels.value(for: .white))
        control.draw(in: Port(pixels: pixels))
        var inside = 0, outside = 0
        for v in area.top ..< area.bottom {
            for h in area.left ..< area.right where pixels.color(at: Point(v: v, h: h)) != .white {
                if control.bounds.contains(Point(v: v, h: h)) { inside += 1 } else { outside += 1 }
            }
        }
        return (inside, outside)
    }

    private func focused(_ control: Control, _ part: ControlPart) throws -> ControlList {
        let list = ControlList()
        _ = try list.createRoot()
        list.add(control)
        try list.setFocus(control, part: part)
        return list
    }

    @Test func definitionIDsNameTheTypes() {
        for (id, type) in [(240, ClockType.hourMinute), (241, .hourMinuteSecond), (242, .monthDayYear), (243, .monthYear)] {
            #expect(ControlKind(definitionID: Int16(id)) == .clock(type))
            #expect(ControlKind.clock(type).definitionID == Int16(id))
        }
    }

    @Test func aClickIsOnAFieldAnArrowOrTheClock() throws {
        let control = time()
        for field in control.clockFields {
            #expect(control.hitTest(Point(v: 15, h: field.rect.left + 1)) == field.part)
        }
        let arrows = try #require(control.clockArrows)
        #expect(control.hitTest(Point(v: bounds.top + 2, h: arrows.left + 2)) == .upButton)
        #expect(control.hitTest(Point(v: bounds.bottom - 2, h: arrows.left + 2)) == .downButton)
        #expect(control.hitTest(Point(v: 15, h: bounds.left)) == .clock)
        #expect(control.hitTest(Point(v: 2, h: 2)) == .none)
        control.isDisplayOnlyClock = true
        #expect(control.clockArrows == nil && control.hitTest(Point(v: 15, h: 14)) == .clock)
    }

    @Test func focusGoesThroughTheFields() throws {
        let control = date()
        let list = try focused(control, .clock)
        // The whole clock is its first field, and then leaves the focus be.
        #expect(control.focusedPart == .clockMinuteMonth)
        try list.setFocus(control, part: .clockHourDay)
        try list.setFocus(control, part: .clock)
        #expect(control.focusedPart == .clockHourDay)
        try list.advanceFocus()
        #expect(control.focusedPart == .clockSecondYear)
        try list.advanceFocus(backwards: true)
        try list.advanceFocus(backwards: true)
        #expect(control.focusedPart == .clockMinuteMonth)
        #expect(throws: MacError.couldntSetFocus) { try list.setFocus(control, part: .clockAMPM) }
        control.isDisplayOnlyClock = true
        #expect(throws: MacError.controlDoesntSupportFocus) { try list.setFocus(control, part: .clock) }
    }

    @Test func steppingGoesAroundOneField() {
        let control = time()
        #expect(control.stepClock(.clockMinuteMonth, up: true))
        #expect(control.clockDate.parts.minute == 0 && control.clockDate.parts.hour == 23)
        #expect(control.stepClock(.clockHourDay, up: true))
        #expect(control.clockDate.parts.hour == 0 && control.clockDate.parts.day == 31)
        #expect(control.stepClock(.clockAMPM, up: true))
        #expect(control.clockText(.clockHourDay) == "12" && control.clockText(.clockAMPM) == "PM")
        #expect(!time(.hourMinute).stepClock(.clockSecondYear, up: true))
    }

    @Test func aShorterMonthKeepsItsLastDay() {
        let control = date()
        #expect(control.stepClock(.clockMinuteMonth, up: true))
        #expect(control.clockDate.parts.month == 2 && control.clockDate.parts.day == 29)
        #expect(control.stepClock(.clockSecondYear, up: true))
        #expect(control.clockDate.parts.year == 2005 && control.clockDate.parts.day == 28)
        #expect(control.stepClock(.clockHourDay, up: true))
        #expect(control.clockDate.parts.day == 1 && control.clockDate.parts.month == 2)
    }

    @Test func digitsMakeANumber() throws {
        let control = date()
        let list = try focused(control, .clockSecondYear)
        for digit in "1999".utf8 { #expect(control.typeIntoClock(digit)) }
        #expect(control.clockDate.parts.year == 1999)
        try list.setFocus(control, part: .clockMinuteMonth)
        for digit in "013".utf8 { #expect(control.typeIntoClock(digit)) }
        // 13 is no month, so the 3 begins again.
        #expect(control.clockDate.parts.month == 3)
        #expect(!control.typeIntoClock(0x78) && !control.typeIntoClock(0x09))
    }

    @Test func hoursKeepTheirHalfOfTheDay() throws {
        let control = time()
        let list = try focused(control, .clockHourDay)
        #expect(control.typeIntoClock(0x33) && control.clockDate.parts.hour == 15)
        try list.setFocus(control, part: .clockAMPM)
        #expect(control.typeIntoClock(0x61) && control.clockDate.parts.hour == 3)
        #expect(control.typeIntoClock(0x1E) && control.clockDate.parts.hour == 15)
        #expect(!control.typeIntoClock(0x31))
        try list.setFocus(control, part: .clockHourDay)
        #expect(control.typeIntoClock(0x31) && control.typeIntoClock(0x32) && control.clockDate.parts.hour == 12)
        #expect(control.stepClock(arrow: .downButton) && control.clockDate.parts.hour == 11)
    }

    @Test func aLiveClockShowsNowAndTakesNothing() {
        let control = time()
        control.isLiveClock = true
        #expect(abs(control.clockDate.seconds - MacDate.now.seconds) <= 2)
        #expect(!control.supportsFocus && !control.stepClock(.clockHourDay, up: true))
    }

    @Test func itDrawsInItsRectangle() throws {
        for type in [ClockType.hourMinute, .hourMinuteSecond, .monthDayYear, .monthYear] {
            let control = time(type), plain = marks(control)
            #expect(plain.inside > 0 && plain.outside == 0)
            _ = try focused(control, .clock)
            #expect(marks(control).inside != plain.inside)
        }
        let tall = Control(kind: .clock(.hourMinute), bounds: Rect(top: 4, left: 8, bottom: 34, right: 148))
        #expect(marks(tall).outside == 0)
        let narrow = Control(kind: .clock(.hourMinuteSecond), bounds: Rect(top: 8, left: 8, bottom: 30, right: 40))
        #expect(marks(narrow).outside == 0)
    }

    @Test func aPopUpGroupBoxHoldsControlsUnderItsButton() {
        #expect(ControlKind(definitionID: 162) == .popUpGroupBox(isSecondary: false))
        #expect(ControlKind(definitionID: 166) == .popUpGroupBox(isSecondary: true))
        #expect(ControlKind.popUpGroupBox(isSecondary: true).definitionID == 166)
        let box = Control(kind: .popUpGroupBox(isSecondary: false), bounds: Rect(top: 2, left: 4, bottom: 38, right: 196))
        #expect(box.supportsEmbedding && box.valueKind == .range)
        #expect(box.hitTest(Point(v: 8, h: 40)) == .button)
        #expect(box.hitTest(Point(v: 32, h: 40)) == .none)
        let empty = marks(box)
        #expect(empty.inside > 0 && empty.outside == 0)
        box.text = Array("Fonts".utf8)
        #expect(marks(box).inside != empty.inside)
    }
}
