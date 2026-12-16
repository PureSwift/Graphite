// DSpContextAttributes: what a program asks of a display mode, and what a
// context answers.

import GraphiteCore

/// DSpDepthMask: the depths a program accepts.
public struct DisplayDepthMask: OptionSet, Hashable, Sendable {

    public var rawValue: UInt32
    public init(rawValue: UInt32) { self.rawValue = rawValue }

    /// kDSpDepthMask_1.
    public static var depth1: DisplayDepthMask { DisplayDepthMask(rawValue: 1 << 0) }
    /// kDSpDepthMask_2.
    public static var depth2: DisplayDepthMask { DisplayDepthMask(rawValue: 1 << 1) }
    /// kDSpDepthMask_4.
    public static var depth4: DisplayDepthMask { DisplayDepthMask(rawValue: 1 << 2) }
    /// kDSpDepthMask_8.
    public static var depth8: DisplayDepthMask { DisplayDepthMask(rawValue: 1 << 3) }
    /// kDSpDepthMask_16.
    public static var depth16: DisplayDepthMask { DisplayDepthMask(rawValue: 1 << 4) }
    /// kDSpDepthMask_32.
    public static var depth32: DisplayDepthMask { DisplayDepthMask(rawValue: 1 << 5) }
    /// kDSpDepthMask_All.
    public static var all: DisplayDepthMask { DisplayDepthMask(rawValue: ~0) }

    /// The bit of a depth; empty for one QuickDraw hasn't.
    public init(depth: Int) {
        switch depth {
        case 1, 2, 4, 8, 16, 32: self.init(rawValue: 1 << UInt32(depth.trailingZeroBitCount))
        default: self.init(rawValue: 0)
        }
    }
}

/// DSpColorNeeds.
public enum DisplayColorNeeds: UInt32, Hashable, Sendable {
    case dontCare = 0
    case request = 1
    case require = 2
}

/// DSpContextAttributes, without its reserved fields and color table.
public struct DisplayAttributes: Hashable, Sendable {

    /// The refresh rate in hertz; 0 for any.
    public var frequency: Fixed
    public var displayWidth: UInt32
    public var displayHeight: UInt32
    public var colorNeeds: DisplayColorNeeds
    /// contextOptions, kept as the program gave them.
    public var contextOptions: UInt32
    public var backBufferDepthMask: DisplayDepthMask
    public var displayDepthMask: DisplayDepthMask
    public var backBufferBestDepth: UInt32
    public var displayBestDepth: UInt32
    public var pageCount: UInt32
    public var gameMustConfirmSwitch: Bool

    public init(displayWidth: UInt32, displayHeight: UInt32, displayBestDepth: UInt32 = 32,
                displayDepthMask: DisplayDepthMask? = nil, backBufferBestDepth: UInt32? = nil,
                backBufferDepthMask: DisplayDepthMask? = nil, pageCount: UInt32 = 1,
                colorNeeds: DisplayColorNeeds = .require, contextOptions: UInt32 = 0,
                frequency: Fixed = Fixed(rawValue: 0), gameMustConfirmSwitch: Bool = false) {
        self.displayWidth = displayWidth
        self.displayHeight = displayHeight
        self.displayBestDepth = displayBestDepth
        self.displayDepthMask = displayDepthMask ?? DisplayDepthMask(depth: Int(displayBestDepth))
        self.backBufferBestDepth = backBufferBestDepth ?? displayBestDepth
        self.backBufferDepthMask = backBufferDepthMask ?? DisplayDepthMask(depth: Int(backBufferBestDepth ?? displayBestDepth))
        self.pageCount = pageCount
        self.colorNeeds = colorNeeds
        self.contextOptions = contextOptions
        self.frequency = frequency
        self.gameMustConfirmSwitch = gameMustConfirmSwitch
    }
}
