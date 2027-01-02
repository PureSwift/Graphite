// A push button's colors as Mac OS 9.2.2 drew it in the Platinum appearance on
// a 32-bit screen: a grey face whatever its state, a black frame with a light
// edge above and to the left and a dark one below and to the right while it
// can be pressed, and a grey frame alone once it is dimmed. Measured from the
// screen of Mac OS 9.2.2 on a button's face, frame and edges.
//
// Not measured: a pressed button, which keeps the theme's look, and the
// corners to the pixel.

import GraphiteCore
import Graphite2D
import GraphiteAppearance

public struct PlatinumPushButton: Sendable {

    /// The face, in every state: the grey of a window's background.
    public static let face = RGBColor(red: 0xDDDD, green: 0xDDDD, blue: 0xDDDD)
    /// A dimmed button's frame.
    public static let dimmedFrame = RGBColor(red: 0x8888, green: 0x8888, blue: 0x8888)
    /// The edge below and to the right of an active button's face.
    public static let shadow = RGBColor(red: 0xAAAA, green: 0xAAAA, blue: 0xAAAA)

    /// The button's outline, with its corners.
    public var region: Region
    /// Whether it can be pressed.
    public var isActive: Bool

    public init(region: Region, isActive: Bool = true) {
        self.region = region
        self.isActive = isActive
    }

    /// A button that fills a rectangle but its corners, each two pixels short along the first line and
    /// one along the second, as the outline around a default button was seen to be.
    public init(bounds: Rect, isActive: Bool = true) {
        var region = Region(rect: bounds)
        if bounds.width > 4, bounds.height > 4 {
            region = Region(rect: bounds.insetBy(dh: 2, dv: 0))
                .union(Region(rect: bounds.insetBy(dh: 1, dv: 1)))
                .union(Region(rect: bounds.insetBy(dh: 0, dv: 2)))
        }
        self.init(region: region, isActive: isActive)
    }

    /// What to paint, in order: the frame, the face, and an active button's two edges.
    public var fills: [ThemeFill] {
        guard !region.isEmpty else { return [] }
        let inside = region.insetBy(dh: 1, dv: 1)
        var fills = [ThemeFill(region, isActive ? .black : Self.dimmedFrame), ThemeFill(inside, Self.face)]
        guard isActive else { return fills }
        // The pixels of the face with none above or to their left, and those with none below or to
        // their right. A corner that is both stays the face's.
        let light = inside.subtracting(inside.offsetBy(dh: 1, dv: 1))
        let dark = inside.subtracting(inside.offsetBy(dh: -1, dv: -1))
        fills.append(ThemeFill(light.subtracting(dark), .white))
        fills.append(ThemeFill(dark.subtracting(light), Self.shadow))
        return fills
    }
}
