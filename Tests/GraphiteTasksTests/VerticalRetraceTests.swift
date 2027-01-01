import Synchronization
import Testing
import GraphiteCore
import GraphiteTasks

/// What ran, in order.
private final class Log: Sendable {

    private let entries = Mutex<[UInt32]>([])

    var ran: [UInt32] { entries.withLock { $0 } }

    func append(_ entry: UInt32) {
        entries.withLock { $0.append(entry) }
    }
}

@Suite struct VerticalRetraceTests {

    private func task(_ id: UInt32, count: Int16, phase: Int16 = 0, log: Log) -> VBLTask {
        VBLTask(id: .init(rawValue: id), count: count, phase: phase) { task, _ in log.append(task.id.rawValue) }
    }

    @Test func tasksRunWhenTheirCountsReachZero() {
        let log = Log()
        var manager = VerticalRetraceManager()
        manager.install(task(1, count: 3, log: log))
        manager.install(task(2, count: 1, log: log))
        manager.install(task(3, count: 2, log: log))
        #expect(manager.tasks.map(\.id.rawValue) == [1, 2, 3])

        manager.retrace()
        #expect(log.ran == [2])
        #expect(manager.task(.init(rawValue: 1))?.count == 2)
        manager.retrace()
        #expect(log.ran == [2, 3])
        manager.retrace()
        #expect(log.ran == [2, 3, 1])
        // Each ran once and was taken out.
        #expect(manager.tasks.isEmpty)
        manager.retrace(count: 5)
        #expect(log.ran == [2, 3, 1])
        #expect(manager.ticks == 8)
    }

    @Test func tasksDueTogetherRunInTheOrderInstalled() {
        let log = Log()
        var manager = VerticalRetraceManager()
        for id in [5, 2, 9] as [UInt32] { manager.install(task(id, count: 2, log: log)) }
        manager.retrace(count: 2)
        #expect(log.ran == [5, 2, 9])
    }

    @Test func aTaskThatSetsItsCountRunsAgain() {
        let log = Log()
        var manager = VerticalRetraceManager()
        manager.install(VBLTask(id: .init(rawValue: 1), count: 2) { task, _ in
            log.append(task.id.rawValue)
            if log.ran.count < 3 { task.count = 2 }
        })
        manager.retrace(count: 3)
        #expect(log.ran == [1])
        #expect(manager.tasks.first?.count == 1)
        manager.retrace(count: 10)
        #expect(log.ran == [1, 1, 1])
        #expect(manager.tasks.isEmpty)
    }

    @Test func phaseDelaysTheFirstRunOnly() {
        let log = Log()
        var manager = VerticalRetraceManager()
        manager.install(VBLTask(id: .init(rawValue: 1), count: 4) { task, _ in
            log.append(1)
            task.count = 4
        })
        manager.install(VBLTask(id: .init(rawValue: 2), count: 4, phase: 2) { task, _ in
            log.append(2)
            task.count = 4
        })
        #expect(manager.task(.init(rawValue: 2))?.count == 6)
        manager.retrace(count: 12)
        // Task 1 at retraces 4, 8 and 12; task 2 at 6 and 10.
        #expect(log.ran == [1, 2, 1, 2, 1])
    }

    @Test func removing() throws {
        let log = Log()
        var manager = VerticalRetraceManager()
        manager.install(task(1, count: 2, log: log))
        manager.retrace()
        let removed = try manager.remove(.init(rawValue: 1))
        #expect(removed.count == 1)
        manager.retrace(count: 3)
        #expect(log.ran.isEmpty)
        #expect(throws: MacError.queue) { try manager.remove(.init(rawValue: 1)) }
        #expect(throws: MacError.queue) { try manager.remove(.init(rawValue: 7)) }
    }

    @Test func aTaskRemovesALaterOneDuringARetrace() {
        let log = Log()
        var manager = VerticalRetraceManager()
        manager.install(VBLTask(id: .init(rawValue: 1), count: 1) { _, manager in
            log.append(1)
            _ = try? manager.remove(.init(rawValue: 2))
        })
        manager.install(task(2, count: 1, log: log))
        manager.install(task(3, count: 1, log: log))
        manager.retrace()
        #expect(log.ran == [1, 3])
        #expect(manager.tasks.isEmpty)
    }

    @Test func aTaskRemovesItselfDuringARetrace() {
        let log = Log()
        var manager = VerticalRetraceManager()
        manager.install(VBLTask(id: .init(rawValue: 1), count: 1) { task, manager in
            log.append(1)
            // Its count is set, but it took itself out: it doesn't stay.
            task.count = 1
            _ = try? manager.remove(task.id)
        })
        manager.install(task(2, count: 1, log: log))
        manager.retrace(count: 3)
        #expect(log.ran == [1, 2])
        #expect(manager.tasks.isEmpty)
    }

