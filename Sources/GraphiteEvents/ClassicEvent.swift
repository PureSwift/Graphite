import GraphiteCore
import Synchronization

/// The classic EventRecord; the host supplies ticks and global mouse state.
public struct ClassicEvent: Hashable, Sendable {
    public var what: UInt16
    public var message: UInt32
    public var when: UInt32
    public var where_: Point
    public var modifiers: UInt16

    public init(what: UInt16, message: UInt32 = 0, when: UInt32 = 0,
                location: Point = .zero, modifiers: UInt16 = 0) {
        self.what = what
        self.message = message
        self.when = when
        self.where_ = location
        self.modifiers = modifiers
    }
}

/// The classic queue supports EventAvail's peek, GetNextEvent's removal,
/// and FlushEvents' stop mask.
///
/// High-level events (kind 23, highLevelEventMask 0x0400) are kept apart
/// from the Operating System's queue, as the Event Manager kept them: they
/// are retrieved, in the order posted, only when no low-level event matches,
/// and FlushEvents neither removes them nor stops at them, as Mac OS 9.2.2
/// did (ReferenceTests/Retro68, HighLevelEventCapture.c). Masks: each kind
/// below 16 is its own bit, 1 << kind; kinds 16 to 22 match no mask.
public final class ClassicEventQueue: Sendable {

    private struct Entry: Sendable {
        var event: ClassicEvent
        var tag: UInt64?
    }

    private let events = Mutex<[Entry]>([])

    public init() {}

    public func post(_ event: ClassicEvent) { events.withLock { $0.append(Entry(event: event)) } }

    /// Posts an event with a tag of the poster's, which `contains(tag:)`
    /// finds while the event is queued.
    public func post(_ event: ClassicEvent, tag: UInt64) {
        events.withLock { $0.append(Entry(event: event, tag: tag)) }
    }

    /// Whether the event posted with a tag is still queued.
    public func contains(tag: UInt64) -> Bool {
        events.withLock { $0.contains { $0.tag == tag } }
    }

    public func next(mask: UInt16, remove: Bool = true) -> ClassicEvent? {
        events.withLock { queue in
            guard let index = queue.firstIndex(where: { !Self.isHighLevel($0.event) && Self.matches($0.event, mask) })
                    ?? queue.firstIndex(where: { Self.isHighLevel($0.event) && Self.matches($0.event, mask) }) else { return nil }
            return remove ? queue.remove(at: index).event : queue[index].event
        }
    }

    /// FlushEvents: removes the low-level events of a mask, up to the first
    /// of the stop mask.
    public func flush(mask: UInt16, stopMask: UInt16 = 0) {
        events.withLock { queue in
            let stop = queue.firstIndex { !Self.isHighLevel($0.event) && Self.matches($0.event, stopMask) } ?? queue.endIndex
            queue.replaceSubrange(0..<stop, with: queue[..<stop].filter { Self.isHighLevel($0.event) || !Self.matches($0.event, mask) })
        }
    }

    /// kHighLevelEvent.
    public static let highLevelEvent: UInt16 = 23

    /// highLevelEventMask.
    public static let highLevelEventMask: UInt16 = 0x0400

    private static func isHighLevel(_ event: ClassicEvent) -> Bool { event.what == highLevelEvent }

    private static func matches(_ event: ClassicEvent, _ mask: UInt16) -> Bool {
        let eventMask: UInt16
        if event.what == highLevelEvent {
            eventMask = highLevelEventMask
        } else if event.what < 16 {
            eventMask = UInt16(1) << event.what
        } else {
            return false
        }
        return mask & eventMask != 0
    }
}

/// The host blocks until input, a mouse-region transition, or the deadline.
/// The deadline is in seconds on the host's monotonic event clock.
public protocol ClassicEventHost: AnyObject {
    var eventTime: Double { get }
    var ticks: UInt32 { get }
    var mouseLocation: Point { get }
    var modifiers: UInt16 { get }
    func waitForClassicEvents(until deadline: Double, queue: ClassicEventQueue)
}

/// Classic Event Manager retrieval over a host's event source.
public final class ClassicEventManager {
    public let queue: ClassicEventQueue
    public let host: any ClassicEventHost

    public init(host: any ClassicEventHost, queue: ClassicEventQueue = ClassicEventQueue()) {
        self.host = host
        self.queue = queue
    }

    /// A missing event is represented by a null event with current input state.
    public func next(mask: UInt16, remove: Bool = true) -> (found: Bool, event: ClassicEvent) {
        if let event = queue.next(mask: mask, remove: remove) { return (true, event) }
        return (false, nullEvent())
    }

    /// WaitNextEvent's sleep is in 60 Hz ticks. `mouseInside`, when supplied,
    /// returns false after the mouse leaves the caller's region.
    public func waitNext(mask: UInt16, sleepTicks: UInt32,
                         mouseInside: ((Point) -> Bool)? = nil) -> (found: Bool, event: ClassicEvent) {
        let deadline = host.eventTime + Double(sleepTicks) / 60
        while true {
            if let event = queue.next(mask: mask) { return (true, event) }
            if let mouseInside, !mouseInside(host.mouseLocation) { return (false, nullEvent()) }
            guard host.eventTime < deadline else { return (false, nullEvent()) }
            host.waitForClassicEvents(until: deadline, queue: queue)
        }
    }

    private func nullEvent() -> ClassicEvent {
        ClassicEvent(what: 0, when: host.ticks, location: host.mouseLocation, modifiers: host.modifiers)
    }
}
