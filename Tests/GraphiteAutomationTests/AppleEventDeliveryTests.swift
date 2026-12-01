import Synchronization
import Testing
import GraphiteCore
import GraphiteAutomation

@Suite struct AppleEventDeliveryTests {

    private typealias Entry = AppleEventDispatcher.Entry

    private func invocation(_ delivery: AppleEventDispatcher.Delivery) throws -> AppleEventDispatcher.Invocation {
        guard case .invoke(let invocation) = delivery else { throw MacError.parameter }
        return invocation
    }

    private func outcome(_ delivery: AppleEventDispatcher.Delivery) throws -> AppleEventDispatcher.Outcome {
        guard case .finished(let outcome) = delivery else { throw MacError.parameter }
        return outcome
    }

    @Test func guestHandlersAreInvocations() throws {
        let dispatcher = AppleEventDispatcher()
        let table = DescriptorTable()
        dispatcher.install(Entry(eventClass: "aevt", eventID: "oapp", guestProcedure: 0x1000, referenceConstant: 42))
        let event = AppleEvent(eventClass: "aevt", eventID: "oapp")
        let call = try invocation(dispatcher.beginDelivery(event, reply: AppleEvent.reply(to: event).descriptor, in: table))
        #expect(call.procedure == 0x1000 && call.referenceConstant == 42 && call.depth == 1 && !call.isSystem)
        // The guest reads the event and writes the reply through the table.
        #expect(try AppleEvent(table.descriptor(call.event)).eventID == "oapp")
        try table.update(call.reply) { $0[AppleEvent.Parameter.directObject] = Descriptor(text: "done") }
        #expect(dispatcher.openDeliveries == 1 && table.count == 2)
        let done = try outcome(dispatcher.complete(call, result: 0))
        #expect(done.result == 0 && done.error == nil)
        #expect(done.reply[AppleEvent.Parameter.directObject] == Descriptor(text: "done"))
        #expect(try AppleEvent(done.event) == event)
        // The loans are over.
        #expect(dispatcher.openDeliveries == 0 && table.count == 0)
        #expect(throws: MacError.notDescriptor) { try table.descriptor(call.reply) }
        #expect(throws: MacError.parameter) { try dispatcher.complete(call, result: 0) }
    }

    @Test func eventNotHandledFallsToTheSystemTable() throws {
        let dispatcher = AppleEventDispatcher()
        let table = DescriptorTable()
        let ran = Mutex<[String]>([])
        dispatcher.install(Entry(eventClass: "core", eventID: "getd", guestProcedure: 1))
        // Another of the application's, skipped once its first passes.
        dispatcher.install(Entry(eventClass: "core", eventID: DescriptorType.wildCard) { _, _ in ran.withLock { $0.append("app wildcard") } })
        dispatcher.install(Entry(eventClass: "core", eventID: "getd", isSystem: true, guestProcedure: 2))
        dispatcher.install(Entry(eventClass: DescriptorType.wildCard, eventID: DescriptorType.wildCard, isSystem: true) { _, reply in
            ran.withLock { $0.append("system wildcard") }
            reply[AppleEvent.Parameter.directObject] = Descriptor(true)
        })
        let event = AppleEvent(eventClass: "core", eventID: "getd")
        let first = try invocation(dispatcher.beginDelivery(event, reply: AppleEvent.reply(to: event).descriptor, in: table))
        #expect(first.procedure == 1)
        let second = try invocation(dispatcher.complete(first, result: -1708))
        #expect(second.procedure == 2 && second.isSystem && second.event == first.event)
        // The system's own errAEEventNotHandled goes no further.
        let done = try outcome(dispatcher.complete(second, result: -1708))
        #expect(done.error == .eventNotHandled)
        #expect(done.reply[AppleEvent.Parameter.errorNumber]?.load(as: Int32.self) == -1708)
        #expect(ran.withLock { $0 }.isEmpty)
        // A system handler of the host's after the guest's passes.
        dispatcher.install(Entry(eventClass: "core", eventID: "getd", isSystem: true, guestProcedure: 3))
        try dispatcher.remove(eventClass: "core", eventID: "getd", isSystem: true)
        let again = try invocation(dispatcher.beginDelivery(event, reply: AppleEvent.reply(to: event).descriptor, in: table))
        let handled = try outcome(dispatcher.complete(again, result: -1708))
        #expect(handled.result == 0 && handled.reply[AppleEvent.Parameter.directObject] == Descriptor(true))
        #expect(ran.withLock { $0 } == ["system wildcard"])
    }

