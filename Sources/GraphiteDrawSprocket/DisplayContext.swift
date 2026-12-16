// A DrawSprocket context: a display mode a program reserves, activates and
// draws in.

import GraphiteCore
import Graphite2D

/// DSpContextState.
public enum DisplayContextState: UInt32, Hashable, Sendable {
    case active = 0
    case paused = 1
    case inactive = 2
}

/// DSpContextReference.
public final class DisplayContext {

    /// The mode's size in pixels.
    public let width: Int
    public let height: Int

    /// The mode's depth.
    public let depth: Int

    /// DSpContext_GetState.
    public private(set) var state: DisplayContextState = .inactive

    public private(set) var isReserved = false

    private unowned let manager: DrawSprocket
    private var reservedAttributes: DisplayAttributes?
    private var front: Port?

    init(manager: DrawSprocket, width: Int, height: Int, depth: Int) {
        self.manager = manager
        self.width = width
        self.height = height
        self.depth = depth
    }

    /// DSpContext_Reserve: the program's context from now until it releases
    /// it, inactive until made active. `drawSprocketContextAlreadyReserved`
    /// when this or another context of the display is reserved;
    /// `drawSprocketInvalidAttributes` for attributes the mode can't give.
    public func reserve(_ desired: DisplayAttributes) throws(MacError) {
        try manager.requireStarted()
        guard manager.reservedContext == nil else { throw .drawSprocketContextAlreadyReserved }
        guard desired.displayWidth <= UInt32(width), desired.displayHeight <= UInt32(height),
              desired.displayDepthMask.isEmpty || desired.displayDepthMask.contains(DisplayDepthMask(depth: depth))
        else { throw .drawSprocketInvalidAttributes }
        reservedAttributes = desired
        isReserved = true
        state = .inactive
        manager.reservedContext = self
    }

    /// DSpContext_Release.
    public func release() throws(MacError) {
        try requireReserved()
        reset()
        manager.reservedContext = nil
    }

    func reset() {
        isReserved = false
        state = .inactive
        reservedAttributes = nil
        front = nil
    }

    /// DSpContext_SetState. A context made active from inactive starts with a
    /// black front buffer.
    public func setState(_ newState: DisplayContextState) throws(MacError) {
        try requireReserved()
        let wasInactive = state == .inactive
        state = newState
        if wasInactive, newState == .active {
            let pixels = try frontBuffer().pixels
            if let pixels { pixels.fill(pixels.bounds, with: pixels.value(for: .black)) }
        }
    }

    /// DSpContext_GetAttributes: the mode's, with the page count, back
    /// buffer and options a reserved context was reserved with.
    public func attributes() throws(MacError) -> DisplayAttributes {
        try manager.requireStarted()
        var result = DisplayAttributes(
            displayWidth: UInt32(width), displayHeight: UInt32(height), displayBestDepth: UInt32(depth),
            frequency: Fixed(rawValue: Int32(truncatingIfNeeded: manager.refreshRate << 16)))
        if let reserved = reservedAttributes {
            result.pageCount = reserved.pageCount
            result.backBufferBestDepth = reserved.backBufferBestDepth
            result.backBufferDepthMask = reserved.backBufferDepthMask
            result.contextOptions = reserved.contextOptions
            result.colorNeeds = reserved.colorNeeds
            result.gameMustConfirmSwitch = reserved.gameMustConfirmSwitch
        }
        return result
    }

    /// DSpContext_GetFrontBuffer: the port whose pixels are what the display
    /// shows. In a mode of the screen's depth and size they are the screen's
    /// own; otherwise they are the context's, and `DrawSprocket.present()`
    /// copies them to the screen.
    public func frontBuffer() throws(MacError) -> Port {
        try requireReserved()
        if let front { return front }
        let screen = manager.screen
        let port: Port
        if depth == screen.depth, width == screen.pixels.width, height == screen.pixels.height {
            port = Port(pixels: screen.pixels)
            port.device = screen
        } else {
            let bounds = Rect(top: 0, left: 0, bottom: Int16(height), right: Int16(width))
            guard let format = PixelFormat(depth: depth) else { throw .drawSprocketInvalidAttributes }
            port = Port(pixels: PixelBuffer(bounds: bounds, format: format))
        }
        front = port
        return port
    }

    /// DSpContext_GetDisplayID.
    public func displayID() throws(MacError) -> UInt32 {
        try manager.requireStarted()
        return manager.displayID
    }

    /// DSpContext_FadeGamma, DSpContext_FadeGammaIn and
    /// DSpContext_FadeGammaOut of this context's display: see `DrawSprocket`.
    public func fadeGamma(percent: Int32, zeroColor: RGBColor = .black) throws(MacError) {
        try manager.fadeGamma(percent: percent, zeroColor: zeroColor)
    }

    public func fadeGammaIn(zeroColor: RGBColor = .black) throws(MacError) {
        try manager.fadeGammaIn(zeroColor: zeroColor)
    }

    public func fadeGammaOut(zeroColor: RGBColor = .black) throws(MacError) {
        try manager.fadeGammaOut(zeroColor: zeroColor)
    }

    var frontPixels: PixelBuffer? { front?.pixels }

    private func requireReserved() throws(MacError) {
        try manager.requireStarted()
        guard isReserved else { throw .drawSprocketContextNotReserved }
    }
}
