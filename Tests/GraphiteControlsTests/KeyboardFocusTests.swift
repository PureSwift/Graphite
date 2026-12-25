import Testing
import GraphiteCore
import Graphite2D
@testable import GraphiteControls

// Keyboard focus, as the Control Manager's reference describes it: only in
// a window with a root control, in the order controls were added, passing
// over hidden and inactive ones when it moves but not when it is set.

@Suite struct KeyboardFocusTests {

    private func field(_ text: String = "", password: Bool = false) -> Control {
        let control = Control(kind: .editText(isPassword: password), bounds: Rect(top: 4, left: 4, bottom: 24, right: 124))
        control.text = Array(text.utf8)
        return control
    }

    private func window(_ controls: [Control]) throws -> ControlList {
        let list = ControlList()
        try list.createRoot()
        for control in controls { list.add(control) }
        return list
    }

    @Test func focusIsSetAndCleared() throws {
        let first = field(), second = field()
        let list = try window([first, second])
        #expect(list.focus == nil)
        try list.setFocus(first, part: .editText)
        #expect(list.focus === first)
        try list.setFocus(second, part: ControlPart(1))
        #expect(list.focus === second)
        #expect(second.focusedPart == .editText)
        #expect(first.focusedPart == .none)
        try list.setFocus(second, part: .none)
        #expect(list.focus == nil)
        try list.setFocus(first, part: .editText)
        list.clearFocus()
        #expect(list.focus == nil)
    }

    @Test func aHiddenOrInactiveControlCanBeGivenTheFocus() throws {
        let hidden = field(), inactive = field()
        hidden.isVisible = false
        inactive.isActive = false
        let list = try window([hidden, inactive])
        try list.setFocus(hidden, part: .editText)
        #expect(list.focus === hidden)
        try list.setFocus(inactive, part: .editText)
        #expect(list.focus === inactive)
    }

    @Test func focusIsRefused() throws {
        let button = Control(kind: .button, bounds: Rect(top: 0, left: 0, bottom: 20, right: 60))
        let list = try window([button])
        #expect(throws: MacError.controlDoesntSupportFocus) { try list.setFocus(button, part: .button) }
        #expect(throws: MacError.unknownControl) { try list.setFocus(field(), part: .editText) }
        let plain = ControlList(), lone = field()
        plain.add(lone)
        #expect(throws: MacError.noRootControl) { try plain.setFocus(lone, part: .editText) }
        #expect(throws: MacError.noRootControl) { try plain.advanceFocus() }
        // What the control can't do is told before what the window lacks,
        // and taking the focus away needs neither.
        let bar = Control(kind: .scrollBar, bounds: Rect(top: 0, left: 0, bottom: 100, right: 16))
        plain.add(bar)
        #expect(throws: MacError.controlDoesntSupportFocus) { try plain.setFocus(bar, part: ControlPart(-1)) }
        try plain.setFocus(bar, part: .none)
    }

    @Test func advancingGoesInTheOrderAdded() throws {
        let first = field("one"), hidden = field(), inactive = field(), last = field("last")
        let button = Control(kind: .button, bounds: Rect(top: 0, left: 0, bottom: 20, right: 60))
        hidden.isVisible = false
        inactive.isActive = false
        let list = try window([first, hidden, button, inactive, last])
        try list.advanceFocus()
        #expect(list.focus === first)
        #expect(first.selection == 0 ..< 3)
        try list.advanceFocus()
        #expect(list.focus === last)
        try list.advanceFocus()
        #expect(list.focus === first)
        try list.advanceFocus(backwards: true)
        #expect(list.focus === last)
        try list.advanceFocus(backwards: true)
        #expect(list.focus === first)
    }

    @Test func advancingWithNowhereToGoChangesNothing() throws {
        let only = field("text")
        let list = try window([only])
        try list.setFocus(only, part: .editText)
        only.selection = 1 ..< 1
        try list.advanceFocus()
        #expect(list.focus === only)
        #expect(only.selection == 1 ..< 1)
        let empty = try window([])
        try empty.advanceFocus()
        #expect(empty.focus == nil)
    }

    @Test func aRemovedControlLosesTheFocus() throws {
        let control = field()
        let list = try window([control])
        try list.setFocus(control, part: .editText)
        list.remove(control)
        #expect(list.focus == nil)
    }

    // MARK: A host's own control

    /// A control with parts 1 to `parts`, which notes what it is asked.
    private final class Host {
        let control = Control(kind: .userPane, bounds: Rect(top: 0, left: 0, bottom: 20, right: 60))
        var asked: [Int16] = []
        var part: Int16 = 0

        init(parts: Int16) {
            control.takesFocus = true
            control.focusHandler = { [unowned self] request in
                asked.append(request.rawValue)
                switch request {
                case .nextPart: part = part >= parts ? 0 : part + 1
                case .previousPart: part = part == 0 ? parts : part - 1
                default: part = request.rawValue <= parts ? request.rawValue : 0
                }
                return ControlPart(part)
            }
        }
    }

    @Test func aHostAnswersForItsParts() throws {
        let host = Host(parts: 2), text = field()
        let list = try window([host.control, text])
        try list.setFocus(host.control, part: ControlPart(2))
        #expect(host.control.focusedPart == ControlPart(2))
        // Taken away when another control gets it.
        try list.setFocus(text, part: .editText)
        #expect(host.asked == [2, 0] && list.focus === text)
        // A part it hasn't leaves nothing focused.
        #expect(throws: MacError.couldntSetFocus) { try list.setFocus(host.control, part: ControlPart(9)) }
        #expect(list.focus == nil)
        #expect(host.asked == [2, 0, 9])
    }

    @Test func advancingGoesThroughAHostsParts() throws {
        let host = Host(parts: 2), text = field()
        let list = try window([text, host.control])
        try list.advanceFocus()
        #expect(list.focus === text)
        try list.advanceFocus()
        #expect(host.control.focusedPart == ControlPart(1))
        try list.advanceFocus()
        #expect(host.control.focusedPart == ControlPart(2))
        try list.advanceFocus()
        #expect(list.focus === text)
        #expect(host.asked == [-1, -1, -1])
        try list.advanceFocus(backwards: true)
        #expect(host.control.focusedPart == ControlPart(2))
    }

    @Test func textKeepsTheFocusAHostRefuses() throws {
        let host = Host(parts: 0), text = field("a")
        let list = try window([text, host.control])
        try list.setFocus(text, part: .editText)
        try list.advanceFocus()
        #expect(list.focus === text)
        #expect(host.asked == [-1])
    }

    @Test func aHostWithNoHandlerTakesWhatIsAsked() throws {
        let control = Control(kind: .userPane, bounds: Rect(top: 0, left: 0, bottom: 20, right: 60)), text = field()
        control.takesFocus = true
        let list = try window([control, text])
        try list.setFocus(control, part: ControlPart(3))
        #expect(control.focusedPart == ControlPart(3))
        try list.advanceFocus()
        #expect(list.focus === text)
        try list.advanceFocus()
        #expect(control.focusedPart == ControlPart(1))
    }
}
