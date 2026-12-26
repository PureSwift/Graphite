import GraphiteCore
import Graphite2D
import GraphiteViews
import Testing
@testable import GraphiteControls

// HISegmentedView.h: a segmented view's value is the number of the radio
// segment that is on; a click does what the segment's behavior says.

@Suite struct SegmentedControlTests {

    private let bounds = Rect(top: 10, left: 10, bottom: 34, right: 210)

    private func control(_ behaviors: Segments.Behavior...) -> Control {
        let made = Control(kind: .segmented, bounds: bounds)
        made.segments.count = behaviors.count
        for (index, behavior) in behaviors.enumerated() {
            made.segments.change(index + 1) {
                $0.behavior = behavior
                $0.contentWidth = 24
            }
        }
        return made
    }

    private func middle(_ rect: Rect) -> Point { Point(v: rect.top + 5, h: rect.left + 5) }

    @Test func theValueIsTheRadioSegment() {
        let view = control(.radio, .toggles, .radio)
        #expect(view.kind?.definitionID == nil && view.maximum == 3 && view.value == 0)
        view.value = 3
        #expect(view.value == 3 && view.segments.all.map(\.value) == [0, 0, 1])
        view.value = 2
        #expect(view.value == 0 && view.segments.all.map(\.value) == [0, 0, 0])
        view.segments.count = 1
        #expect(view.maximum == 1)
    }

    @Test func aPartIsASegmentsNumber() {
        let view = control(.radio, .toggles, .momentary)
        let rects = view.segmentRects
        #expect(rects.map(\.left) == [10, 50, 90] && rects.map(\.right) == [50, 90, 130] && rects[0].height == 20)
        #expect(view.hitTest(middle(rects[1])) == ControlPart(rawValue: 2))
        #expect(view.hitTest(Point(v: 15, h: 150)) == .none)
        view.segments.change(2) { $0.isEnabled = false }
        #expect(view.hitTest(middle(rects[1])) == .none)
        view.disable()
        #expect(view.hitTest(middle(rects[0])) == .disabled)
        #expect(!view.clickSegment(part: ControlPart(rawValue: 1)))
    }

    @Test func clicks() {
        let view = control(.radio, .toggles, .momentary)
        for part in Int16(1) ... 3 {
            let isTaken = view.clickSegment(part: ControlPart(rawValue: part))
            #expect(isTaken)
        }
        #expect(view.value == 1 && view.segments.all.map(\.value) == [1, 1, 0])
        let isTaken = view.clickSegment(part: ControlPart(rawValue: 4))
        #expect(!isTaken)
        #expect(!Control(kind: .button, bounds: bounds).clickSegment(part: .button))
    }

    @Test func segmentsAreAsWideAsTheirLabels() {
        let view = control(.radio, .radio)
        view.segments.change(1) { $0.label = "Icons"; $0.contentWidth = nil }
        view.segments.change(2) { $0.label = "More icons"; $0.contentWidth = nil }
        let first = view.segmentContentWidth(1), second = view.segmentContentWidth(2)
        #expect(first > 0 && second > first && view.segmentContentWidth(3) == 0)
        #expect(Double(view.segmentRects[0].width) == first + 16)
        let best = view.segmentedBestSize
        #expect(Double(best.width) == first + second + 32 && best.height == 20 && best.baseline < 0)
        view.segments.change(1) { $0.contentWidth = -4 }
        #expect(view.segmentContentWidth(1) == 0)
    }

    @Test func aSegmentPastTheEdgeIsCut() {
        let view = control(.radio, .radio, .radio)
        view.segments.change(1) { $0.contentWidth = 170 }
        #expect(view.segmentRects.map(\.right) == [196, 210, 210])
        #expect(view.segmentRects[2].isEmpty)
    }

    @Test func itDraws() {
        let area = Rect(top: 0, left: 0, bottom: 50, right: 220)
        func pixels(_ change: (Control) -> Void) -> [UInt32] {
            let buffer = PixelBuffer(bounds: area, format: .argb32)
            buffer.fill(area, with: buffer.value(for: .white))
            let view = control(.radio, .toggles, .momentary)
            change(view)
            view.draw(in: Port(pixels: buffer))
            var values: [UInt32] = []
            for v in area.top ..< area.bottom { for h in area.left ..< area.right { values.append(buffer.value(at: Point(v: v, h: h)) ?? 0) } }
            return values
        }
        let plain = pixels { _ in }
        let white = plain[0]
        #expect(plain.contains { $0 != white })
        #expect(pixels { $0.value = 1 } != plain)
        #expect(pixels { $0.segments.setValue(1, of: 3) } == plain)
        #expect(pixels { $0.segments.change(1) { $0.label = "A" } } != plain)
        #expect(pixels { $0.hilitedPart = ControlPart(rawValue: 2) } != plain)
        #expect(pixels { $0.hide() } == Array(repeating: white, count: plain.count))
    }
}
