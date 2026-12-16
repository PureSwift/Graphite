// DrawSprocket over the one screen a host has: finding a display mode, and
// the gamma fades of the display.

import GraphiteCore
import Graphite2D

/// DrawSprocket's state: whether it has started, the modes it offers, the
/// reserved context and the display's fade. The screen keeps its size and
/// depth; a mode of another depth draws in pixels of its own, which
/// `present()` copies to the screen.
public final class DrawSprocket {

    /// The host's screen.
    public let screen: GraphicsDevice

    /// The depths modes are offered in.
    public let depths: [Int]

    /// The screen's DisplayIDType.
    public let displayID: UInt32

    /// Whether DSpStartup has been called and DSpShutdown not since.
    public private(set) var isStarted = false

    /// The display's fade, which the host applies to what it shows.
    public private(set) var gamma = GammaFade()

    /// Called each time the fade changes, so the host can show it.
    /// `fadeGammaIn` and `fadeGammaOut` call it `fadeStepCount` times; a host
    /// that wants the fade to take time waits here.
    public var gammaDidChange: ((GammaFade) -> Void)?

    /// The steps of `fadeGammaIn` and `fadeGammaOut`.
    public var fadeStepCount = 32

    /// The context a program has reserved.
    public internal(set) var reservedContext: DisplayContext?

    private var contexts: [DisplayContext] = []

    public init(screen: GraphicsDevice, depths: [Int] = [16, 32], displayID: UInt32 = 1) {
        self.screen = screen
        self.depths = depths
        self.displayID = displayID
    }

    var refreshRate: Int { screen.displayModes.first?.refreshRate ?? 60 }

    func requireStarted() throws(MacError) {
        guard isStarted else { throw .drawSprocketNotInitialized }
    }

    /// DSpStartup.
    public func startUp() {
        guard !isStarted else { return }
        isStarted = true
        contexts = depths.map {
            DisplayContext(manager: self, width: screen.pixels.width, height: screen.pixels.height, depth: $0)
        }
    }

    /// DSpShutdown: releases the reserved context and ends any fade.
    public func shutDown() {
        guard isStarted else { return }
        reservedContext?.reset()
        reservedContext = nil
        contexts = []
        isStarted = false
        setGamma(GammaFade())
    }

    /// DSpFindBestContext: the mode of the best depth the attributes ask,
    /// else of the deepest they accept. `drawSprocketContextNotFound` when
    /// the screen is too small or none of the depths is accepted.
    public func findBestContext(_ attributes: DisplayAttributes) throws(MacError) -> DisplayContext {
        try requireStarted()
        let fitting = contexts.filter {
            attributes.displayWidth <= UInt32($0.width) && attributes.displayHeight <= UInt32($0.height)
                && (attributes.displayDepthMask.isEmpty
                    || attributes.displayDepthMask.contains(DisplayDepthMask(depth: $0.depth)))
        }
        let best = fitting.first { UInt32($0.depth) == attributes.displayBestDepth }
            ?? fitting.max { $0.depth < $1.depth }
        guard let best else { throw .drawSprocketContextNotFound }
        return best
    }

    /// DSpCanUserSelectContext: false, as there is one display and nothing to
    /// choose between.
    public func canUserSelectContext(_ attributes: DisplayAttributes) throws(MacError) -> Bool {
        try requireStarted()
        return false
    }

    /// DSpUserSelectContext: the best context, with no dialog.
    public func userSelectContext(_ attributes: DisplayAttributes) throws(MacError) -> DisplayContext {
        try findBestContext(attributes)
    }

    /// Copies the active context's pixels to the screen when they aren't the
    /// screen's own. The host calls it before it shows a frame.
    public func present() {
        guard let context = reservedContext, context.state == .active,
              let pixels = context.frontPixels, pixels !== screen.pixels else { return }
        let target = screen.pixels
        for row in 0 ..< min(pixels.height, target.height) {
            for column in 0 ..< min(pixels.width, target.width) {
                let color = pixels.color(for: pixels.value(column: column, row: row))
                target.setValue(target.value(for: color), column: column, row: row)
            }
        }
    }

    /// DSpContext_FadeGamma with a nil context, the whole display.
    public func fadeGamma(percent: Int32, zeroColor: RGBColor = .black) throws(MacError) {
        try requireStarted()
        setGamma(GammaFade(percent: max(0, percent), zeroColor: zeroColor))
    }

    /// DSpContext_FadeGammaIn: from `zeroColor` to the colors as they are.
    public func fadeGammaIn(zeroColor: RGBColor = .black) throws(MacError) {
        try fade(from: 0, to: 100, zeroColor: zeroColor)
    }

    /// DSpContext_FadeGammaOut: from the colors as they are to `zeroColor`.
    public func fadeGammaOut(zeroColor: RGBColor = .black) throws(MacError) {
        try fade(from: 100, to: 0, zeroColor: zeroColor)
    }

    private func fade(from start: Int, to end: Int, zeroColor: RGBColor) throws(MacError) {
        try requireStarted()
        let steps = max(1, fadeStepCount)
        for step in 1 ... steps {
            setGamma(GammaFade(percent: Int32(start + (end - start) * step / steps), zeroColor: zeroColor))
        }
    }

    private func setGamma(_ value: GammaFade) {
        gamma = value
        gammaDidChange?(value)
    }
}
