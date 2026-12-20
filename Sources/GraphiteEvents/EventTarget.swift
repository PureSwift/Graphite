/// A handler either handles an event, declines it, or reports a status.
public enum EventHandlingResult: Equatable, Sendable {
    case handled
    case notHandled
    case error(Int32)
}

/// The continuation supplied to a handler invokes the next matching handler.
public typealias EventHandler = (inout CarbonEvent, (inout CarbonEvent) -> EventHandlingResult) -> EventHandlingResult

/// Installed handlers are called newest first. A handler may explicitly call
/// the continuation to wrap the rest of the chain; returning notHandled
/// without doing so automatically passes the event along.
public final class EventTarget {
    private struct Registration {
        let id: UInt64
        var types: Set<EventType>
        let handler: EventHandler
    }
    private var registrations: [Registration] = []
    private var nextID: UInt64 = 1

    public init() {}

    @discardableResult
    public func install(types: Set<EventType>, handler: @escaping EventHandler) -> UInt64 {
        let id = nextID
        nextID &+= 1
        registrations.insert(Registration(id: id, types: types, handler: handler), at: 0)
        return id
    }

    /// Removes an installed handler. False for one never installed or
    /// already removed, which RemoveEventHandler answers with a parameter
    /// error.
    @discardableResult
    public func remove(_ id: UInt64) -> Bool {
        guard let index = registrations.firstIndex(where: { $0.id == id }) else { return false }
        registrations.remove(at: index)
        return true
    }

    /// AddEventTypesToHandler: false for a handler that isn't installed.
    @discardableResult
    public func addTypes(_ types: Set<EventType>, to id: UInt64) -> Bool {
        guard let index = registrations.firstIndex(where: { $0.id == id }) else { return false }
        registrations[index].types.formUnion(types)
        return true
    }

    /// RemoveEventTypesFromHandler: false for a handler that isn't installed.
    @discardableResult
    public func removeTypes(_ types: Set<EventType>, from id: UInt64) -> Bool {
        guard let index = registrations.firstIndex(where: { $0.id == id }) else { return false }
        registrations[index].types.subtract(types)
        return true
    }

    /// With the send-to-all option, every matching handler is invoked even
    /// when an earlier handler handles the event or returns an error.
    public func send(_ event: inout CarbonEvent, toAllHandlers: Bool = false) -> EventHandlingResult {
        let handlers = registrations.filter { $0.types.contains(event.type) }.map(\.handler)
        func dispatch(_ index: Int, _ event: inout CarbonEvent) -> EventHandlingResult {
            guard index < handlers.count else { return .notHandled }
            var nextResult: EventHandlingResult?
            let result = handlers[index](&event) { nextEvent in
                let next = dispatch(index + 1, &nextEvent)
                nextResult = next
                return next
            }
            if toAllHandlers {
                let remaining = nextResult ?? dispatch(index + 1, &event)
                return result == .notHandled ? remaining : result
            }
            return result == .notHandled && nextResult == nil ? dispatch(index + 1, &event) : result
        }
        return dispatch(0, &event)
    }
}
