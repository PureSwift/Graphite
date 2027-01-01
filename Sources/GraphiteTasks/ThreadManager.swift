// The Thread Manager: cooperative threads, one of which runs until it
// yields, stops or ends. The ready threads take turns in the order they
// were made ready.
//
// ThreadManager is the order and the states alone: which thread runs next,
// and what each may do. It switches nothing; what would switch returns the
// switch to make. HostedThreadManager makes those switches through a
// ThreadHost, which owns the stacks.
//
// Preemptive threads, which PowerPC never had, aren't made.

import GraphiteCore

/// ThreadID: a thread's identity.
public struct ThreadID: Hashable, Sendable {

    public var rawValue: UInt32

    public init(rawValue: UInt32) {
        self.rawValue = rawValue
    }

    /// kNoThreadID: no thread, or any.
    public static var none: ThreadID { ThreadID(rawValue: 0) }
    /// kCurrentThreadID: the thread that is running.
    public static var current: ThreadID { ThreadID(rawValue: 1) }
    /// kApplicationThreadID: the program's main thread.
    public static var application: ThreadID { ThreadID(rawValue: 2) }
}

/// ThreadState.
public enum ThreadState: UInt16, Sendable {
    /// kReadyThreadState: waiting for its turn.
    case ready = 0
    /// kStoppedThreadState: out of the turns until it is made ready.
    case stopped = 1
    /// kRunningThreadState: the current thread.
    case running = 2
}

/// ThreadStyle.
public enum ThreadStyle: UInt32, Sendable {
    /// kCooperativeThread.
    case cooperative = 1
    /// kPreemptiveThread.
    case preemptive = 2
}

/// ThreadOptions: how NewThread makes a thread.
public struct ThreadOptions: OptionSet, Sendable {

    public var rawValue: UInt32

    public init(rawValue: UInt32) {
        self.rawValue = rawValue
    }

    /// kNewSuspend: the thread starts stopped.
    public static var newSuspend: ThreadOptions { ThreadOptions(rawValue: 1 << 0) }
    /// kUsePremadeThread: the thread is taken from the pool.
    public static var usePremadeThread: ThreadOptions { ThreadOptions(rawValue: 1 << 1) }
    /// kCreateIfNeeded: a thread is made if the pool has none that suits.
    public static var createIfNeeded: ThreadOptions { ThreadOptions(rawValue: 1 << 2) }
    /// kFPUNotNeeded: the thread's floating-point state isn't kept.
    public static var fpuNotNeeded: ThreadOptions { ThreadOptions(rawValue: 1 << 3) }
    /// kExactMatchThread: the pool's thread must have the very stack size.
    public static var exactMatchThread: ThreadOptions { ThreadOptions(rawValue: 1 << 4) }
}

/// A change of the running thread, for the host to make.
public struct ThreadSwitch: Hashable, Sendable {

    /// The thread that was running. It is gone if it disposed of itself.
    public var from: ThreadID

    /// The thread to run.
    public var to: ThreadID

    public init(from: ThreadID, to: ThreadID) {
        self.from = from
        self.to = to
    }
}

/// A thread's termination procedure (ThreadTerminationProcPtr), run once
/// with the thread and the manager before the thread is disposed of.
public typealias ThreadTerminator = @Sendable (ThreadID, inout ThreadManager) -> Void

/// The Thread Manager's threads: their states and whose turn is next.
public struct ThreadManager: Sendable {

    private struct Thread: Sendable {
        var state: ThreadState
        var stackSize: Int
        var options: ThreadOptions
        var terminator: ThreadTerminator?
        var isTerminating = false
    }

    private var threads: [ThreadID: Thread] = [:]

    /// The turns: the running thread and the ready ones, in order.
    private var order = CooperativeThreads()

    /// The pool's threads, each by its stack size.
    private var pool: [Int] = []

    private var nextID: UInt32 = 3

    private var criticalDepth = 0

    /// GetCurrentThread: the running thread.
    public private(set) var currentThread: ThreadID = .application

    /// GetDefaultThreadStackSize: the stack of a thread made with no size.
    public var defaultStackSize: Int

    /// The application thread alone, running.
    public init(defaultStackSize: Int = 24 * 1024) {
        self.defaultStackSize = defaultStackSize
        threads[.application] = Thread(state: .running, stackSize: 0, options: [])
        order.add(ThreadID.application.rawValue)
    }

