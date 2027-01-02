import Testing
import GraphiteCore
import Graphite2D
import GraphiteWindows

@Suite struct WindowChangeTests {

    /// Windows by name, and what their manager told of them.
    private final class Log {
        let manager = WindowManager(quickDraw: QuickDraw(screens: [GraphicsDevice.screen(width: 640, height: 480)]))
        var names: [(window: Window, name: String)] = []
        var told: [String] = []

        init() {
            manager.changeObserver = { [unowned self] window, change in
                told.append("\(names.first { $0.window === window }?.name ?? "?") \(change)")
            }
        }

        func make(_ name: String, _ windowClass: WindowClass = .document, attributes: WindowAttributes = []) throws -> Window {
            let made = try manager.newWindow(windowClass: windowClass, attributes: attributes,
                                             bounds: Rect(top: 40, left: 40, bottom: 140, right: 140))
            names.append((made, name))
            return made
        }

        func take() -> [String] {
            defer { told = [] }
            return told
        }
    }

    @Test func showingAndHiding() throws {
        let log = Log()
        let a = try log.make("a"), b = try log.make("b")
        #expect(log.take().isEmpty)
        a.show()
        #expect(log.take() == ["a showing", "a shown", "a activated"])
        b.show()
        #expect(log.take() == ["b showing", "b shown", "a deactivated", "b activated"])
        b.show()
        #expect(log.take().isEmpty)
        b.hide()
        #expect(log.take() == ["b hiding", "b hidden", "b deactivated", "a activated"])
        b.hide()
        #expect(log.take().isEmpty)
    }

    @Test func selectingAndReordering() throws {
        let log = Log()
        let a = try log.make("a"), b = try log.make("b")
        a.show()
        b.show()
        _ = log.take()
        a.select()
        #expect(log.take() == ["b deactivated", "a activated"])
        a.select()
        #expect(log.take().isEmpty)
        a.sendBehind(b)
        #expect(log.take() == ["a deactivated", "b activated"])
        b.activate(false)
        #expect(log.take() == ["b deactivated"])
        a.activate(true)
        #expect(log.take() == ["a activated"])
    }

    @Test func palettesAreActiveApart() throws {
        let log = Log()
        let a = try log.make("a"), palette = try log.make("palette", .floating)
        a.show()
        _ = log.take()
        palette.show()
        #expect(log.take() == ["palette showing", "palette shown", "palette activated"])
        #expect(a.isActive && palette.isActive)
        let passive = try log.make("passive", attributes: .noActivates)
        passive.show()
        #expect(log.take() == ["passive showing", "passive shown"])
    }

    @Test func showHideActivatesNothing() throws {
        let log = Log()
        let a = try log.make("a"), b = try log.make("b")
        a.show()
        _ = log.take()
        b.showHide(true)
        #expect(log.take() == ["b showing", "b shown"])
        a.showHide(false)
        #expect(log.take() == ["a hiding", "a hidden"])
    }

    @Test func aWindowDisposedOfIsToldNothing() throws {
        let log = Log()
        let a = try log.make("a"), b = try log.make("b")
        a.show()
        b.show()
        _ = log.take()
        b.dispose()
        #expect(log.take() == ["a activated"])
        #expect(a.isActive)
    }

    @Test func theObserverCanChangeWindows() throws {
        let log = Log()
        let a = try log.make("a"), b = try log.make("b")
        a.show()
        // Hidden again as soon as it is shown: it never becomes active.
        var told: [String] = []
        log.manager.changeObserver = { window, change in
            told.append("\(window === a ? "a" : "b") \(change)")
            if window === b, change == .shown { b.hide() }
        }
        b.show()
        #expect(!b.isVisible && a.isActive)
        #expect(told == ["b showing", "b shown", "b hiding", "b hidden"])
        // Disposed of while it is being shown.
        log.manager.changeObserver = { window, change in if change == .showing { window.dispose() } }
        b.show()
        #expect(!b.isVisible && log.manager.windows.count == 1)
    }
}
