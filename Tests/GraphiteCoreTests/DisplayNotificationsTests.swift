import GraphiteCore
import Testing

@Test func displayNotificationRegistration() {
    var registry = DisplayNotifications()
    let first = registry.register(procedure: 1, userData: 2, flags: 0)
    let second = registry.register(procedure: 1, userData: 3, flags: 0)
    let removed = registry.remove(procedure: 1, userData: 2)
    #expect(first != nil && removed == first)
    #expect(registry.listeners.count == 1)
    #expect(registry.listeners.first == second)
    let missing = registry.remove(procedure: 1, userData: 2)
    #expect(missing == nil)
}
