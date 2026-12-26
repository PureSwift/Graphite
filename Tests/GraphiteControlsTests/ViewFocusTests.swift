import GraphiteCore
@testable import GraphiteControls
import Testing

// The focus as Mac OS X 10.5.8 moved it among the same views
// (ReferenceTests/Carbon, HIView-macos-10.5.8-ppc.txt, "Focus"): b and d in a,
// then g and h beside it.

@Suite struct ViewFocusTests {

    private final class Told { var asked: [String] = [] }

    private let list = ControlList()
    private let told = Told()
    private let root: Control, a: Control, b: Control, d: Control, g: Control, h: Control

    init() throws {
        let told = told
        func make(_ name: String, focusable: Bool = true) -> Control {
            let made = Control(kind: .userPane, bounds: Rect(top: 0, left: 0, bottom: 20, right: 50))
            made.supportsEmbedding = true
            // One part, the third, that the focus moves on from.
            var has = false
            made.focusHandler = { part in
                told.asked.append("\(name)\(part.rawValue)")
                guard focusable, part != .none else { has = false; return .none }
                if part == .nextPart || part == .previousPart { has.toggle(); return has ? ControlPart(3) : .none }
                has = true
                return part
            }
            made.takesFocus = true
            return made
        }
        root = try list.createRoot()
        (a, b, d, g, h) = (make("a", focusable: false), make("b"), make("d"), make("g"), make("h"))
        for each in [a, b, d, g, h] { list.add(each) }
        for each in [b, d] { try list.embed(each, in: a) }
    }

    private var focused: String {
        guard let focus = list.focus else { return "-" }
        return focus === a ? "a" : focus === b ? "b" : focus === d ? "d" : focus === g ? "g" : "h"
    }

    private func advance(_ count: Int, backwards: Bool = false) throws -> String {
        var order = ""
        for _ in 0 ..< count {
            try list.advanceViewFocus(in: root, backwards: backwards)
            order += focused
        }
        return order
    }

    @Test func theFocusGoesThroughTheHierarchy() throws {
        #expect(try advance(6) == "bdghbd")
        #expect(try advance(6, backwards: true) == "bhgdbh")
    }

    @Test func aRefusedFocusGoesBack() throws {
        try list.setViewFocus(b, part: ControlPart(3))
        told.asked = []
        #expect(throws: MacError.couldntSetFocus) { try list.setViewFocus(a, part: ControlPart(3)) }
        #expect(focused == "b" && b.focusedPart == ControlPart(3) && told.asked == ["b0", "a3", "b3"])
        try list.setViewFocus(b, part: .none)
        #expect(focused == "-")
    }

    @Test func withoutWrappingTheLastLosesIt() throws {
        try list.setViewFocus(h, part: ControlPart(3))
        #expect(throws: MacError.couldntSetFocus) { try list.advanceViewFocus(in: root, wraps: false) }
        #expect(focused == "-")
    }

    @Test func theNextCanBeChosen() throws {
        #expect(throws: MacError.parameter) { try b.setNextFocus(h) }
        #expect(throws: MacError.parameter) { try a.setFirstFocus(h) }
        try a.setFirstFocus(d)
        try a.setNextFocus(h)
        try list.setViewFocus(d, part: ControlPart(3))
        #expect(try advance(1) == "h")
        #expect(try advance(1, backwards: true) == "d")
        try a.setNextFocus(nil)
        #expect(try advance(1) == "g")
        try a.setNextFocus(h)
        try list.withdraw(h)
        #expect(a.nextFocus == nil)
    }

    @Test func theHiddenAndDisabledAreLeftOut() throws {
        try list.setViewFocus(b, part: ControlPart(3))
        d.disable()
        g.hide()
        #expect(try advance(1) == "h")
        a.disable()
        #expect(try advance(1) == "h")
    }

    @Test func aPartOfTheWindowKeepsIt() throws {
        try list.setViewFocus(d, part: ControlPart(3))
        try list.advanceViewFocus(in: a)
        #expect(focused == "b")
        try list.setViewFocus(h, part: ControlPart(3))
        try list.withdraw(b)
        d.disable()
        #expect(throws: MacError.couldntSetFocus) { try list.advanceViewFocus(in: a) }
        #expect(focused == "-")
    }

    @Test func editTextAndListBoxesAreLeft() throws {
        let list = ControlList(), root = try list.createRoot()
        let text = Control(kind: .editText(isPassword: false), bounds: .zero, title: "Name"), other = Control(kind: .editText(isPassword: false), bounds: .zero)
        let box = Control(kind: .listBox(sizesItself: false), bounds: .zero)
        for each in [text, box, other] { list.add(each) }
        try list.advanceViewFocus(in: root)
        #expect(list.focus === text)
        try list.advanceViewFocus(in: root)
        #expect(list.focus === box)
        try list.advanceViewFocus(in: root)
        #expect(list.focus === other)
        // The Control Manager's own call leaves a list box too.
        try list.setFocus(box, part: .listBox)
        try list.advanceFocus()
        #expect(list.focus === other)
    }
}
