import Testing
@testable import GraphiteViews

// What HISegmentedView.h, HIComboBox.h and HIScrollView.h say of the models.

@Suite struct SegmentsTests {

    private func make(_ behaviors: [Segments.Behavior]) -> Segments {
        var segments = Segments()
        segments.count = behaviors.count
        for (index, behavior) in behaviors.enumerated() { segments.change(index + 1) { $0.behavior = behavior } }
        return segments
    }

    @Test func newSegmentsAreTheSimplest() {
        var segments = Segments()
        segments.count = 2
        #expect(segments[1] == Segments.Segment())
        #expect(segments[0] == nil && segments[3] == nil)
        segments.change(1) { $0.command = 5 }
        segments.count = 3
        #expect(segments[1]?.command == 5)
        segments.count = 0
        segments.count = 1
        #expect(segments[1]?.command == 0)
        segments.count = -1
        #expect(segments.count == 0)
    }

    @Test func theViewsValueIsItsRadioSegment() {
        var segments = make([.radio, .toggles, .radio])
        #expect(segments.selection == 0)
        segments.setValue(1, of: 2)
        segments.selection = 3
        #expect(segments.all.map(\.value) == [0, 1, 1])
        segments.selection = 2
        #expect(segments.all.map(\.value) == [0, 1, 0])
        #expect(segments.selection == 0)
    }

    @Test func clicks() {
        var segments = make([.radio, .radio, .toggles, .sticky, .momentary])
        for number in 1...5 {
            let isTaken = segments.click(number)
            #expect(isTaken)
        }
        #expect(segments.all.map(\.value) == [0, 1, 1, 1, 0])
        for number in 1...5 { segments.click(number) }
        #expect(segments.all.map(\.value) == [0, 1, 0, 1, 0])
        segments.change(1) { $0.isEnabled = false }
        #expect(!segments.click(1) && !segments.click(6) && !segments.click(0))
        #expect(segments.selection == 2)
    }
}

@Suite struct ComboBoxListTests {

    @Test func anIndexPastTheEndAppends() {
        var list = ComboBoxList(["a", "c"])
        #expect(list.insert("b", at: 1) == 1)
        #expect(list.insert("z", at: 99) == 3 && list.insert("y", at: -1) == 4)
        #expect(list.items == ["a", "b", "c", "z", "y"])
        #expect(list.remove(at: 0) && !list.remove(at: 4) && !list.remove(at: -1))
    }

    @Test func sortsWhenItsAttributeSays() {
        var list = ComboBoxList(["pear", "Apple"])
        #expect(list.items == ["pear", "Apple"])
        list.change(set: .sorts, clear: [])
        #expect(list.items == ["Apple", "pear"])
        #expect(list.append("banana") == 1)
        list.change(set: [], clear: .sorts)
        #expect(list.append("aardvark") == 3)
    }

    @Test func completes() {
        var list = ComboBoxList(["Apple", "Apricot"], attributes: .completes)
        #expect(list.completion(of: "ap") == "Apple" && list.completion(of: "apr") == "Apricot")
        #expect(list.completion(of: "") == nil && list.completion(of: "b") == nil)
        list.change(set: [], clear: .completes)
        #expect(list.completion(of: "ap") == nil)
    }
}

@Suite struct ScrollExtentTests {

    private func make(_ x: Double, _ y: Double) -> ScrollExtent {
        ScrollExtent(image: ViewSize(width: 300, height: 1000), view: ViewSize(width: 100, height: 200), line: ViewSize(width: 10, height: 20),
                     origin: ViewPoint(x: x, y: y))
    }

    @Test func goesNoFartherThanThereIs() {
        #expect(make(0, 0).origin(after: .pageDown) == ViewPoint(x: 0, y: 180))
        #expect(make(0, 700).origin(after: .pageDown) == ViewPoint(x: 0, y: 800))
        #expect(make(50, 100).origin(after: [.pageUp, .right]) == ViewPoint(x: 200, y: 0))
        #expect(make(5, 100).origin(after: [.bottom, .pageLeft]) == ViewPoint(x: 0, y: 800))
    }

    @Test func canNavigate() {
        #expect(!make(0, 0).canNavigate(.top) && !make(0, 0).canNavigate(.pageUp) && make(0, 0).canNavigate(.bottom))
        #expect(!make(0, 800).canNavigate(.pageDown) && make(0, 800).canNavigate(.top))
        var small = make(0, 0)
        small.image = ViewSize(width: 50, height: 50)
        #expect(small.fits && !small.canNavigate([.bottom, .right]))
    }
}
