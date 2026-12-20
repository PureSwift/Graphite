import Testing
import GraphiteCore
import GraphiteEvents

private final class TestHost: EventLoopHost {
    var eventTime: Double = 0
    var deadline: Double?
    var wakeCount = 0
    func waitForEvents(until deadline: Double?, queue: EventQueue) { self.deadline = deadline }
    func wakeEventLoop() { wakeCount += 1 }
}

private final class WaitingHost: EventLoopHost, ClassicEventHost {
    var eventTime: Double = 0
    var ticks: UInt32 = 60
    var mouseLocation = Point(v: 5, h: 7)
    var modifiers: UInt16 = 0x100
    var onWait: (() -> Void)?
    func waitForEvents(until deadline: Double?, queue: EventQueue) {
        if let deadline { eventTime = deadline }
        onWait?()
    }
    func waitForClassicEvents(until deadline: Double, queue: ClassicEventQueue) {
        eventTime = deadline
        onWait?()
    }
    func wakeEventLoop() {}
}

@Suite struct EventTests {
    let key = EventType(eventClass: "keyb", kind: 1)
    let mouse = EventType(eventClass: "mous", kind: 1)

    @Test func parametersAreCopiedAndTyped() {
        var original = CarbonEvent(type: key, time: 3)
        original.setParameter("----", type: "long", bytes: [1, 2])
        var copy = original
        copy.setParameter("----", type: "TEXT", bytes: [3])
        #expect(original.parameter("----", type: "long")?.bytes == [1, 2])
        #expect(copy.parameter("----", type: "long") == nil)
        #expect(copy.parameter("----")?.bytes == [3])
    }

    @Test func prioritiesFilteringAndPeek() {
        let queue = EventQueue()
        queue.post(CarbonEvent(type: key, time: 1))
        queue.post(CarbonEvent(type: mouse, time: 2), priority: .high)
        queue.post(CarbonEvent(type: key, time: 3), priority: .high)
        #expect(queue.receive(matching: [key], remove: false)?.time == 3)
        #expect(queue.count == 3)
        #expect(queue.receive()?.time == 2)
        #expect(queue.receive()?.time == 3)
        #expect(queue.receive()?.time == 1)
    }

    @Test func classicPeekAndFlushStop() {
        let queue = ClassicEventQueue()
        for kind: UInt16 in [1, 3, 1, 3] { queue.post(ClassicEvent(what: kind)) }
        #expect(queue.next(mask: 1 << 3, remove: false)?.what == 3)
        queue.flush(mask: 1 << 1, stopMask: 1 << 3)
        #expect(queue.next(mask: 0xffff)?.what == 3)
        #expect(queue.next(mask: 0xffff)?.what == 1)
    }

    @Test func classicHighLevelEventMask() {
        let queue = ClassicEventQueue()
        queue.post(ClassicEvent(what: 23, message: 42))
        #expect(queue.next(mask: 0x0002) == nil)
        #expect(queue.next(mask: 0x0400, remove: false)?.message == 42)
        #expect(queue.next(mask: 0xffff)?.message == 42)

        queue.post(ClassicEvent(what: 15))
        #expect(queue.next(mask: 0x8000)?.what == 15)
        // Kinds 16 to 22 match no mask.
        queue.post(ClassicEvent(what: 16))
        #expect(queue.next(mask: 0xffff) == nil)
    }

    /// As Mac OS 9.2.2 did (ReferenceTests/Retro68,
    /// HighLevelEvents-macos-9.2.2-ppc.txt).
    @Test func classicHighLevelEventsStayApart() {
        let queue = ClassicEventQueue()
        // FlushEvents neither removes a high-level event nor stops at one.
        queue.post(ClassicEvent(what: 12, message: 21))
        queue.post(ClassicEvent(what: 23, message: 3))
        queue.post(ClassicEvent(what: 12, message: 22))
        queue.flush(mask: 1 << 12, stopMask: 0x0400)
        #expect(queue.next(mask: 0xffff)?.message == 3)
        #expect(queue.next(mask: 0xffff) == nil)
        queue.post(ClassicEvent(what: 23, message: 1))
        queue.flush(mask: 0xffff)
        #expect(queue.next(mask: 0x0400, remove: false)?.message == 1)
        // A low-level event comes first, though posted after.
        queue.post(ClassicEvent(what: 23, message: 2))
        queue.post(ClassicEvent(what: 12, message: 12))
        #expect([queue.next(mask: 0xffff), queue.next(mask: 0xffff), queue.next(mask: 0xffff)].map { $0?.message } == [12, 1, 2])
        // Tagged events are found while queued.
        queue.post(ClassicEvent(what: 23), tag: 7)
        #expect(queue.contains(tag: 7))
        _ = queue.next(mask: 0x0400)
        #expect(!queue.contains(tag: 7))
    }

