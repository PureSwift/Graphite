// The gamma fade DrawSprocket puts on a display, as state the host applies to
// what it shows: the pixels themselves don't change.

import Graphite2D

/// A display's fade, as DSpContext_FadeGamma set it.
public struct GammaFade: Hashable, Sendable {

    /// percentOfOriginalIntensity: 100 shows colors as they are, 0 shows
    /// `zeroColor` alone, and more than 100 brightens them.
    public var percent: Int32

    /// The color shown at 0 percent.
    public var zeroColor: RGBColor

    public init(percent: Int32 = 100, zeroColor: RGBColor = .black) {
        self.percent = percent
        self.zeroColor = zeroColor
    }

    /// Whether colors are shown as they are.
    public var isIdentity: Bool { percent == 100 }

    /// The color the display shows for a color of its pixels.
    public func apply(to color: RGBColor) -> RGBColor {
        func channel(_ value: UInt16, _ zero: UInt16) -> UInt16 {
            let faded = Int64(zero) + (Int64(value) - Int64(zero)) * Int64(percent) / 100
            return UInt16(clamping: faded)
        }
        return RGBColor(red: channel(color.red, zeroColor.red),
                        green: channel(color.green, zeroColor.green),
                        blue: channel(color.blue, zeroColor.blue))
    }
}