    @Test func otherResultsEndTheDelivery() throws {
        let dispatcher = AppleEventDispatcher()
        let table = DescriptorTable()
        dispatcher.install(Entry(eventClass: "test", eventID: "fail", guestProcedure: 1))
        dispatcher.install(Entry(eventClass: "test", eventID: "fail", isSystem: true, guestProcedure: 2))
        let event = AppleEvent(eventClass: "test", eventID: "fail")
        // A negative OSErr goes in a reply that has no error number of its own.
        var call = try invocation(dispatcher.beginDelivery(event, reply: AppleEvent.reply(to: event).descriptor, in: table))
        var done = try outcome(dispatcher.complete(call, result: -1702))
        #expect(done.error == .corruptData && done.reply[AppleEvent.Parameter.errorNumber]?.load(as: Int32.self) == -1702)
        // One the handler gave stays; a sender with no reply gets typeNull.
        call = try invocation(dispatcher.beginDelivery(event, reply: AppleEvent.reply(to: event).descriptor, in: table))
        try table.update(call.reply) { $0[AppleEvent.Parameter.errorNumber] = Descriptor(Int32(-1)) }
        done = try outcome(dispatcher.complete(call, result: -1702))
        #expect(done.reply[AppleEvent.Parameter.errorNumber]?.load(as: Int32.self) == -1)
        call = try invocation(dispatcher.beginDelivery(event, in: table))
        done = try outcome(dispatcher.complete(call, result: -1702))
        #expect(done.reply.isNull && done.result == -1702)
        // No handler at all.
        done = try outcome(dispatcher.beginDelivery(AppleEvent(eventClass: "none", eventID: "none"), in: table))
        #expect(done.error == .eventNotHandled)
        #expect(table.count == 0)
    }

    @Test func deliveriesNestAndFinishInnermostFirst() throws {
        let dispatcher = AppleEventDispatcher()
        let table = DescriptorTable()
        dispatcher.install(Entry(eventClass: "test", eventID: "outr", guestProcedure: 1))
        dispatcher.install(Entry(eventClass: "test", eventID: "innr", guestProcedure: 2))
        let outer = try invocation(dispatcher.beginDelivery(AppleEvent(eventClass: "test", eventID: "outr"), in: table))
        // The outer handler sends an event of its own.
        let inner = try invocation(dispatcher.beginDelivery(AppleEvent(eventClass: "test", eventID: "innr"), in: table))
        #expect(inner.depth == 2 && dispatcher.openDeliveries == 2)
        #expect(throws: MacError.parameter) { try dispatcher.complete(outer, result: 0) }
        #expect(try outcome(dispatcher.complete(inner, result: 0)).result == 0)
        #expect(try outcome(dispatcher.complete(outer, result: 0)).result == 0)
        #expect(table.count == 0)
    }

    @Test func abandoningEndsTheDeliveriesInside() throws {
        let dispatcher = AppleEventDispatcher()
        let table = DescriptorTable()
        dispatcher.install(Entry(eventClass: "test", eventID: "loop", guestProcedure: 1))
        let event = AppleEvent(eventClass: "test", eventID: "loop")
        let outer = try invocation(dispatcher.beginDelivery(event, in: table))
        let inner = try invocation(dispatcher.beginDelivery(event, in: table))
        // The guest faults inside the outer handler's send.
        try dispatcher.abandon(outer)
        #expect(dispatcher.openDeliveries == 0 && table.count == 0)
        #expect(throws: MacError.parameter) { try dispatcher.complete(inner, result: 0) }
        #expect(throws: MacError.parameter) { try dispatcher.abandon(inner) }
    }

    @Test func hostHandlersRunWithinADelivery() throws {
        let dispatcher = AppleEventDispatcher()
        let table = DescriptorTable()
        dispatcher.install(Entry(eventClass: "test", eventID: "echo") { event, reply in
            reply[AppleEvent.Parameter.directObject] = event[parameter: AppleEvent.Parameter.directObject]
        })
        var event = AppleEvent(eventClass: "test", eventID: "echo")
        event[parameter: AppleEvent.Parameter.directObject] = Descriptor(Int32(5))
        let done = try outcome(dispatcher.beginDelivery(event, reply: AppleEvent.reply(to: event).descriptor, in: table))
        #expect(done.reply[AppleEvent.Parameter.directObject] == Descriptor(Int32(5)))
        // Synchronous dispatch takes only the host's handlers.
        dispatcher.install(Entry(eventClass: "test", eventID: "gues", guestProcedure: 1))
        var reply = Descriptor.null
        #expect(throws: MacError.eventNotHandled) { try dispatcher.dispatch(AppleEvent(eventClass: "test", eventID: "gues"), reply: &reply) }
        #expect(!dispatcher.sendCoreEvent(AppleEvent.Core.openApplication))
    }

    @Test func applicationWildcardsComeBeforeTheSystemTable() {
        let dispatcher = AppleEventDispatcher()
        dispatcher.install(Entry(eventClass: "aevt", eventID: "oapp", isSystem: true, guestProcedure: 1))
        dispatcher.install(Entry(eventClass: "aevt", eventID: DescriptorType.wildCard, guestProcedure: 2))
        dispatcher.install(Entry(eventClass: "aevt", eventID: "oapp", guestProcedure: 3))
        #expect(dispatcher.candidates(eventClass: "aevt", eventID: "oapp").map(\.procedure) == [3, 2, 1])
    }
}
