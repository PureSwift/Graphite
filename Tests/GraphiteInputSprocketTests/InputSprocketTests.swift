import Testing
import GraphiteCore
import GraphiteEvents
import GraphiteInputSprocket

@Suite struct InputSprocketTests {
    let input = InputState()
    let needs = [
        InputNeed(name: "Jump", kind: .button),
        InputNeed(name: "Turn", kind: .axis),
        InputNeed(name: "Move", kind: .directionPad),
        InputNeed(name: "Frobnicate", kind: .button),
    ]

    @Test func elementsFollowTheKeys() throws {
        let sprocket = InputSprocket(input: input)
        // Made before ISpInit, as programs do.
        let elements = sprocket.makeVirtualElements(for: needs)
        input.setKey(0x31, down: true)
        #expect(sprocket.simpleState(of: elements[0]) == InputElementValue.buttonUp)
        try sprocket.start(needs: needs, elements: elements)
        #expect(sprocket.simpleState(of: elements[0]) == InputElementValue.buttonDown)
        #expect(sprocket.simpleState(of: elements[1]) == InputElementValue.axisMiddle)
        input.setKey(0x7B, down: true)
        #expect(sprocket.simpleState(of: elements[1]) == InputElementValue.axisMinimum)
        #expect(sprocket.simpleState(of: elements[2]) == InputElementValue.padLeft)
        input.setKey(0x7E, down: true)
        #expect(sprocket.simpleState(of: elements[2]) == InputElementValue.padUpLeft)
        input.setKey(0x7C, down: true)
        #expect(sprocket.simpleState(of: elements[1]) == InputElementValue.axisMiddle)
        #expect(sprocket.simpleState(of: elements[2]) == InputElementValue.padUp)
        #expect(elements[3].binding == nil)
        #expect(sprocket.simpleState(of: elements[3]) == InputElementValue.buttonUp)
    }

    @Test func suspendingAndDeactivatingRest() throws {
        let sprocket = InputSprocket(input: input)
        let elements = sprocket.makeVirtualElements(for: needs)
        try sprocket.start(needs: needs, elements: elements)
        input.setKey(0x31, down: true)
        try sprocket.suspend()
        #expect(sprocket.simpleState(of: elements[0]) == 0)
        try sprocket.resume()
        #expect(sprocket.simpleState(of: elements[0]) == 1)
        sprocket.deactivate(sprocket.devices())
        #expect(sprocket.simpleState(of: elements[0]) == 0)
        sprocket.activate(sprocket.devices())
        #expect(sprocket.simpleState(of: elements[0]) == 1)
    }

    @Test func startingAndStopping() throws {
        let sprocket = InputSprocket(input: input)
        #expect(throws: MacError.inputSprocketInactive) { try sprocket.stop() }
        #expect(throws: MacError.inputSprocketInactive) { try sprocket.configure() }
        #expect(throws: MacError.parameter) { try sprocket.start(needs: needs, elements: []) }
        var configured = 0
        sprocket.configureHandler = { configured += 1 }
        try sprocket.start(needs: [], elements: [])
        #expect(throws: MacError.inputSprocketActive) { try sprocket.start(needs: [], elements: []) }
        try sprocket.configure()
        #expect(configured == 1)
        try sprocket.stop()
        #expect(!sprocket.isStarted)
    }

    @Test func hostBindingsComeFirst() {
        let sprocket = InputSprocket(input: input)
        sprocket.bindingProvider = { $0.name == "Frobnicate" ? .button([0x0C]) : nil }
        let elements = sprocket.makeVirtualElements(for: needs)
        #expect(elements[3].binding == .button([0x0C]))
        #expect(elements[0].binding == .button([0x31]))
    }
}
