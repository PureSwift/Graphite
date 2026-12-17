// HIGeometry: points, sizes and rectangles that needn't be on whole pixels,
// and the spaces they are measured in.

import GraphiteCore

/// HIPoint.
public struct ViewPoint: Hashable, Sendable {
    public var x: Double
    public var y: Double

    public init(x: Double, y: Double) {
        self.x = x
        self.y = y
    }

    public static var zero: ViewPoint { ViewPoint(x: 0, y: 0) }

    public static func + (a: ViewPoint, b: ViewPoint) -> ViewPoint { ViewPoint(x: a.x + b.x, y: a.y + b.y) }
    public static func - (a: ViewPoint, b: ViewPoint) -> ViewPoint { ViewPoint(x: a.x - b.x, y: a.y - b.y) }
}

/// HISize.
public struct ViewSize: Hashable, Sendable {
    public var width: Double
    public var height: Double

    public init(width: Double, height: Double) {
        self.width = width
        self.height = height
    }

    public static var zero: ViewSize { ViewSize(width: 0, height: 0) }
}

/// HIRect. Its size can be negative, as a view's can.
public struct ViewRect: Hashable, Sendable {
    public var origin: ViewPoint
    public var size: ViewSize

    public init(origin: ViewPoint, size: ViewSize) {
        self.origin = origin
        self.size = size
    }

    public init(x: Double, y: Double, width: Double, height: Double) {
        self.init(origin: ViewPoint(x: x, y: y), size: ViewSize(width: width, height: height))
    }

    public init(_ rect: Rect) {
        self.init(x: Double(rect.left), y: Double(rect.top), width: Double(rect.right) - Double(rect.left),
                  height: Double(rect.bottom) - Double(rect.top))
    }

    public static var zero: ViewRect { ViewRect(origin: .zero, size: .zero) }

    public var maxX: Double { origin.x + size.width }
    public var maxY: Double { origin.y + size.height }

    public func contains(_ point: ViewPoint) -> Bool {
        point.x >= origin.x && point.x < maxX && point.y >= origin.y && point.y < maxY
    }

    public func offsetBy(_ delta: ViewPoint) -> ViewRect { ViewRect(origin: origin + delta, size: size) }

    /// The pixels it touches, as GetControlBounds has them: past 32767 they
    /// wrap around.
    public var pixels: Rect {
        Rect(top: wrapped(origin.y.rounded(.towardZero)), left: wrapped(origin.x.rounded(.towardZero)),
             bottom: wrapped(maxY.rounded(.up)), right: wrapped(maxX.rounded(.up)))
    }

    /// Its origin and size each without their fractions, as the event for a
    /// view's new bounds has them.
    public var truncated: Rect {
        let top = origin.y.rounded(.towardZero), left = origin.x.rounded(.towardZero)
        return Rect(top: wrapped(top), left: wrapped(left), bottom: wrapped(top + size.height.rounded(.towardZero)),
                    right: wrapped(left + size.width.rounded(.towardZero)))
    }

    /// The pixels it touches, for drawing: none without a size or with a side
    /// that is no number, and no farther than QuickDraw's coordinates go.
    var area: Rect {
        guard size.width > 0, size.height > 0, !maxX.isNaN, !maxY.isNaN else { return .zero }
        return Rect(top: Int16(limiting: origin.y.rounded(.down)), left: Int16(limiting: origin.x.rounded(.down)),
                    bottom: Int16(limiting: maxY.rounded(.up)), right: Int16(limiting: maxX.rounded(.up)))
    }
}

extension Int16 {
    /// The nearest there is to a whole number of any size, which needn't fit
    /// an Int; 0 for what is no number.
    init(limiting value: Double) {
        self = value.isNaN ? 0 : Int16(Swift.max(-32768, Swift.min(32767, value)))
    }
}

private func wrapped(_ value: Double) -> Int16 {
    // Through Int64: an Int can have 32 bits.
    value.isFinite ? Int16(truncatingIfNeeded: Int64(max(-1e15, min(1e15, value)))) : 0
}