    // MARK: Threads

    /// Every thread, in the order they were made.
    public var allThreads: [ThreadID] {
        threads.keys.sorted { $0.rawValue < $1.rawValue }
    }

    /// The thread an ID names: the current or application thread for
    /// those constants. threadNotFoundErr if there is none.
    public func resolve(_ thread: ThreadID) throws(MacError) -> ThreadID {
        let id = thread == .current ? currentThread : thread
        guard threads[id] != nil else { throw .threadNotFound }
        return id
    }

    /// The thread's stack size; zero for the application thread, whose
    /// stack is the program's.
    public func stackSize(of thread: ThreadID) throws(MacError) -> Int {
        threads[try resolve(thread)]!.stackSize
    }

    /// The options the thread was made with.
    public func options(of thread: ThreadID) throws(MacError) -> ThreadOptions {
        threads[try resolve(thread)]!.options
    }

    /// NewThread: makes a thread, ready at the end of the turns, or
    /// stopped with `newSuspend`. A stack size of zero is the default.
    ///
    /// With `usePremadeThread` the thread comes from the pool: the first
    /// with a stack at least as large, or exactly as large with
    /// `exactMatchThread`. threadTooManyReqsErr if the pool has none,
    /// unless `createIfNeeded`. paramErr for a preemptive thread.
    public mutating func newThread(style: ThreadStyle = .cooperative,
                                   stackSize: Int = 0,
                                   options: ThreadOptions = []) throws(MacError) -> ThreadID {
        guard style == .cooperative, stackSize >= 0 else { throw .parameter }
        var size = stackSize == 0 ? defaultStackSize : stackSize
        if options.contains(.usePremadeThread) {
            let exact = options.contains(.exactMatchThread)
            if let index = pool.firstIndex(where: { exact ? $0 == size : $0 >= size }) {
                size = pool.remove(at: index)
            } else if !options.contains(.createIfNeeded) {
                throw .threadTooManyRequests
            }
        }
        let id = ThreadID(rawValue: nextID)
        nextID += 1
        let suspended = options.contains(.newSuspend)
        threads[id] = Thread(state: suspended ? .stopped : .ready, stackSize: size, options: options)
        order.add(id.rawValue, suspended: suspended)
        return id
    }

    /// DisposeThread: runs the thread's termination procedure, then takes
    /// the thread away; with `recycle` its stack goes to the pool. Disposing
    /// of the current thread, as a thread does when its entry returns,
    /// gives the next ready thread the turn.
    ///
    /// threadProtocolErr for the application thread, for a thread whose
    /// termination procedure is running, and for the current thread in a
    /// critical section or with no ready thread to take over.
    @discardableResult
    public mutating func disposeThread(_ thread: ThreadID, recycle: Bool = false) throws(MacError) -> ThreadSwitch? {
        let id = try resolve(thread)
        guard id != .application, !threads[id]!.isTerminating else { throw .threadProtocol }
        if id == currentThread {
            guard criticalDepth == 0, nextTurn() != id else { throw .threadProtocol }
        }
        if let terminator = threads[id]!.terminator {
            threads[id]!.terminator = nil
            threads[id]!.isTerminating = true
            terminator(id, &self)
            threads[id]!.isTerminating = false
        }
        var change: ThreadSwitch?
        if id == currentThread {
            // The termination procedure may have stopped the others.
            let next = nextTurn()
            guard criticalDepth == 0, next != id else { throw .threadProtocol }
            threads[next]!.state = .running
            currentThread = next
            change = ThreadSwitch(from: id, to: next)
        }
        order.remove(id.rawValue)
        if recycle { pool.append(threads[id]!.stackSize) }
        threads[id] = nil
        return change
    }

    /// SetThreadTerminator: the procedure run when the thread is disposed
    /// of; nil for none.
    public mutating func setTerminator(_ terminator: ThreadTerminator?, for thread: ThreadID) throws(MacError) {
        threads[try resolve(thread)]!.terminator = terminator
    }

    // MARK: The pool

    /// CreateThreadPool: adds threads with stacks of the size to the pool.
    public mutating func createThreadPool(style: ThreadStyle = .cooperative,
                                          count: Int,
                                          stackSize: Int = 0) throws(MacError) {
        guard style == .cooperative, count >= 0, stackSize >= 0 else { throw .parameter }
        pool.append(contentsOf: repeatElement(stackSize == 0 ? defaultStackSize : stackSize, count: count))
    }

