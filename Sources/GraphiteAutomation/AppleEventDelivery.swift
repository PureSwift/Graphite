// Delivering an Apple event to handlers that may be the guest's. The
// dispatcher lends the event and its reply from a DescriptorTable and tries
// its candidates in order: a host's handler it calls itself; for a guest's
// it gives the host an invocation to make (the procedure, the reference
// constant and the two borrowed descriptors), and the host completes it
// with the signed OSErr the procedure returned. errAEEventNotHandled from
// one of the application's handlers passes the event on to the system's
// table; any other result ends the delivery, and the loans with it, giving
// back the event and the reply as the handlers left them.
//
// A handler may send an event of its own, which begins a delivery inside
// its own; deliveries finish innermost first, so completing an outer one
// while an inner one is still open is paramErr. Abandoning a delivery, as
// when the guest faults or runs out of instructions, ends it and every
// delivery begun inside it.

import Synchronization
import GraphiteCore

public extension AppleEventDispatcher {

    /// A guest's handler to call: `procedure(event, reply, referenceConstant)`.
    struct Invocation: Hashable, Sendable {

        /// The delivery's own number.
        public let delivery: UInt64

        /// The handler's table entry: its class and ID, which may be
        /// typeWildCard, and its table.
        public let eventClass: FourCharCode

        public let eventID: FourCharCode

        public let isSystem: Bool

        /// The guest's UPP and reference constant, as installed.
        public let procedure: UInt

        public let referenceConstant: UInt

        /// The event and reply, lent for the call.
        public let event: DescriptorID

        public let reply: DescriptorID

        /// 1 for a delivery begun outside any handler, one more for each
        /// delivery it is inside.
        public let depth: Int
    }

    /// How a finished delivery went.
    struct Outcome: Hashable, Sendable {

        /// The event, with whatever parameters the handlers changed.
        public var event: Descriptor

        /// The reply: a failed handler's result is its keyErrorNumber,
        /// unless the handler gave one, or it is typeNull.
        public var reply: Descriptor

        /// The last handler's result: errAEEventNotHandled if none took the
        /// event.
        public var result: Int16

        public var error: MacError? { result == 0 ? nil : MacError(Int32(result)) }
    }

    /// A step of a delivery.
    enum Delivery: Hashable, Sendable {
        /// The host calls a guest's handler, then completes the invocation.
        case invoke(Invocation)
        /// The delivery is over.
        case finished(Outcome)
    }

    /// The deliveries open, innermost last.
    var openDeliveries: Int { deliveries.withLock { $0.open.count } }

    /// AEProcessAppleEvent's, AESend's and AEResumeTheCurrentEvent's work:
    /// begins delivering an event, lending it and the reply from a table.
    func beginDelivery(_ event: AppleEvent, reply: Descriptor = .null, in table: DescriptorTable) -> Delivery {
        let token = deliveries.withLock { stack in
            let token = stack.next
            stack.next &+= 1
            stack.open.append(OpenDelivery(token: token, table: table, event: table.lend(event.descriptor),
                                           reply: table.lend(reply),
                                           remaining: candidates(eventClass: event.eventClass, eventID: event.eventID)))
            return token
        }
        return advance(token, after: nil)
    }

    /// Completes the invocation a delivery asked for with the result the
    /// guest's handler returned. paramErr for an invocation that isn't the
    /// innermost delivery's outstanding one.
    func complete(_ invocation: Invocation, result: Int16) throws(MacError) -> Delivery {
        let valid = deliveries.withLock { stack in
            guard let last = stack.open.last, last.token == invocation.delivery, last.current?.procedure == invocation.procedure,
                  last.current?.isSystem == invocation.isSystem else { return false }
            stack.open[stack.open.count - 1].current = nil
            return true
        }
        guard valid else { throw .parameter }
        return advance(invocation.delivery, after: (isSystem: invocation.isSystem, result: result))
    }

