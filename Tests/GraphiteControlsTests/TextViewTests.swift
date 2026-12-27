import GraphiteControls
import GraphiteCore
import Testing

// A text view, whose text is the host's.

@Suite struct TextViewTests {

    @Test func aTextViewHasNoClassicDefinition() {
        #expect(ControlKind.textView.definitionID == nil)
    }

    @Test func aTextViewIsHitInItsText() {
        let view = Control(kind: .textView, bounds: Rect(left: 10, top: 10, right: 100, bottom: 60))
        #expect(view.hitTest(Point(v: 20, h: 20)) == .editText)
        #expect(view.hitTest(Point(v: 5, h: 20)) == ControlPart.none)
        #expect(!view.isEditText && !view.supportsEmbedding)
    }

    @Test func aTextViewTakesTheFocusWhenItsHostSaysSo() throws {
        let view = Control(kind: .textView, bounds: Rect(left: 0, top: 0, right: 100, bottom: 60))
        let list = ControlList()
        _ = try list.createRoot()
        list.add(view)
        #expect(throws: MacError.controlDoesntSupportFocus) { try list.setFocus(view, part: .editText) }
        view.takesFocus = true
        try list.setFocus(view, part: .editText)
        #expect(list.focus === view)
    }
}