    @Test func handlerChainsAndChanges() {
        let target = EventTarget()
        var order: [Int] = []
        target.install(types: [key]) { _, _ in order.append(1); return .handled }
        let top = target.install(types: [key]) { event, next in
            order.append(2)
            let result = next(&event)
            order.append(3)
            return result
        }
        var event = CarbonEvent(type: key, time: 0)
        #expect(target.send(&event) == .handled)
        #expect(order == [2, 1, 3])
        target.removeTypes([key], from: top)
        order.removeAll()
        #expect(target.send(&event) == .handled)
        #expect(order == [1])
    }

    @Test func sendingToEveryHandlerPreservesFirstStatus() {
        let target = EventTarget()
        var order: [Int] = []
        target.install(types: [key]) { _, _ in order.append(1); return .handled }
        target.install(types: [key]) { _, _ in order.append(2); return .notHandled }
        let first = target.install(types: [key]) { _, _ in order.append(3); return .error(-50) }
        var event = CarbonEvent(type: key, time: 0)

        #expect(target.send(&event, toAllHandlers: true) == .error(-50))
        #expect(order == [3, 2, 1])
        target.remove(first)
        order.removeAll()
        #expect(target.send(&event, toAllHandlers: true) == .handled)
        #expect(order == [2, 1])
    }

    @Test func hostLoopAndTimers() {
        let host = TestHost()
        let loop = EventLoop(host: host)
        var fired: [UInt64] = []
        let timer = loop.installTimer(delay: 2) { fired.append($0) }
        #expect(!loop.runOne(until: 10))
        #expect(host.deadline == 2)
        host.eventTime = 2
        #expect(loop.runOne())
        #expect(fired == [timer])
        #expect(!loop.runOne(until: 2))
    }

    @Test func suspendedAndOneShotTimersCanBeRescheduled() {
        let host = TestHost()
        let loop = EventLoop(host: host)
        var fired: [UInt64] = []
        let timer = loop.installTimer(delay: -1, interval: -1) { fired.append($0) }
        #expect(!loop.runOne(until: 10))
        #expect(host.deadline == 10)
        loop.setTimer(timer, delay: 1)
        host.eventTime = 1
        #expect(loop.runOne())
        #expect(fired == [timer])
        #expect(!loop.runOne(until: 10))
        #expect(host.deadline == 10)
        loop.setTimer(timer, delay: 2)
        host.eventTime = 3
        #expect(loop.runOne())
        #expect(fired == [timer, timer])
        loop.removeTimer(timer)
        loop.setTimer(timer, delay: 0)
        #expect(!loop.runOne(until: 10))
    }

    @Test func inputState() {
        let input = InputState()
        input.setKey(42, down: true)
        #expect(input.isKeyDown(42))
        #expect(input.keyMap[5] == 4)
        input.setKey(42, down: false)
        #expect(!input.isKeyDown(42))
        input.buttons = 1
        #expect(input.buttonDown)
    }

    @Test func receiveWaitsForMatchingEventsAndTimers() {
        let host = WaitingHost()
        let loop = EventLoop(host: host)
        loop.post(CarbonEvent(type: mouse, time: 1))
        loop.installTimer(delay: 2) { _ in loop.post(CarbonEvent(type: key, time: 2)) }
        if case .event(let event) = loop.receive(matching: [key], timeout: 5, remove: false) {
            #expect(event.time == 2)
        } else { Issue.record("Expected matching event") }
        #expect(loop.queue.count == 2)
        if case .timedOut = loop.receive(matching: [EventType(eventClass: "none", kind: 1)], timeout: 0) {} else {
            Issue.record("Expected timeout")
        }
    }

    @Test func classicWaitReturnsNullStateOrPostedEvent() {
        let host = WaitingHost()
        let manager = ClassicEventManager(host: host)
        let empty = manager.waitNext(mask: 2, sleepTicks: 30)
        #expect(!empty.found && empty.event.what == 0)
        #expect(empty.event.where_ == Point(v: 5, h: 7))
        #expect(empty.event.modifiers == 0x100)
        host.onWait = { manager.queue.post(ClassicEvent(what: 1, message: 42)) }
        let received = manager.waitNext(mask: 2, sleepTicks: 60)
        #expect(received.found && received.event.message == 42)
    }

