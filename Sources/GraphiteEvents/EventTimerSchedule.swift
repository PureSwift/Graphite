/// A Carbon event-loop timer's schedule in monotonic seconds. A timer with a
/// negative delay is suspended. A nonrepeating timer can be rescheduled after
/// it fires, until its owner explicitly removes it.
public struct EventTimerSchedule: Sendable {
    public private(set) var deadline: Double?
    public let interval: Double

    public init(now: Double, delay: Double, interval: Double) {
        self.interval = interval > 0 && interval.isFinite ? interval : 0
        reschedule(now: now, delay: delay)
    }

    public mutating func reschedule(now: Double, delay: Double) {
        if delay >= 0, (now + delay).isFinite {
            deadline = now + delay
        } else {
            deadline = nil
        }
    }

    /// Advance the schedule before invoking the timer's callback, allowing
    /// the callback to remove or reschedule the timer safely.
    public mutating func fire(at now: Double) -> Bool {
        guard let deadline, now >= deadline else { return false }
        reschedule(now: now, delay: interval > 0 ? interval : -1)
        return true
    }
}