    /// GetFreeThreadCount: the threads in the pool.
    public var freeThreadCount: Int { pool.count }

    /// GetSpecificFreeThreadCount: the pool's threads with a stack at
    /// least as large.
    public func freeThreadCount(stackSize: Int) -> Int {
        pool.count { $0 >= stackSize }
    }

    // MARK: Turns

    /// YieldToAnyThread: gives the turn to the next ready thread. Returns
    /// the switch to make, or nil if no other thread is ready and the
    /// current one goes on. threadProtocolErr in a critical section.
    @discardableResult
    public mutating func yieldToAnyThread() throws(MacError) -> ThreadSwitch? {
        try yield(to: nil)
    }

    /// YieldToThread: gives the turn to a thread, or to any for `.none`.
    /// threadNotFoundErr if there is no such thread; threadProtocolErr if
    /// it is stopped, or in a critical section.
    @discardableResult
    public mutating func yieldToThread(_ suggested: ThreadID) throws(MacError) -> ThreadSwitch? {
        try yield(to: suggested == .none ? nil : try resolve(suggested))
    }

    /// GetThreadState.
    public func state(of thread: ThreadID) throws(MacError) -> ThreadState {
        threads[try resolve(thread)]!.state
    }

    /// SetThreadState: makes a thread ready or stopped. A thread made
    /// ready goes to the end of the turns.
    ///
    /// For the current thread, ready is a yield, and stopped gives the
    /// turn away; either goes to `suggested`, or to any thread for
    /// `.none`. For another thread `suggested` isn't used.
    ///
    /// threadProtocolErr for making any but the current thread running,
    /// for the current thread leaving its turn in a critical section, for
    /// a suggested thread that is stopped, and for stopping the current
    /// thread when no other is ready.
    @discardableResult
    public mutating func setState(of thread: ThreadID,
                                  to state: ThreadState,
                                  suggested: ThreadID = .none) throws(MacError) -> ThreadSwitch? {
        let id = try resolve(thread)
        guard id == currentThread else {
            switch (threads[id]!.state, state) {
            case (_, .running):
                throw .threadProtocol
            case (.stopped, .ready):
                threads[id]!.state = .ready
                order.add(id.rawValue)
            case (.ready, .stopped):
                threads[id]!.state = .stopped
                order.add(id.rawValue, suspended: true)
            default:
                break
            }
            return nil
        }
        let preferred: ThreadID? = suggested == .none ? nil : try resolve(suggested)
        switch state {
        case .running:
            return nil
        case .ready:
            return try yield(to: preferred)
        case .stopped:
            guard criticalDepth == 0 else { throw .threadProtocol }
            let next = try turn(preferring: preferred)
            guard next != id else { throw .threadProtocol }
            threads[id]!.state = .stopped
            order.add(id.rawValue, suspended: true)
            threads[next]!.state = .running
            currentThread = next
            return ThreadSwitch(from: id, to: next)
        }
    }

    // MARK: Critical sections

    /// Whether the current thread is in a critical section, which it
    /// can't leave its turn in.
    public var isInCriticalSection: Bool { criticalDepth > 0 }

    /// ThreadBeginCritical. Critical sections nest.
    public mutating func beginCritical() {
        criticalDepth += 1
    }

    /// ThreadEndCritical. threadProtocolErr if none was begun.
    public mutating func endCritical() throws(MacError) {
        guard criticalDepth > 0 else { throw .threadProtocol }
        criticalDepth -= 1
    }

    /// SetThreadStateEndCritical: ends a critical section and sets a
    /// thread's state as one step. threadProtocolErr if no critical
    /// section was begun; if the state can't be set, the section isn't
    /// ended.
    @discardableResult
    public mutating func setStateEndCritical(of thread: ThreadID,
                                             to state: ThreadState,
                                             suggested: ThreadID = .none) throws(MacError) -> ThreadSwitch? {
        guard criticalDepth > 0 else { throw .threadProtocol }
        criticalDepth -= 1
        do {
            return try setState(of: thread, to: state, suggested: suggested)
        } catch {
            criticalDepth += 1
            throw error
        }
    }

    // MARK: Scheduling

    /// The thread after the current one in the turns; the current one if
    /// it is alone.
    private func nextTurn() -> ThreadID {
        order.next(after: currentThread.rawValue).map(ThreadID.init(rawValue:)) ?? currentThread
    }

