// The keys that work a need. Mac OS took them from the keyboard's driver and
// the program's set lists; here the host says, and the defaults are
// Graphite's own.

/// Mac virtual key codes; a control with several is worked by any of them.
public enum KeyBinding: Hashable, Sendable {

    case button([UInt8])
    case axis(negative: [UInt8], positive: [UInt8])
    case directionPad(up: [UInt8], down: [UInt8], left: [UInt8], right: [UInt8])

    /// The binding Graphite gives a need the host has none for, from its
    /// kind and the words of its name: the arrows for directions, space to
    /// jump, command to fire or attack, option to pick up or throw, shift to
    /// change, Escape to quit and P to pause. Nil for a need it can't tell.
    public static func standard(for need: InputNeed) -> KeyBinding? {
        let left: UInt8 = 0x7B, right: UInt8 = 0x7C, down: UInt8 = 0x7D, up: UInt8 = 0x7E
        let words = Set(need.name.lowercased().split { !$0.isLetter }.map(String.init))
        func has(_ any: String...) -> Bool { any.contains { words.contains($0) } }
        switch need.kind {
        case .directionPad:
            return .directionPad(up: [up], down: [down], left: [left], right: [right])
        case .axis:
            if has("turn", "x", "steer", "horizontal", "yaw", "roll") { return .axis(negative: [left], positive: [right]) }
            if has("y", "vertical", "pitch", "forward", "move", "walk", "throttle") {
                return .axis(negative: [down], positive: [up])
            }
            return nil
        case .button:
            if has("change", "switch", "next", "select") { return .button([0x38]) }
            if has("jump") { return .button([0x31]) }
            if has("fire", "attack", "shoot") { return .button([0x37]) }
            if has("pick", "pickup", "throw", "grab") { return .button([0x3A]) }
            if has("quit", "escape", "abort") { return .button([0x35]) }
            if has("pause") { return .button([0x23]) }
            if has("left") { return .button([left]) }
            if has("right") { return .button([right]) }
            if has("forward", "forwards", "up") { return .button([up]) }
            if has("back", "backward", "backwards", "reverse", "down") { return .button([down]) }
            return nil
        default:
            return nil
        }
    }
}
