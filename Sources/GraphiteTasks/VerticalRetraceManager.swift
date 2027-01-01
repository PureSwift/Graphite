// The Vertical Retrace Manager: tasks a program queues to run some number
// of retraces from now. The system's queue (VInstall) is run 60.15 times a
// second whatever the display; each slot's queue (SlotVInstall) is run at
// its display's own retrace.
//
// Nothing here keeps time. The host says when a retrace happens, or how
// much time has passed, so a run of tasks is the same every time.
//
// At each retrace a task's count goes down by one. At zero the task runs,
// and is taken out unless it set its count again. A task's phase is added
// to its count once, when it is installed, so tasks installed together
// with the same count needn't all run at the same retrace.

import GraphiteCore

/// A vertical retrace task (a VBLTask record's behavior).
public struct VBLTask: Sendable {

    /// A task's identity in a queue; to a host, its record's address.
    public struct ID: Hashable, Sendable {

        public var rawValue: UInt32

        public init(rawValue: UInt32) {
            self.rawValue = rawValue
        }
    }

    /// The task's work (vblAddr), run with the task, whose count is zero,
    /// and the manager. The task stays queued if it leaves with a count
    /// that isn't zero. What it leaves in the task replaces what is queued,
    /// unless it removed the task through the manager.
    public typealias Action = @Sendable (inout VBLTask, inout VerticalRetraceManager) -> Void

    public var id: ID

    /// The retraces left until the task runs (vblCount).
    public var count: Int16

    /// Added to the count when the task is installed (vblPhase).
    public var phase: Int16

    public var action: Action

    public init(id: ID, count: Int16, phase: Int16 = 0, action: @escaping Action) {
        self.id = id
        self.count = count
        self.phase = phase
        self.action = action
    }
}

/// The Vertical Retrace Manager's queues.
public struct VerticalRetraceManager: Sendable {

    /// The system queue's retraces a second, whatever the display.
    public static var retraceRate: Double { 60.15 }

    /// The slots a queue can be had for.
    public static var slots: ClosedRange<Int16> { 0 ... 14 }

    private enum Queue: Hashable, Sendable {
        case system
        case slot(Int16)
    }

    private var queues: [Queue: [VBLTask]] = [:]

    /// The queues being run, which aren't run again from a task.
    private var running: Set<Queue> = []

    /// Time passed to `advance` that hasn't made a retrace, in
    /// nanoseconds times retraces in a hundred seconds.
    private var remainder: UInt64 = 0

    /// The system queue's retraces so far (Ticks).
    public private(set) var ticks: UInt32 = 0

    public init() {}

    // MARK: Queues

    /// The system queue's tasks, in the order they were installed.
    public var tasks: [VBLTask] { queues[.system] ?? [] }

    /// A slot's tasks, in the order they were installed.
    public func tasks(slot: Int16) -> [VBLTask] { queues[.slot(slot)] ?? [] }

    /// The system queue's task of the ID.
    public func task(_ id: VBLTask.ID) -> VBLTask? {
        queues[.system]?.first { $0.id == id }
    }

    /// A slot's task of the ID.
    public func task(_ id: VBLTask.ID, slot: Int16) -> VBLTask? {
        queues[.slot(slot)]?.first { $0.id == id }
    }

    /// Whether the system queue's tasks are being run (inVBL).
    public var isInRetrace: Bool { running.contains(.system) }

    /// Whether a slot's tasks are being run.
    public func isInRetrace(slot: Int16) -> Bool { running.contains(.slot(slot)) }

    // MARK: Installing and removing

    /// VInstall: adds the task to the end of the system queue, its phase
    /// added to its count. A task of the same ID is replaced.
    public mutating func install(_ task: VBLTask) {
        install(task, in: .system)
    }

    /// SlotVInstall: adds the task to the end of a slot's queue.
    /// slotNumErr if there is no such slot.
    public mutating func install(_ task: VBLTask, slot: Int16) throws(MacError) {
        guard Self.slots.contains(slot) else { throw .slotNumber }
        install(task, in: .slot(slot))
    }

    /// VRemove: takes the task out of the system queue, and returns it as
    /// it was. qErr if it isn't there.
    @discardableResult
    public mutating func remove(_ id: VBLTask.ID) throws(MacError) -> VBLTask {
        try remove(id, from: .system)
    }

    /// SlotVRemove: takes the task out of a slot's queue.
    @discardableResult
    public mutating func remove(_ id: VBLTask.ID, slot: Int16) throws(MacError) -> VBLTask {
        guard Self.slots.contains(slot) else { throw .slotNumber }
        return try remove(id, from: .slot(slot))
    }

    private mutating func install(_ task: VBLTask, in queue: Queue) {
        var task = task
        task.count &+= task.phase
        queues[queue, default: []].removeAll { $0.id == task.id }
        queues[queue, default: []].append(task)
    }

    private mutating func remove(_ id: VBLTask.ID, from queue: Queue) throws(MacError) -> VBLTask {
        guard let index = queues[queue]?.firstIndex(where: { $0.id == id }) else { throw .queue }
        return queues[queue]!.remove(at: index)
    }

    // MARK: Retraces

    /// One retrace of the system queue: a tick, and the tasks that come
    /// due, in the order they were installed.
    public mutating func retrace() {
        ticks &+= 1
        retrace(.system)
    }

    /// DoVBLTask: one retrace of a slot's display.
    public mutating func retrace(slot: Int16) {
        retrace(.slot(slot))
    }

    /// As many retraces of the system queue.
    public mutating func retrace(count: Int) {
        for _ in 0 ..< max(count, 0) { retrace() }
    }

    /// Runs the system queue's retraces that come due in the time, at
    /// 60.15 a second, and returns how many. Time short of a retrace is
    /// kept for the next call.
    @discardableResult
    public mutating func advance(nanoseconds: UInt64) -> Int {
        // 60.15 retraces a second is 6015 in a hundred seconds.
        let period: UInt64 = 100_000_000_000
        let (product, overflow) = nanoseconds.multipliedReportingOverflow(by: 6015)
        let elapsed = overflow ? UInt64.max - remainder : min(product, UInt64.max - remainder)
        let total = remainder + elapsed
        remainder = total % period
        let count = Int(total / period)
        retrace(count: count)
        return count
    }

    private mutating func retrace(_ queue: Queue) {
        // A retrace that comes while the queue's tasks run is left out.
        guard running.insert(queue).inserted else { return }
        // A task installed by one that runs is counted down in the same
        // retrace, as one linked to the end of the queue would be.
        var visited: Set<VBLTask.ID> = []
        while let index = queues[queue]?.firstIndex(where: { !visited.contains($0.id) }) {
            var task = queues[queue]![index]
            visited.insert(task.id)
            task.count &-= 1
            queues[queue]![index].count = task.count
            guard task.count == 0 else { continue }
            let action = task.action
            action(&task, &self)
            // Its action may have removed it.
            guard let current = queues[queue]?.firstIndex(where: { $0.id == task.id }) else { continue }
            if task.count == 0 {
                queues[queue]!.remove(at: current)
            } else {
                queues[queue]![current] = task
            }
        }
        running.remove(queue)
    }
}

// MARK: - Errors

public extension MacError {

    /// vTypErr: a queue element of the wrong type.
    static var queueType: MacError { MacError(-2) }
    /// slotNumErr: no such slot.
    static var slotNumber: MacError { MacError(-360) }
}
