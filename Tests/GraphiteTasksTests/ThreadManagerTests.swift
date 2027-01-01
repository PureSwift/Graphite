import Synchronization
import Testing
import GraphiteCore
import GraphiteTasks

@Suite struct ThreadManagerTests {

    @Test func theApplicationThreadRunsAlone() throws {
        var manager = ThreadManager()
        #expect(manager.currentThread == .application)
        #expect(manager.allThreads == [.application])
        #expect(try manager.state(of: .application) == .running)
        #expect(try manager.state(of: .current) == .running)
        #expect(try manager.resolve(.current) == .application)
        // With no other thread a yield goes nowhere.
        #expect(try manager.yieldToAnyThread() == nil)
        #expect(manager.currentThread == .application)
    }

    @Test func readyThreadsTakeTurnsInOrder() throws {
        var manager = ThreadManager()
        let a = try manager.newThread()
        let b = try manager.newThread(stackSize: 8192)
        #expect(a != b)
        #expect(manager.allThreads == [.application, a, b])
        #expect(try manager.state(of: a) == .ready)
        #expect(try manager.stackSize(of: a) == manager.defaultStackSize)
        #expect(try manager.stackSize(of: b) == 8192)

        var turns: [ThreadID] = []
        for _ in 0 ..< 6 {
            let change = try #require(try manager.yieldToAnyThread())
            #expect(change.to == manager.currentThread)
            #expect(try manager.state(of: change.from) == .ready)
            #expect(try manager.state(of: change.to) == .running)
            turns.append(change.to)
        }
        #expect(turns == [a, b, .application, a, b, .application])
    }

    @Test func yieldingToAThread() throws {
        var manager = ThreadManager()
        let a = try manager.newThread()
        let b = try manager.newThread()
        #expect(try manager.yieldToThread(b) == ThreadSwitch(from: .application, to: b))
        // The turns go on from the thread that has one.
        #expect(try manager.yieldToAnyThread() == ThreadSwitch(from: b, to: .application))
        // No thread, any thread.
        #expect(try manager.yieldToThread(.none) == ThreadSwitch(from: .application, to: a))
        // Itself: nothing to switch.
        #expect(try manager.yieldToThread(a) == nil)
        #expect(try manager.yieldToThread(.current) == nil)
        #expect(manager.currentThread == a)

        #expect(throws: MacError.threadNotFound) { try manager.yieldToThread(ThreadID(rawValue: 999)) }
        try manager.setState(of: b, to: .stopped)
        #expect(throws: MacError.threadProtocol) { try manager.yieldToThread(b) }
        #expect(manager.currentThread == a)
    }

    @Test func stoppedThreadsMissTheirTurns() throws {
        var manager = ThreadManager()
        let a = try manager.newThread(options: .newSuspend)
        let b = try manager.newThread()
        #expect(try manager.state(of: a) == .stopped)
        #expect(try manager.options(of: a) == .newSuspend)
        #expect(try manager.yieldToAnyThread()?.to == b)
        #expect(try manager.yieldToAnyThread()?.to == .application)

        // Made ready, it goes to the end of the turns.
        #expect(try manager.setState(of: a, to: .ready) == nil)
        #expect(try manager.state(of: a) == .ready)
        #expect(try manager.yieldToAnyThread()?.to == b)
        #expect(try manager.yieldToAnyThread()?.to == a)
        #expect(try manager.yieldToAnyThread()?.to == .application)

        // Stopped and made ready again, it is behind the others.
        try manager.setState(of: b, to: .stopped)
        try manager.setState(of: b, to: .ready)
        #expect(try manager.yieldToAnyThread()?.to == a)
        #expect(try manager.yieldToAnyThread()?.to == b)
    }

