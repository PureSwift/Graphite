// What a program needs from its input devices (ISpNeed).

import GraphiteCore

/// ISpElementKind: what sort of control a need is.
public struct InputElementKind: RawRepresentable, Hashable, Sendable {

    public var rawValue: FourCharCode
    public init(rawValue: FourCharCode) { self.rawValue = rawValue }

    /// kISpElementKind_Button.
    public static var button: InputElementKind { InputElementKind(rawValue: "butn") }
    /// kISpElementKind_DPad.
    public static var directionPad: InputElementKind { InputElementKind(rawValue: "dpad") }
    /// kISpElementKind_Axis.
    public static var axis: InputElementKind { InputElementKind(rawValue: "axis") }
    /// kISpElementKind_Delta.
    public static var delta: InputElementKind { InputElementKind(rawValue: "dlta") }
    /// kISpElementKind_Movement.
    public static var movement: InputElementKind { InputElementKind(rawValue: "move") }
}

/// The values ISpElement_GetSimpleState answers.
public enum InputElementValue {

    /// kISpButtonUp and kISpButtonDown.
    public static let buttonUp: UInt32 = 0
    public static let buttonDown: UInt32 = 1

    /// kISpAxisMinimum, kISpAxisMiddle and kISpAxisMaximum.
    public static let axisMinimum: UInt32 = 0
    public static let axisMiddle: UInt32 = 0x7FFF_FFFF
    public static let axisMaximum: UInt32 = 0xFFFF_FFFF

    /// kISpPadIdle and the pad's eight directions, clockwise from the left.
    public static let padIdle: UInt32 = 0
    public static let padLeft: UInt32 = 1
    public static let padUpLeft: UInt32 = 2
    public static let padUp: UInt32 = 3
    public static let padUpRight: UInt32 = 4
    public static let padRight: UInt32 = 5
    public static let padDownRight: UInt32 = 6
    public static let padDown: UInt32 = 7
    public static let padDownLeft: UInt32 = 8
}

/// ISpNeed, without its reserved fields.
public struct InputNeed: Hashable, Sendable {

    /// The name the configuration dialog showed.
    public var name: String
    public var iconSuiteID: Int16
    public var playerNumber: UInt8
    public var group: UInt8
    public var kind: InputElementKind
    /// ISpElementLabel, what the control is for; 'none' for no particular
    /// use.
    public var label: FourCharCode
    public var flags: UInt32

    public init(name: String, kind: InputElementKind, label: FourCharCode = "none", iconSuiteID: Int16 = 0,
                playerNumber: UInt8 = 0, group: UInt8 = 0, flags: UInt32 = 0) {
        self.name = name
        self.kind = kind
        self.label = label
        self.iconSuiteID = iconSuiteID
        self.playerNumber = playerNumber
        self.group = group
        self.flags = flags
    }
}