    private func turn(preferring preferred: ThreadID?) throws(MacError) -> ThreadID {
        guard let preferred else { return nextTurn() }
        guard threads[preferred]!.state != .stopped else { throw .threadProtocol }
        return preferred
    }

    private mutating func yield(to preferred: ThreadID?) throws(MacError) -> ThreadSwitch? {
        guard criticalDepth == 0 else { throw .threadProtocol }
        let next = try turn(preferring: preferred)
        let current = currentThread
        guard next != current else { return nil }
        threads[current]!.state = .ready
        threads[next]!.state = .running
        currentThread = next
        return ThreadSwitch(from: current, to: next)
    }
}

// MARK: - Host

/// What runs the threads: it owns their stacks and registers. A switch
/// returns to its caller only when the thread switched from has the turn
/// again, so a host keeps its state in a class.
public protocol ThreadHost: AnyObject {

    /// A thread was made: its stack is needed. Throwing (memFullErr)
    /// unmakes the thread.
    func threadCreated(_ thread: ThreadID, stackSize: Int) throws(MacError)

    /// A thread was disposed of. For the running thread this comes before
    /// the switch away from it, so its stack must last until then. A
    /// recycled thread's stack is kept for the pool.
    func threadDisposed(_ thread: ThreadID, recycled: Bool)

    /// Saves the running thread's context and resumes another's.
    func switchThread(from: ThreadID, to: ThreadID)
}

public extension ThreadHost {

    func threadCreated(_ thread: ThreadID, stackSize: Int) throws(MacError) {}

    func threadDisposed(_ thread: ThreadID, recycled: Bool) {}
}

/// A Thread Manager whose switches a host makes.
///
/// All of a program's cooperative threads share it, one running at a
/// time. Each call finishes with the manager before it switches, so the
/// thread switched to finds it whole.
public final class HostedThreadManager<Host: ThreadHost> {

    /// The threads. Calls that switch nothing (critical sections,
    /// terminators, the pool, states of other threads) may be made here.
    public var manager: ThreadManager

    public let host: Host

    public init(manager: ThreadManager = ThreadManager(), host: Host) {
        self.manager = manager
        self.host = host
    }

    /// NewThread, with the host's stack.
    public func newThread(style: ThreadStyle = .cooperative,
                          stackSize: Int = 0,
                          options: ThreadOptions = []) throws(MacError) -> ThreadID {
        let before = manager
        let thread = try manager.newThread(style: style, stackSize: stackSize, options: options)
        do {
            try host.threadCreated(thread, stackSize: try manager.stackSize(of: thread))
        } catch {
            manager = before
            throw error
        }
        return thread
    }

    /// DisposeThread. Disposing of the current thread doesn't return on a
    /// host that switches stacks.
    public func disposeThread(_ thread: ThreadID, recycle: Bool = false) throws(MacError) {
        let id = try manager.resolve(thread)
        let change = try manager.disposeThread(id, recycle: recycle)
        host.threadDisposed(id, recycled: recycle)
        perform(change)
    }

    /// YieldToAnyThread.
    public func yieldToAnyThread() throws(MacError) {
        perform(try manager.yieldToAnyThread())
    }

    /// YieldToThread.
    public func yieldToThread(_ suggested: ThreadID) throws(MacError) {
        perform(try manager.yieldToThread(suggested))
    }

    /// SetThreadState.
    public func setState(of thread: ThreadID, to state: ThreadState, suggested: ThreadID = .none) throws(MacError) {
        perform(try manager.setState(of: thread, to: state, suggested: suggested))
    }

    /// SetThreadStateEndCritical.
    public func setStateEndCritical(of thread: ThreadID, to state: ThreadState, suggested: ThreadID = .none) throws(MacError) {
        perform(try manager.setStateEndCritical(of: thread, to: state, suggested: suggested))
    }

    private func perform(_ change: ThreadSwitch?) {
        guard let change else { return }
        host.switchThread(from: change.from, to: change.to)
    }
}

// MARK: - Errors

public extension MacError {

    /// threadTooManyReqsErr: the pool has no thread that suits.
    static var threadTooManyRequests: MacError { MacError(-617) }
    /// threadNotFoundErr: no thread of the ID.
    static var threadNotFound: MacError { MacError(-618) }
    /// threadProtocolErr: the thread can't do that as things stand.
    static var threadProtocol: MacError { MacError(-619) }
}