    @Test func settingTheCurrentThreadsState() throws {
        var manager = ThreadManager()
        let a = try manager.newThread()
        let b = try manager.newThread()
        #expect(try manager.setState(of: .current, to: .running) == nil)
        // Ready is a yield, to the suggested thread.
        #expect(try manager.setState(of: .current, to: .ready, suggested: b) == ThreadSwitch(from: .application, to: b))
        #expect(try manager.state(of: .application) == .ready)
        // Stopped gives the turn away.
        #expect(try manager.setState(of: b, to: .stopped) == ThreadSwitch(from: b, to: .application))
        #expect(try manager.state(of: b) == .stopped)
        #expect(try manager.setState(of: .application, to: .stopped, suggested: a) == ThreadSwitch(from: .application, to: a))
        #expect(manager.currentThread == a)
        #expect(try manager.state(of: a) == .running)

        // The only thread left that can run can't stop, nor yield to a
        // stopped one.
        #expect(throws: MacError.threadProtocol) { try manager.setState(of: a, to: .stopped) }
        #expect(throws: MacError.threadProtocol) { try manager.setState(of: a, to: .stopped, suggested: b) }
        #expect(throws: MacError.threadProtocol) { try manager.setState(of: a, to: .stopped, suggested: a) }
        #expect(try manager.state(of: a) == .running)
        #expect(try manager.yieldToAnyThread() == nil)

        // Only the current thread runs.
        #expect(throws: MacError.threadProtocol) { try manager.setState(of: b, to: .running) }
        #expect(throws: MacError.threadNotFound) { try manager.setState(of: ThreadID(rawValue: 999), to: .ready) }
        #expect(throws: MacError.threadNotFound) { try manager.setState(of: .none, to: .ready) }
        #expect(throws: MacError.threadNotFound) { try manager.setState(of: .current, to: .ready, suggested: ThreadID(rawValue: 999)) }
        #expect(throws: MacError.threadNotFound) { try manager.state(of: ThreadID(rawValue: 999)) }
    }

    @Test func criticalSections() throws {
        var manager = ThreadManager()
        let a = try manager.newThread()
        #expect(throws: MacError.threadProtocol) { try manager.endCritical() }
        #expect(!manager.isInCriticalSection)

        manager.beginCritical()
        manager.beginCritical()
        #expect(manager.isInCriticalSection)
        #expect(throws: MacError.threadProtocol) { try manager.yieldToAnyThread() }
        #expect(throws: MacError.threadProtocol) { try manager.yieldToThread(a) }
        #expect(throws: MacError.threadProtocol) { try manager.setState(of: .current, to: .stopped) }
        #expect(manager.currentThread == .application)
        // Other threads' states may be set.
        try manager.setState(of: a, to: .stopped)
        try manager.setState(of: a, to: .ready)
        try manager.endCritical()
        #expect(manager.isInCriticalSection)
        try manager.endCritical()
        #expect(try manager.yieldToAnyThread()?.to == a)
    }

    @Test func settingStateAndEndingACriticalSection() throws {
        var manager = ThreadManager()
        let a = try manager.newThread()
        #expect(throws: MacError.threadProtocol) { try manager.setStateEndCritical(of: .current, to: .stopped) }

        manager.beginCritical()
        #expect(try manager.setStateEndCritical(of: .current, to: .stopped) == ThreadSwitch(from: .application, to: a))
        #expect(!manager.isInCriticalSection)
        #expect(try manager.state(of: .application) == .stopped)

        // What can't be done leaves the critical section as it was.
        manager.beginCritical()
        #expect(throws: MacError.threadProtocol) { try manager.setStateEndCritical(of: .current, to: .stopped) }
        #expect(manager.isInCriticalSection)
        try manager.setStateEndCritical(of: .application, to: .ready)
        #expect(!manager.isInCriticalSection)
    }

    @Test func disposing() throws {
        var manager = ThreadManager()
        let a = try manager.newThread()
        let b = try manager.newThread()
        #expect(try manager.disposeThread(a) == nil)
        #expect(manager.allThreads == [.application, b])
        #expect(throws: MacError.threadNotFound) { try manager.disposeThread(a) }
        #expect(throws: MacError.threadNotFound) { try manager.state(of: a) }
        #expect(throws: MacError.threadNotFound) { try manager.yieldToThread(a) }
        #expect(throws: MacError.threadProtocol) { try manager.disposeThread(.application) }

        // A thread that ends disposes of itself: the next has the turn.
        let c = try manager.newThread()
        try manager.yieldToThread(b)
        #expect(try manager.disposeThread(.current) == ThreadSwitch(from: b, to: c))
        #expect(manager.currentThread == c)
        #expect(try manager.state(of: c) == .running)
        #expect(manager.allThreads == [.application, c])
        // IDs aren't used again.
        #expect(try manager.newThread() != b)
    }

