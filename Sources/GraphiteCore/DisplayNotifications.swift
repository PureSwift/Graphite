/// Extended Display Manager registrations for a single application.
/// The host delivers notifications after releasing its registry lock,
/// since a notification routine can itself register or remove a listener.
public struct DisplayNotifications: Sendable {
    public enum Message: Int16, Sendable {
        case installed = 1, changed = 2, removed = 3, preparing = 4, dependents = 6
    }

    public struct Listener: Equatable, Sendable {
        public let procedure: UInt
        public let userData: UInt
        public let flags: UInt16
    }

    public private(set) var listeners: [Listener] = []

    public init() {}

    @discardableResult
    public mutating func register(procedure: UInt, userData: UInt, flags: UInt16) -> Listener? {
        guard procedure != 0 else { return nil }
        let listener = Listener(procedure: procedure, userData: userData, flags: flags)
        listeners.append(listener)
        return listener
    }

    public mutating func remove(procedure: UInt, userData: UInt) -> Listener? {
        guard let index = listeners.firstIndex(where: { $0.procedure == procedure && $0.userData == userData }) else { return nil }
        return listeners.remove(at: index)
    }
}
