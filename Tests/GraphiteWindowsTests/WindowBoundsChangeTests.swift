import Testing
import GraphiteCore
import Graphite2D
import GraphiteWindows

@Suite struct WindowBoundsChangeTests {

    private let content = Rect(top: 100, left: 100, bottom: 200, right: 300)

    private func makeWindow() throws -> (WindowManager, Window) {
        let manager = WindowManager(quickDraw: QuickDraw(screens: [GraphicsDevice.screen(width: 640, height: 480)]))
        return (manager, try manager.newWindow(windowClass: .document, attributes: .standardDocument, bounds: content))
    }

    @Test func movingAndSizing() throws {
        let (manager, window) = try makeWindow()
        var asked: [WindowBoundsChange] = [], told: [WindowBoundsChange] = []
        manager.boundsWillChange = { asked.append($1); return nil }
        manager.boundsDidChange = { told.append($1) }
        window.move(h: 110, v: 120)
        let moved = Rect(top: 120, left: 110, bottom: 220, right: 310)
        #expect(asked == [WindowBoundsChange(original: content, previous: content, current: moved)])
        #expect(asked == told)
        #expect(told[0].isMoved && !told[0].isSized)
        window.size(width: 50, height: 60)
        #expect(told.count == 2 && asked == told)
        #expect(told[1].previous == moved && !told[1].isMoved && told[1].isSized)
        // Nothing changes: nobody is told.
        window.size(width: 50, height: 60)
        window.move(h: 110, v: 120)
        #expect(told.count == 2 && asked.count == 2)
    }

    @Test func theHostChoosesOthers() throws {
        let (manager, window) = try makeWindow()
        let wanted = Rect(top: 100, left: 150, bottom: 180, right: 350)
        var told: [Rect] = []
        manager.boundsWillChange = { _, _ in wanted }
        manager.boundsDidChange = { told.append($1.current) }
        window.move(h: 400, v: 300)
        #expect(window.contentBounds == wanted)
        #expect(told == [wanted])
        // Kept where it was: no change to tell of.
        window.move(h: 400, v: 300)
        #expect(window.contentBounds == wanted && told.count == 1)
    }

    @Test func reasons() throws {
        let (manager, window) = try makeWindow()
        var told: [WindowBoundsChange] = []
        manager.boundsDidChange = { told.append($1) }
        window.show()
        WindowDrag(window: window, start: Point(v: 90, h: 120), limit: Rect(top: 0, left: 0, bottom: 480, right: 640))
            .end(at: Point(v: 95, h: 130))
        #expect(WindowGrow(window: window, start: Point(v: 200, h: 300), limits: Rect(top: 20, left: 20, bottom: 400, right: 400))
            .end(at: Point(v: 210, h: 290)))
        window.zoom()
        window.zoom()
        window.move(h: 1, v: 50)
        #expect(told.map(\.reason) == [.drag, .resize, .zoom, .zoom, .call])
        #expect(told[0].original == content)
    }

    /// The changes of one drag share what the bounds were before it.
    @Test func theOriginalBoundsOfADrag() throws {
        let (manager, window) = try makeWindow()
        var told: [WindowBoundsChange] = []
        manager.boundsDidChange = { told.append($1) }
        window.changingBounds(for: .drag) {
            window.move(h: 110, v: 100)
            window.move(h: 120, v: 100)
        }
        #expect(told.map(\.original) == [content, content])
        #expect(told.map(\.previous.left) == [100, 110])
    }

    /// A resize the host refuses changed nothing.
    @Test func aRefusedResize() throws {
        let (manager, window) = try makeWindow()
        manager.boundsWillChange = { $1.previous }
        #expect(!WindowGrow(window: window, start: Point(v: 200, h: 300), limits: Rect(top: 20, left: 20, bottom: 400, right: 400))
            .end(at: Point(v: 210, h: 290)))
        #expect(window.contentBounds == content)
    }

    /// Bounds the host sets while it is asked are set, and not asked about.
    @Test func changesMadeWhileAsked() throws {
        let (manager, window) = try makeWindow()
        var count = 0
        manager.boundsWillChange = { window, change in
            count += 1
            window.move(h: 5, v: 60)
            return change.current
        }
        window.move(h: 200, v: 200)
        #expect(count == 1)
        #expect(window.contentBounds.topLeft == Point(v: 200, h: 200))
    }
}
