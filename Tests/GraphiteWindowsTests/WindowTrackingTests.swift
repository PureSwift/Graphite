import Testing
import Foundation
import GraphiteCore
import Graphite2D
import GraphiteWindows

/// TrackGoAway and DragWindow against what Mac OS 9.2.2 did with the same
/// presses and releases (ReferenceTests/Retro68, TrackingCapture.c).
@Suite struct WindowTrackingTests {

    private struct Step {
        var press: Point
        var release: Point
        var result: String
        var after: String
    }

    /// The window steps of the capture, 1 to 7.
    private static let steps: [Step] = {
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
            .deletingLastPathComponent().deletingLastPathComponent()
        let data = try! Data(contentsOf: root.appendingPathComponent("ReferenceTests/Retro68/Tracking-macos-9.2.2-ppc.txt"))
        let lines = String(decoding: data, as: UTF8.self).split(separator: "\r").map(String.init)
        func point(_ text: String, after key: String) -> Point {
            let rest = text[text.range(of: key + " (")!.upperBound...]
            let n = rest.prefix { $0 != ")" }.split(separator: ",").map { Int16($0)! }
            return Point(v: n[0], h: n[1])
        }
        return lines.indices.filter { lines[$0].hasPrefix("# step ") }.prefix(7).map {
            Step(press: point(lines[$0], after: "press"), release: point(lines[$0 + 2], after: "released"),
                 result: lines[$0 + 2], after: lines[$0 + 4])
        }
    }()

    private static func content(_ text: String, _ name: String) -> Rect {
        let rest = text[text.range(of: " \(name) content (")!.upperBound...]
        let n = rest.prefix { $0 != ")" }.split(separator: ",").map { Int16($0)! }
        return Rect(top: n[0], left: n[1], bottom: n[2], right: n[3])
    }

    private struct Desktop {
        let manager: WindowManager
        let window: Window
        let rear: Window
    }

    /// The probe's two windows: the rear one made first.
    private func desktop() throws -> Desktop {
        let manager = WindowManager(quickDraw: QuickDraw(screens: [GraphicsDevice.screen(width: 640, height: 480)]))
        let definition = try #require(ClassicWindowDefinition(procID: 4))
        let kind = definition.kind(goAway: true)
        func make(_ bounds: Rect) throws -> Window {
            let window = try manager.newWindow(windowClass: kind.windowClass, attributes: kind.attributes,
                                               bounds: bounds, definition: definition)
            window.show()
            return window
        }
        let rear = try make(Rect(top: 300, left: 120, bottom: 400, right: 360))
        let window = try make(Rect(top: 150, left: 200, bottom: 270, right: 440))
        window.select()
        return Desktop(manager: manager, window: window, rear: rear)
    }

    @Test func closeBoxIsChosenOnlyWhenReleasedOnIt() throws {
        for step in Self.steps[0 ... 1] {
            let desktop = try desktop()
            #expect(desktop.window.isTracking(.closeBox, at: step.press))
            let chosen = step.result.contains("TrackGoAway -> 1 ")
            #expect(desktop.window.isTracking(.closeBox, at: step.release) == chosen, "\(step.result)")
        }
    }

    @Test func dragsAsTheCaptureDid() throws {
        let limit = Rect(top: 60, left: 60, bottom: 400, right: 500)
        for step in Self.steps[2 ... 6] {
            let desktop = try desktop()
            let dragged = step.result.contains("DragWindow rear ") ? desktop.rear : desktop.window
            WindowDrag(window: dragged, start: step.press, limit: limit).end(at: step.release)
            #expect(desktop.window.contentBounds == Self.content(step.after, "window"), "\(step.result)")
            #expect(desktop.rear.contentBounds == Self.content(step.after, "rear"), "\(step.result)")
            #expect(desktop.manager.frontWindow === (step.after.hasSuffix("front rear") ? desktop.rear : desktop.window))
        }
    }

    @Test func noOutlineOutsideTheLimit() throws {
        let desktop = try desktop()
        let drag = WindowDrag(window: desktop.window, start: Point(v: 136, h: 240),
                              limit: Rect(top: 60, left: 60, bottom: 400, right: 500))
        #expect(drag.offset(at: Point(v: 166, h: 279)) == Point(v: 30, h: 39))
        #expect(drag.offset(at: Point(v: 136, h: 514)) == nil)
    }
}
