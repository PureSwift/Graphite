import Synchronization

/// Secure event input: what password fields turn on so that other programs
/// can't read the keys typed. Calls nest: it stays on until each
/// EnableSecureEventInput has its DisableSecureEventInput. Disabling when
/// it is not on is a parameter error, and leaves it off.
public final class SecureEventInput: Sendable {
    private let count = Mutex(0)

    public init() {}

    /// EnableSecureEventInput.
    public func enable() { count.withLock { $0 += 1 } }

    /// DisableSecureEventInput: false if it was not enabled.
    @discardableResult
    public func disable() -> Bool {
        count.withLock { count in
            guard count > 0 else { return false }
            count -= 1
            return true
        }
    }

    /// IsSecureEventInputEnabled.
    public var isEnabled: Bool { count.withLock { $0 > 0 } }
}