    /// Ends a delivery the host can't complete, and every delivery begun
    /// inside it, ending their loans. paramErr for one not open.
    func abandon(_ invocation: Invocation) throws(MacError) {
        let ended = deliveries.withLock { stack -> [OpenDelivery]? in
            guard let index = stack.open.firstIndex(where: { $0.token == invocation.delivery }) else { return nil }
            defer { stack.open.removeSubrange(index...) }
            return Array(stack.open[index...])
        }
        guard let ended else { throw .parameter }
        for delivery in ended.reversed() {
            _ = try? delivery.table.endLoan(delivery.event)
            _ = try? delivery.table.endLoan(delivery.reply)
        }
    }

    // MARK: Steps

    /// Moves a delivery on: to its next handler after one that returned a
    /// result, or to its first.
    private func advance(_ token: UInt64, after last: (isSystem: Bool, result: Int16)?) -> Delivery {
        var last = last
        while true {
            if let (isSystem, result) = last {
                guard result == MacError.eventNotHandled.code16 && !isSystem else { return finish(token, result: result) }
            }
            let step = deliveries.withLock { stack -> (entry: Entry, delivery: OpenDelivery, depth: Int)? in
                guard let index = stack.open.firstIndex(where: { $0.token == token }) else { return nil }
                if last != nil { stack.open[index].remaining.removeAll { !$0.isSystem } }
                guard !stack.open[index].remaining.isEmpty else { return nil }
                let entry = stack.open[index].remaining.removeFirst()
                if entry.isGuest { stack.open[index].current = entry }
                return (entry, stack.open[index], index + 1)
            }
            guard let (entry, delivery, depth) = step else { return finish(token, result: MacError.eventNotHandled.code16) }
            guard let handler = entry.handler else {
                return .invoke(Invocation(delivery: token, eventClass: entry.eventClass, eventID: entry.eventID,
                                          isSystem: entry.isSystem, procedure: entry.procedure,
                                          referenceConstant: entry.referenceConstant,
                                          event: delivery.event, reply: delivery.reply, depth: depth))
            }
            last = (entry.isSystem, Self.call(handler, delivery))
        }
    }

    /// Calls a host's handler on the lent event and reply, outside the
    /// dispatcher's lock, giving its result.
    private static func call(_ handler: Handler, _ delivery: OpenDelivery) -> Int16 {
        do throws(MacError) {
            let descriptor = try delivery.table.descriptor(delivery.event)
            var reply = try delivery.table.descriptor(delivery.reply)
            let event = try AppleEvent(descriptor)
            defer { try? delivery.table.replace(delivery.reply, with: reply) }
            try handler(event, &reply)
            return 0
        } catch {
            return error.code16
        }
    }

    /// Ends a delivery and its loans.
    private func finish(_ token: UInt64, result: Int16) -> Delivery {
        let delivery = deliveries.withLock { stack -> OpenDelivery? in
            guard let index = stack.open.firstIndex(where: { $0.token == token }) else { return nil }
            return stack.open.remove(at: index)
        }
        guard let delivery else { return .finished(Outcome(event: .null, reply: .null, result: result)) }
        let event = (try? delivery.table.endLoan(delivery.event)) ?? .null
        var reply = (try? delivery.table.endLoan(delivery.reply)) ?? .null
        if result != 0, !reply.isNull, reply[AppleEvent.Parameter.errorNumber] == nil {
            reply[AppleEvent.Parameter.errorNumber] = Descriptor(Int32(result))
        }
        return .finished(Outcome(event: event, reply: reply, result: result))
    }
}

/// A delivery begun and not finished.
struct OpenDelivery: Sendable {
    var token: UInt64
    var table: DescriptorTable
    var event: DescriptorID
    var reply: DescriptorID
    /// The handlers left to try.
    var remaining: [AppleEventDispatcher.Entry]
    /// The guest's handler the host is calling.
    var current: AppleEventDispatcher.Entry?
}

struct DeliveryStack: Sendable {
    var open: [OpenDelivery] = []
    var next: UInt64 = 1
}

extension MacError {
    /// The result as an OSErr.
    var code16: Int16 { Int16(truncatingIfNeeded: code) }
}
