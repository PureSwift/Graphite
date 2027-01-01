// The Deferred Task Manager: work an interrupt handler puts off until
// interrupts are enabled again, so a long handler doesn't hold up the
// others. Each task runs once, in the order they were installed.
//
// The host says when interrupts are enabled again; nothing runs before.

import GraphiteCore

/// A deferred task (a DeferredTask record's behavior).
public struct DeferredTask: Sendable {

    /// The task's work (dtAddr), run with its parameter and the manager,
    /// which it may install more tasks in.
    public typealias Action = @Sendable (_ parameter: UInt32, inout DeferredTaskManager) -> Void

    /// What the action is passed (dtParam).
    public var parameter: UInt32

    public var action: Action

    public init(parameter: UInt32 = 0, action: @escaping Action) {
        self.parameter = parameter
        self.action = action
    }
}

/// The Deferred Task Manager's queue.
public struct DeferredTaskManager: Sendable {

    private var queue: [DeferredTask] = []

    /// Whether the queue's tasks are being run.
    public private(set) var isRunning = false

    public init() {}

    /// The tasks waiting to run.
    public var count: Int { queue.count }

    public var isEmpty: Bool { queue.isEmpty }

    /// DTInstall: adds the task to the end of the queue.
    public mutating func install(_ task: DeferredTask) {
        queue.append(task)
    }

    /// Interrupts are enabled again: runs the waiting tasks, each taken
    /// out before it runs, and those they install, until none are left.
    /// Returns how many ran. Called from a task, it does nothing: deferred
    /// tasks don't interrupt each other.
    @discardableResult
    public mutating func run() -> Int {
        guard !isRunning else { return 0 }
        isRunning = true
        var ran = 0
        while !queue.isEmpty {
            let task = queue.removeFirst()
            task.action(task.parameter, &self)
            ran += 1
        }
        isRunning = false
        return ran
    }
}