    @Test func theCurrentThreadNeedsAThreadToEndTo() throws {
        var manager = ThreadManager()
        let a = try manager.newThread()
        try manager.setState(of: .application, to: .stopped)
        #expect(manager.currentThread == a)
        #expect(throws: MacError.threadProtocol) { try manager.disposeThread(a) }
        try manager.setState(of: .application, to: .ready)
        manager.beginCritical()
        #expect(throws: MacError.threadProtocol) { try manager.disposeThread(a) }
        try manager.endCritical()
        #expect(try manager.disposeThread(a) == ThreadSwitch(from: a, to: .application))
    }

    @Test func terminationProcedures() throws {
        let ended = Mutex<[ThreadID]>([])
        var manager = ThreadManager()
        let a = try manager.newThread()
        let b = try manager.newThread()
        try manager.setTerminator({ thread, manager in
            ended.withLock { $0.append(thread) }
            // It runs before the thread is gone, and may use the manager.
            #expect((try? manager.state(of: thread)) == .ready)
            #expect(throws: MacError.threadProtocol) { try manager.disposeThread(thread) }
            _ = try? manager.disposeThread(b)
        }, for: a)
        try manager.setTerminator({ thread, _ in ended.withLock { $0.append(thread) } }, for: b)
        #expect(throws: MacError.threadNotFound) { try manager.setTerminator(nil, for: ThreadID(rawValue: 999)) }

        try manager.disposeThread(a)
        #expect(ended.withLock { $0 } == [a, b])
        #expect(manager.allThreads == [.application])

        // One taken away doesn't run.
        let c = try manager.newThread()
        try manager.setTerminator({ thread, _ in ended.withLock { $0.append(thread) } }, for: c)
        try manager.setTerminator(nil, for: c)
        try manager.disposeThread(c)
        #expect(ended.withLock { $0 } == [a, b])
    }

    @Test func theThreadPool() throws {
        var manager = ThreadManager(defaultStackSize: 4096)
        #expect(manager.freeThreadCount == 0)
        #expect(throws: MacError.threadTooManyRequests) { try manager.newThread(options: .usePremadeThread) }
        #expect(manager.allThreads == [.application])

        try manager.createThreadPool(count: 2)
        try manager.createThreadPool(count: 1, stackSize: 16384)
        #expect(manager.freeThreadCount == 3)
        #expect(manager.freeThreadCount(stackSize: 8192) == 1)

        // The first large enough, with the stack it has.
        let a = try manager.newThread(stackSize: 1024, options: .usePremadeThread)
        #expect(try manager.stackSize(of: a) == 4096)
        #expect(throws: MacError.threadTooManyRequests) {
            try manager.newThread(stackSize: 8192, options: [.usePremadeThread, .exactMatchThread])
        }
        let b = try manager.newThread(stackSize: 8192, options: .usePremadeThread)
        #expect(try manager.stackSize(of: b) == 16384)
        #expect(throws: MacError.threadTooManyRequests) { try manager.newThread(stackSize: 8192, options: .usePremadeThread) }
        let c = try manager.newThread(stackSize: 8192, options: [.usePremadeThread, .createIfNeeded])
        #expect(try manager.stackSize(of: c) == 8192)
        #expect(manager.freeThreadCount == 1)

        // A recycled thread's stack goes back.
        try manager.disposeThread(b, recycle: true)
        try manager.disposeThread(c)
        #expect(manager.freeThreadCount == 2)
        #expect(manager.freeThreadCount(stackSize: 16384) == 1)

