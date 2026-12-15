/// Carbon's idle notifications, driven by the host event loop's clock.
/// The host delivers the returned message after the state transition so
/// callbacks can reschedule or remove their own timer.
public struct IdleTimer: Sendable {
    public enum Message: UInt16, Sendable {
        case started = 1, idling, stopped
    }

    public let delay: Double
    public let interval: Double
    public private(set) var deadline: Double
    public private(set) var isIdle = false

    public init(now: Double, delay: Double, interval: Double) {
        self.delay = max(0, delay)
        self.interval = max(0, interval)
        deadline = now + self.delay
    }

    public mutating func reschedule(at time: Double) {
        deadline = time
    }

    public mutating func input(at now: Double) -> Message? {
        deadline = now + delay
        defer { isIdle = false }
        return isIdle ? .stopped : nil
    }

    public mutating func fire(at now: Double) -> Message? {
        guard now >= deadline else { return nil }
        deadline = interval > 0 ? now + interval : .infinity
        defer { isIdle = true }
        return isIdle ? .idling : .started
    }
}