    @Test func registeredHotKeyDeliversItsIdentifier() {
        let target = EventTarget()
        let registry = HotKeyRegistry()
        var identifier: [UInt8] = []
        target.install(types: [EventType(eventClass: "keyb", kind: 5)]) { event, _ in
            identifier = event.parameter("----", type: "hkid")?.bytes ?? []
            return .handled
        }
        #expect(registry.register(keyCode: 12, modifiers: 256, id: HotKeyID(signature: "TEST", id: 7), target: target))
        #expect(!registry.register(keyCode: 12, modifiers: 256, id: HotKeyID(signature: "TEST", id: 8), target: target))
        #expect(registry.send(keyCode: 12, modifiers: 256, pressed: true, time: 1) == .handled)
        #expect(identifier == [84, 69, 83, 84, 0, 0, 0, 7])
        registry.unregister(keyCode: 12, modifiers: 256)
        #expect(registry.send(keyCode: 12, modifiers: 256, pressed: true, time: 1) == .notHandled)
    }

    @Test func removingAndRetypingAnUnknownHandlerIsReported() {
        let target = EventTarget()
        let type = EventType(eventClass: "test", kind: 1)
        let id = target.install(types: [type]) { _, _ in .handled }
        #expect(target.addTypes([EventType(eventClass: "test", kind: 2)], to: id))
        #expect(target.removeTypes([type], from: id))
        #expect(target.remove(id))
        #expect(!target.remove(id))
        #expect(!target.addTypes([type], to: id))
        #expect(!target.removeTypes([type], from: id))
    }

    @Test func unregisteringAHotKeyNotRegisteredIsReported() {
        let registry = HotKeyRegistry()
        #expect(registry.register(keyCode: 0, modifiers: 256, id: HotKeyID(signature: "abcd", id: 7), target: EventTarget()))
        #expect(registry.unregister(keyCode: 0, modifiers: 256))
        #expect(!registry.unregister(keyCode: 0, modifiers: 256))
    }
}

extension EventTests {
    @Test func motionCoalescingAndAcquisition() {
        let queue = EventQueue()
        let motion = EventType(eventClass: "mous", kind: 5)
        queue.post(CarbonEvent(type: key, time: 0))
        queue.post(CarbonEvent(type: motion, time: 1))
        queue.post(CarbonEvent(type: motion, time: 2))
        #expect(queue.acquireFirstMatchingEvent([motion])?.time == 2)
        #expect(queue.acquireFirstMatchingEvent()?.time == 0)
        #expect(queue.count == 2)
        #expect(queue.setMouseCoalescingEnabled(false))
        queue.post(CarbonEvent(type: motion, time: 3))
        #expect(queue.count == 3)
        #expect(!queue.setMouseCoalescingEnabled(true))
    }

    @Test func idleTransitions() {
        var timer = IdleTimer(now: 0, delay: 2, interval: 1)
        #expect(timer.input(at: 1) == nil)
        #expect(timer.fire(at: 2) == nil)
        #expect(timer.fire(at: 3) == .started)
        #expect(timer.fire(at: 4) == .idling)
        #expect(timer.input(at: 4.5) == .stopped)
        #expect(timer.fire(at: 6.5) == .started)
        var once = IdleTimer(now: 0, delay: 1, interval: 0)
        #expect(once.fire(at: 1) == .started)
        #expect(once.fire(at: 5) == nil)
        #expect(once.input(at: 6) == .stopped)
        #expect(once.fire(at: 7) == .started)
    }
}

extension EventTests {
    @Test func idleTimerInputAndRemoval() {
        let host = TestHost()
        let loop = EventLoop(host: host)
        var messages: [IdleTimer.Message] = []
        loop.installIdleTimer(delay: 1) { id, message in
            messages.append(message)
            if message == .stopped { loop.removeTimer(id) }
        }
        host.eventTime = 1
        #expect(loop.runOne())
        loop.post(CarbonEvent(type: key, time: 1))
        #expect(loop.runOne())
        host.eventTime = 3
        #expect(!loop.runOne())
        #expect(messages == [.started, .stopped])
    }
}
