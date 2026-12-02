import Testing
import GraphiteEvents

@Suite struct SecureEventInputTests {
    @Test func enablingNests() {
        let input = SecureEventInput()
        #expect(!input.isEnabled)
        input.enable()
        input.enable()
        #expect(input.disable())
        #expect(input.isEnabled)
        #expect(input.disable())
        #expect(!input.isEnabled)
    }

    @Test func disablingWhenOffIsReportedAndStaysOff() {
        let input = SecureEventInput()
        #expect(!input.disable())
        #expect(!input.isEnabled)
        input.enable()
        #expect(input.isEnabled)
    }
}