        #expect(throws: MacError.parameter) { try manager.newThread(style: .preemptive) }
        #expect(throws: MacError.parameter) { try manager.newThread(stackSize: -1) }
        #expect(throws: MacError.parameter) { try manager.createThreadPool(style: .preemptive, count: 1) }
        #expect(throws: MacError.parameter) { try manager.createThreadPool(count: -1) }
    }

    @Test func constants() {
        #expect(ThreadID.none.rawValue == 0)
        #expect(ThreadID.current.rawValue == 1)
        #expect(ThreadID.application.rawValue == 2)
        #expect(ThreadState.ready.rawValue == 0)
        #expect(ThreadState.stopped.rawValue == 1)
        #expect(ThreadState.running.rawValue == 2)
        #expect(ThreadStyle.cooperative.rawValue == 1)
        #expect(ThreadOptions.exactMatchThread.rawValue == 16)
        #expect(MacError.threadTooManyRequests.code == -617)
        #expect(MacError.threadNotFound.code == -618)
        #expect(MacError.threadProtocol.code == -619)
    }
}

/// A host that writes down what it is asked.
private final class RecordingHost: ThreadHost {

    enum Event: Equatable {
        case created(ThreadID, Int)
        case disposed(ThreadID, Bool)
        case switched(ThreadID, ThreadID)
    }

    var events: [Event] = []

    /// How many more stacks there is memory for.
    var stacksLeft = Int.max

    func threadCreated(_ thread: ThreadID, stackSize: Int) throws(MacError) {
        guard stacksLeft > 0 else { throw .memoryFull }
        stacksLeft -= 1
        events.append(.created(thread, stackSize))
    }

    func threadDisposed(_ thread: ThreadID, recycled: Bool) {
        events.append(.disposed(thread, recycled))
    }

    func switchThread(from: ThreadID, to: ThreadID) {
        events.append(.switched(from, to))
    }
}

@Suite struct HostedThreadManagerTests {

    @Test func theHostMakesTheSwitches() throws {
        let host = RecordingHost()
        let threads = HostedThreadManager(host: host)
        let a = try threads.newThread(stackSize: 8192)
        let b = try threads.newThread(options: .newSuspend)
        try threads.yieldToAnyThread()
        // Alone in the turns: no switch.
        try threads.setState(of: .application, to: .stopped)
        try threads.yieldToAnyThread()
        try threads.setState(of: b, to: .ready)
        try threads.yieldToThread(b)
        threads.manager.beginCritical()
        try threads.setStateEndCritical(of: .application, to: .ready)
        try threads.disposeThread(.current, recycle: true)
        #expect(host.events == [
            .created(a, 8192),
            .created(b, threads.manager.defaultStackSize),
            .switched(.application, a),
            .switched(a, b),
            // Told of the thread's end before the switch from it.
            .disposed(b, true),
            .switched(b, .application),
        ])
        #expect(threads.manager.currentThread == .application)
        #expect(threads.manager.freeThreadCount == 1)
    }

    @Test func errorsSwitchNothing() throws {
        let host = RecordingHost()
        let threads = HostedThreadManager(host: host)
        #expect(throws: MacError.threadNotFound) { try threads.yieldToThread(ThreadID(rawValue: 999)) }
        #expect(throws: MacError.threadNotFound) { try threads.disposeThread(ThreadID(rawValue: 999)) }
        #expect(throws: MacError.threadProtocol) { try threads.disposeThread(.application) }
        #expect(throws: MacError.threadProtocol) { try threads.setState(of: .current, to: .stopped) }
        #expect(host.events.isEmpty)
    }

    @Test func aThreadWithNoStackIsUnmade() throws {
        let host = RecordingHost()
        host.stacksLeft = 0
        let threads = HostedThreadManager(host: host)
        try threads.manager.createThreadPool(count: 1)
        #expect(throws: MacError.memoryFull) { try threads.newThread(options: .usePremadeThread) }
        #expect(threads.manager.allThreads == [.application])
        // The pool's thread wasn't used up.
        #expect(threads.manager.freeThreadCount == 1)
    }
}
