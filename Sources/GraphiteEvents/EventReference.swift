import GraphiteCore
import Synchronization

/// An event with the reference identity of an EventRef. Its parameter table
/// is mutable, while copying the reference's value makes an independent event.
public final class EventReference: Sendable {
    struct State: Sendable {
        var event: CarbonEvent
        var retainCount: UInt = 1
        var queued = false
    }

    private let state: Mutex<State>

    public init(_ event: CarbonEvent) {
        state = Mutex(State(event: event))
    }

    public var event: CarbonEvent {
        get { state.withLock { $0.event } }
        set { state.withLock { $0.event = newValue } }
    }

    public var retainCount: UInt { state.withLock { $0.retainCount } }

    /// Creates a new reference with an independent parameter table.
    public func copy() -> EventReference { EventReference(event) }

    /// Adds an owner, as RetainEvent does.
    public func retain() {
        state.withLock { $0.retainCount += 1 }
    }

    /// Removes an owner, as ReleaseEvent does.
    public func release() {
        state.withLock { $0.retainCount -= 1 }
    }

    public func setTime(_ time: Double) {
        state.withLock { $0.event.time = time }
    }

    public func setParameter(_ name: FourCharCode, type: FourCharCode, bytes: [UInt8]) {
        state.withLock { $0.event.setParameter(name, type: type, bytes: bytes) }
    }

    public func removeParameter(_ name: FourCharCode) {
        state.withLock { $0.event.removeParameter(name) }
    }

    /// The same EventRef may only be posted to one queue at a time.
    fileprivate func beginQueueOwnership() -> Bool {
        state.withLock {
            guard !$0.queued else { return false }
            $0.queued = true
            $0.retainCount += 1
            return true
        }
    }

    /// Pulling transfers the queue's ownership; removing discards it.
    fileprivate func endQueueOwnership(transfer: Bool) {
        state.withLock {
            $0.queued = false
            if !transfer { $0.retainCount -= 1 }
        }
    }
}

/// A queue of EventRefs that preserves reference identity and ownership
/// when events are posted, examined, pulled or flushed.
public final class EventReferenceQueue: Sendable {
    private struct Entry: Sendable {
        let reference: EventReference
        let priority: EventPriority
    }

    private let entries = Mutex<[Entry]>([])

    public init() {}

    deinit { flush() }

    @discardableResult
    public func post(_ reference: EventReference, priority: EventPriority = .standard) -> Bool {
        entries.withLock {
            guard reference.beginQueueOwnership() else { return false }
            let index = $0.firstIndex { $0.priority < priority } ?? $0.endIndex
            $0.insert(Entry(reference: reference, priority: priority), at: index)
            return true
        }
    }

    /// A peek borrows the queue's reference; pulling transfers its ownership.
    public func receive(matching types: Set<EventType> = [], remove: Bool = true) -> EventReference? {
        entries.withLock {
            guard let index = $0.firstIndex(where: { types.isEmpty || types.contains($0.reference.event.type) }) else { return nil }
            if !remove { return $0[index].reference }
            let reference = $0.remove(at: index).reference
            reference.endQueueOwnership(transfer: true)
            return reference
        }
    }

    public func contains(_ reference: EventReference) -> Bool {
        entries.withLock { $0.contains { $0.reference === reference } }
    }

    @discardableResult
    public func remove(_ reference: EventReference) -> Bool {
        entries.withLock {
            guard let index = $0.firstIndex(where: { $0.reference === reference }) else { return false }
            $0.remove(at: index).reference.endQueueOwnership(transfer: false)
            return true
        }
    }

    public var count: Int { entries.withLock { $0.count } }

    public func flush(matching types: Set<EventType> = []) {
        entries.withLock {
            $0.removeAll { entry in
                guard types.isEmpty || types.contains(entry.reference.event.type) else { return false }
                entry.reference.endQueueOwnership(transfer: false)
                return true
            }
        }
    }

    /// A snapshot of the queue in posting priority order, for selection by
    /// host callbacks which may themselves alter the queue.
    public var references: [EventReference] { entries.withLock { $0.map(\.reference) } }
}
