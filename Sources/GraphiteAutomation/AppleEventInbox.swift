// The Apple events waiting for a Classic program: each arrives as a
// high-level event in its Classic event queue, an EventRecord of kind 23
// whose message is the event's class and whose `where` is its ID, which the
// program finds with EventAvail, GetNextEvent or WaitNextEvent and hands to
// AEProcessAppleEvent. The event itself waits here until then.
//
// Retrieving the record does not deliver the event; AEProcessAppleEvent
// does, with the record of the event retrieved last. Events retrieved before
// it and never processed are dropped then, as a program that isn't aware of
// high-level events never processes them. Peeking with EventAvail retrieves
// nothing. Mac OS 9.2.2 behaved so (ReferenceTests/Retro68,
// HighLevelEventCapture.c): of two events retrieved, AEProcessAppleEvent
// delivered the second, and the first was gone.
//
// The launch events are the first a program gets: 'oapp' when it opens
// with no documents, 'odoc' or 'pdoc' with them, and after 'pdoc' a 'quit',
// as the Finder sends a program it started only to print.

import Synchronization
import GraphiteCore
import GraphiteEvents

public final class AppleEventInbox: Sendable {

    private struct Pending: Sendable {
        var tag: UInt64
        var event: AppleEvent
        var waitsForReply: Bool
    }

    private struct State: Sendable {
        var pending: [Pending] = []
        var nextTag: UInt64 = 1
    }

    public let queue: ClassicEventQueue

    private let state = Mutex(State())

    public init(queue: ClassicEventQueue) {
        self.queue = queue
    }

    /// The EventRecord an Apple event arrives as: kind 23, the class as the
    /// message, the ID as `where`, its high half the vertical coordinate.
    public static func record(for event: AppleEvent, when: UInt32 = 0, modifiers: UInt16 = 0) -> ClassicEvent {
        let id = event.eventID.rawValue
        return ClassicEvent(what: ClassicEventQueue.highLevelEvent, message: event.eventClass.rawValue, when: when,
                            location: Point(v: Int16(truncatingIfNeeded: id >> 16), h: Int16(truncatingIfNeeded: id)),
                            modifiers: modifiers)
    }

    /// The class and ID a high-level EventRecord names.
    public static func eventClassAndID(of record: ClassicEvent) -> (eventClass: FourCharCode, eventID: FourCharCode) {
        let id = UInt32(UInt16(bitPattern: record.where_.v)) << 16 | UInt32(UInt16(bitPattern: record.where_.h))
        return (FourCharCode(rawValue: record.message), FourCharCode(rawValue: id))
    }

    /// Events waiting: those queued and those retrieved but not processed.
    public var count: Int { state.withLock { $0.pending.count } }

    /// Queues an event for the program. A sender that waits for a reply
    /// gets one to fill in; else the reply is typeNull.
    public func post(_ event: AppleEvent, waitsForReply: Bool = false, when: UInt32 = 0) {
        state.withLock { state in
            let tag = state.nextTag
            state.nextTag &+= 1
            state.pending.append(Pending(tag: tag, event: event, waitsForReply: waitsForReply))
            queue.post(Self.record(for: event, when: when), tag: tag)
        }
    }

    /// Queues the events a program gets as it starts: 'oapp' with no
    /// documents; else 'odoc', or 'pdoc' and then 'quit', with the
    /// documents as a list in the direct object.
    public func postLaunch(documents: [Descriptor] = [], print: Bool = false, when: UInt32 = 0) {
        let core = AppleEvent.Core.self
        guard !documents.isEmpty || print else {
            post(AppleEvent(eventClass: core.eventClass, eventID: core.openApplication, target: AppleEvent.currentProcess), when: when)
            return
        }
        var event = AppleEvent(eventClass: core.eventClass, eventID: print ? core.printDocuments : core.openDocuments,
                               target: AppleEvent.currentProcess)
        event[parameter: AppleEvent.Parameter.directObject] = .list(documents)
        post(event, when: when)
        if print {
            post(AppleEvent(eventClass: core.eventClass, eventID: core.quitApplication, target: AppleEvent.currentProcess), when: when)
        }
    }

    /// AEProcessAppleEvent's first step: the event of the record retrieved
    /// last, and the reply for its handler, no longer waiting. Events
    /// retrieved before it are dropped. noOutstandingHLE for a record
    /// that isn't a high-level event, that names another event than the one
    /// retrieved last, or when none is waiting, as Mac OS 9.2.2 gave for
    /// each of these (ReferenceTests/Retro68, HighLevelEventCapture.c).
    public func take(_ record: ClassicEvent) throws(MacError) -> (event: AppleEvent, reply: Descriptor) {
        let taken: Pending? = state.withLock { state in
            guard record.what == ClassicEventQueue.highLevelEvent else { return nil }
            let retrieved = state.pending.indices.filter { !queue.contains(tag: state.pending[$0].tag) }
            guard let last = retrieved.last else { return nil }
            let pending = state.pending[last]
            let (eventClass, eventID) = Self.eventClassAndID(of: record)
            guard pending.event.eventClass == eventClass && pending.event.eventID == eventID else { return nil }
            state.pending.remove(atOffsets: retrieved)
            return pending
        }
        guard let taken else { throw .noOutstandingHighLevelEvent }
        return (taken.event, taken.waitsForReply ? AppleEvent.reply(to: taken.event).descriptor : .null)
    }

    /// AEProcessAppleEvent: delivers the event of a retrieved record to
    /// the program's handlers.
    public func process(_ record: ClassicEvent, with dispatcher: AppleEventDispatcher,
                        in table: DescriptorTable) throws(MacError) -> AppleEventDispatcher.Delivery {
        let (event, reply) = try take(record)
        return dispatcher.beginDelivery(event, reply: reply, in: table)
    }
}

private extension Array {
    mutating func remove(atOffsets offsets: [Int]) {
        for offset in offsets.sorted(by: >) { remove(at: offset) }
    }
}
