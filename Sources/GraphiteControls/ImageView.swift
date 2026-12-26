// How an image view shows its image. The image is the host's.

import GraphiteCore

/// The settings of an image view.
public struct ImageView: Hashable, Sendable {

    /// kHIImageViewAutoTransform…: when an image is dimmed.
    public struct Transforms: OptionSet, Hashable, Sendable {
        public let rawValue: UInt32
        public init(rawValue: UInt32) { self.rawValue = rawValue }
        public static let onDisable = Transforms(rawValue: 1 << 0)
        public static let onDeactivate = Transforms(rawValue: 1 << 1)
    }

    /// Whether the image covers everything behind it. Its alpha is then of
    /// no use.
    public var isOpaque = false

    /// How much the image hides, from 0 to 1.
    public var alpha = 1.0

    /// Whether the image is sized to the view, not cut off by it.
    public var scalesToFit = false

    public var transforms: Transforms = []

    public init() {}

    /// The alpha the image is drawn with.
    public var shownAlpha: Double { isOpaque ? 1 : min(max(alpha, 0), 1) }

    /// Where an image of a size is drawn in a view: all of the view, or its
    /// own size from the top left, for the view to cut off.
    public func destination(width: Int, height: Int, in bounds: Rect) -> Rect {
        guard !scalesToFit else { return bounds }
        return Rect(top: bounds.top, left: bounds.left, bottom: Int16(clamping: Int(bounds.top) + height),
                    right: Int16(clamping: Int(bounds.left) + width))
    }

    /// Whether the image is dimmed in a view that is as given.
    public func isDimmed(isEnabled: Bool, isActive: Bool) -> Bool {
        (!isEnabled && transforms.contains(.onDisable)) || (!isActive && transforms.contains(.onDeactivate))
    }
}