    @Test func aTaskRemovesAnEarlierOneDuringARetrace() {
        let log = Log()
        var manager = VerticalRetraceManager()
        manager.install(task(1, count: 5, log: log))
        manager.install(VBLTask(id: .init(rawValue: 2), count: 1) { _, manager in
            log.append(2)
            _ = try? manager.remove(.init(rawValue: 1))
        })
        manager.install(task(3, count: 1, log: log))
        manager.retrace()
        // The task after the one that ran isn't skipped.
        #expect(log.ran == [2, 3])
        #expect(manager.tasks.isEmpty)
    }

    @Test func aTaskInstalledDuringARetraceIsCountedInIt() {
        let log = Log()
        var manager = VerticalRetraceManager()
        manager.install(VBLTask(id: .init(rawValue: 1), count: 1) { _, manager in
            log.append(1)
            manager.install(VBLTask(id: .init(rawValue: 2), count: 1) { _, _ in log.append(2) })
            #expect(manager.isInRetrace)
            // A retrace within a retrace does nothing.
            manager.retrace()
        })
        #expect(!manager.isInRetrace)
        manager.retrace()
        #expect(log.ran == [1, 2])
        #expect(!manager.isInRetrace)
    }

    @Test func installingAgainReplacesAndMovesToTheEnd() {
        let log = Log()
        var manager = VerticalRetraceManager()
        manager.install(task(1, count: 1, log: log))
        manager.install(task(2, count: 1, log: log))
        manager.install(task(1, count: 2, log: log))
        #expect(manager.tasks.map(\.id.rawValue) == [2, 1])
        manager.retrace()
        #expect(log.ran == [2])
        manager.retrace()
        #expect(log.ran == [2, 1])
    }

    @Test func slotQueuesAreApart() throws {
        let log = Log()
        var manager = VerticalRetraceManager()
        manager.install(task(1, count: 1, log: log))
        try manager.install(task(2, count: 1, log: log), slot: 9)
        try manager.install(task(3, count: 2, log: log), slot: 9)
        #expect(manager.tasks(slot: 9).map(\.id.rawValue) == [2, 3])
        #expect(manager.task(.init(rawValue: 2)) == nil)
        #expect(manager.task(.init(rawValue: 3), slot: 9)?.count == 2)

        manager.retrace(slot: 9)
        #expect(log.ran == [2])
        // A slot's retrace isn't a tick.
        #expect(manager.ticks == 0)
        manager.retrace()
        #expect(log.ran == [2, 1])

        #expect(throws: MacError.queue) { try manager.remove(.init(rawValue: 3)) }
        #expect(throws: MacError.queue) { try manager.remove(.init(rawValue: 3), slot: 10) }
        try manager.remove(.init(rawValue: 3), slot: 9)
        manager.retrace(slot: 9)
        #expect(log.ran == [2, 1])

        #expect(throws: MacError.slotNumber) { try manager.install(task(4, count: 1, log: log), slot: 15) }
        #expect(throws: MacError.slotNumber) { try manager.remove(.init(rawValue: 4), slot: -1) }
    }

    @Test func advancingByTime() {
        var manager = VerticalRetraceManager()
        // A retrace is a little over 16.6 ms.
        #expect(manager.advance(nanoseconds: 16_000_000) == 0)
        #expect(manager.advance(nanoseconds: 1_000_000) == 1)
        // The time left over counts: a second is 60.15 retraces.
        var count = 1
        for _ in 0 ..< 100 { count += manager.advance(nanoseconds: 1_000_000_000) }
        #expect(count == 6016)
        #expect(manager.ticks == 6016)
        #expect(MacError.queueType.code == -2)
    }
}

@Suite struct DeferredTaskTests {

    @Test func tasksRunOnceInOrderWhenTold() {
        let log = Log()
        var manager = DeferredTaskManager()
        for parameter in [7, 3, 5] as [UInt32] {
            manager.install(DeferredTask(parameter: parameter) { parameter, _ in log.append(parameter) })
        }
        // Nothing runs until interrupts are enabled again.
        #expect(log.ran.isEmpty)
        #expect(manager.count == 3)
        #expect(manager.run() == 3)
        #expect(log.ran == [7, 3, 5])
        #expect(manager.isEmpty)
        #expect(manager.run() == 0)
        #expect(log.ran == [7, 3, 5])
    }

    @Test func aTaskInstalledByATaskRunsAfterTheRest() {
        let log = Log()
        var manager = DeferredTaskManager()
        manager.install(DeferredTask(parameter: 1) { parameter, manager in
            log.append(parameter)
            #expect(manager.isRunning)
            manager.install(DeferredTask(parameter: 3) { parameter, _ in log.append(parameter) })
            // Deferred tasks don't interrupt each other.
            #expect(manager.run() == 0)
            #expect(manager.count == 2)
        })
        manager.install(DeferredTask(parameter: 2) { parameter, _ in log.append(parameter) })
        #expect(manager.run() == 3)
        #expect(log.ran == [1, 2, 3])
        #expect(!manager.isRunning)
    }

    @Test func aTaskInstalledAgainRunsAgain() {
        let log = Log()
        var manager = DeferredTaskManager()
        let task = DeferredTask(parameter: 4) { parameter, _ in log.append(parameter) }
        manager.install(task)
        manager.run()
        manager.install(task)
        manager.run()
        #expect(log.ran == [4, 4])
    }
}
