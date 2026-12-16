// InputSprocket over the host's keyboard: needs, the virtual elements made
// for them, and their states.

import GraphiteCore
import GraphiteEvents

/// ISpElementReference: a virtual element.
public final class InputElement {

    /// What the element was made for, or what ISpInit gave it.
    public internal(set) var need: InputNeed

    /// The keys that work it; nil leaves it at rest.
    public var binding: KeyBinding?

    init(need: InputNeed, binding: KeyBinding?) {
        self.need = need
        self.binding = binding
    }
}

/// ISpDeviceReference.
public struct InputDevice: Hashable, Sendable {

    public var name: String
    /// ISpDeviceClass.
    public var deviceClass: FourCharCode

    public init(name: String, deviceClass: FourCharCode) {
        self.name = name
        self.deviceClass = deviceClass
    }

    /// The host's keyboard, of kISpDeviceClass_Keyboard.
    public static var keyboard: InputDevice { InputDevice(name: "Keyboard", deviceClass: "keyd") }
}

/// InputSprocket's state. The elements answer from the host's `InputState`
/// while ISpInit is in effect, not suspended, and the keyboard is active.
public final class InputSprocket {

    /// The keys the host keeps down.
    public let input: InputState

    /// Whether ISpInit has been called and ISpStop not since.
    public private(set) var isStarted = false

    /// Whether ISpSuspend has been called and ISpResume not since.
    public private(set) var isSuspended = false

    /// The devices that are active; the keyboard is at first.
    public private(set) var activeDevices: Set<InputDevice> = [.keyboard]

    /// The needs ISpInit was given.
    public private(set) var needs: [InputNeed] = []

    /// The keys of a need, asked when its element is made and again at
    /// ISpInit. A host that knows its program answers here; nil takes
    /// `KeyBinding.standard(for:)`.
    public var bindingProvider: ((InputNeed) -> KeyBinding?)?

    /// What ISpConfigure does: a host's own configuration, if it has one.
    public var configureHandler: (() -> Void)?

    public init(input: InputState) {
        self.input = input
    }

    private func binding(for need: InputNeed) -> KeyBinding? {
        bindingProvider?(need) ?? KeyBinding.standard(for: need)
    }

    /// ISpElement_NewVirtualFromNeeds: an element for each need, in order.
    /// Programs call it before ISpInit.
    public func makeVirtualElements(for needs: [InputNeed]) -> [InputElement] {
        needs.map { InputElement(need: $0, binding: binding(for: $0)) }
    }

    /// ISpInit: starts InputSprocket with the program's needs and the
    /// elements to report them through, one for each.
    public func start(needs: [InputNeed], elements: [InputElement]) throws(MacError) {
        guard !isStarted else { throw .inputSprocketActive }
        guard needs.count == elements.count else { throw .parameter }
        for (need, element) in zip(needs, elements) where element.need != need {
            element.need = need
            element.binding = binding(for: need)
        }
        self.needs = needs
        isStarted = true
        isSuspended = false
        activeDevices = [.keyboard]
    }

    /// ISpStop.
    public func stop() throws(MacError) {
        try requireStarted()
        isStarted = false
        isSuspended = false
        needs = []
    }

    /// ISpSuspend: the elements rest until ISpResume.
    public func suspend() throws(MacError) {
        try requireStarted()
        isSuspended = true
    }

    /// ISpResume.
    public func resume() throws(MacError) {
        try requireStarted()
        isSuspended = false
    }

    /// ISpConfigure: there is no dialog of Graphite's.
    public func configure() throws(MacError) {
        try requireStarted()
        configureHandler?()
    }

    /// ISpDevices_Extract: the devices there are, the keyboard alone.
    public func devices() -> [InputDevice] {
        [.keyboard]
    }

    /// ISpDevices_Activate.
    public func activate(_ devices: [InputDevice]) {
        activeDevices.formUnion(devices)
    }

    /// ISpDevices_Deactivate.
    public func deactivate(_ devices: [InputDevice]) {
        activeDevices.subtract(devices)
    }

    /// ISpElement_GetSimpleState: an `InputElementValue`, of the element's
    /// kind. An element at rest answers button up, the axis's middle or the
    /// pad idle; delta and movement elements always answer 0.
    public func simpleState(of element: InputElement) -> UInt32 {
        let live = isStarted && !isSuspended && activeDevices.contains(.keyboard)
        func down(_ keys: [UInt8]) -> Bool { live && keys.contains { input.isKeyDown($0) } }
        switch element.need.kind {
        case .button:
            guard case .button(let keys) = element.binding, down(keys) else { return InputElementValue.buttonUp }
            return InputElementValue.buttonDown
        case .axis:
            guard case .axis(let negative, let positive) = element.binding else { return InputElementValue.axisMiddle }
            switch (down(negative), down(positive)) {
            case (true, false): return InputElementValue.axisMinimum
            case (false, true): return InputElementValue.axisMaximum
            default: return InputElementValue.axisMiddle
            }
        case .directionPad:
            guard case .directionPad(let up, let bottom, let left, let right) = element.binding else {
                return InputElementValue.padIdle
            }
            // Opposite directions cancel.
            let vertical = (down(bottom) ? 1 : 0) - (down(up) ? 1 : 0)
            let horizontal = (down(right) ? 1 : 0) - (down(left) ? 1 : 0)
            switch (vertical, horizontal) {
            case (0, -1): return InputElementValue.padLeft
            case (-1, -1): return InputElementValue.padUpLeft
            case (-1, 0): return InputElementValue.padUp
            case (-1, 1): return InputElementValue.padUpRight
            case (0, 1): return InputElementValue.padRight
            case (1, 1): return InputElementValue.padDownRight
            case (1, 0): return InputElementValue.padDown
            case (1, -1): return InputElementValue.padDownLeft
            default: return InputElementValue.padIdle
            }
        default:
            return 0
        }
    }

    private func requireStarted() throws(MacError) {
        guard isStarted else { throw .inputSprocketInactive }
    }
}
