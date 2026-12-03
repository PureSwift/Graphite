// The Color Picker's other ways of naming a color, and its conversions to and
// from RGB. Each part is a SmallFract, a fraction of 0x10000 kept in 16 bits.
// The rounding is what Mac OS 9.2.2 gave
// (ReferenceTests/Retro68/Utilities-macos-9.2.2-ppc.txt).

/// Cyan, magenta and yellow.
public struct CMYColor: Hashable, Sendable {
    public var cyan: UInt16
    public var magenta: UInt16
    public var yellow: UInt16

    public init(cyan: UInt16, magenta: UInt16, yellow: UInt16) {
        (self.cyan, self.magenta, self.yellow) = (cyan, magenta, yellow)
    }
}

/// Hue, as a fraction of the circle from red, saturation and value.
public struct HSVColor: Hashable, Sendable {
    public var hue: UInt16
    public var saturation: UInt16
    public var value: UInt16

    public init(hue: UInt16, saturation: UInt16, value: UInt16) {
        (self.hue, self.saturation, self.value) = (hue, saturation, value)
    }
}

/// Hue, as a fraction of the circle from red, saturation and lightness.
public struct HSLColor: Hashable, Sendable {
    public var hue: UInt16
    public var saturation: UInt16
    public var lightness: UInt16

    public init(hue: UInt16, saturation: UInt16, lightness: UInt16) {
        (self.hue, self.saturation, self.lightness) = (hue, saturation, lightness)
    }
}

/// Fix2SmallFract: one and above is the largest fraction; a negative number
/// keeps its low 16 bits.
public func smallFract(fixed: Int32) -> UInt16 {
    fixed >= 0x10000 ? .max : UInt16(truncatingIfNeeded: fixed)
}

private let one = 0x10000

// Two fractions' product, or one shifted up to be divided, needs more than the
// 32 bits an Int has on some machines.

/// A product of fractions, to the nearest.
private func times(_ a: Int, _ b: Int) -> Int { Int((Int64(a) * Int64(b) + 0x8000) >> 16) }

/// A quotient as a fraction, to the nearest.
private func over(_ a: Int, _ b: Int) -> Int { Int(((Int64(a) << 16) + Int64(b / 2)) / Int64(b)) }

private func clamped(_ value: Int) -> UInt16 { UInt16(max(0, min(value, 0xFFFF))) }

extension RGBColor {

    private var largest: Int { Int(max(red, green, blue)) }
    private var smallest: Int { Int(min(red, green, blue)) }

    private var hue: UInt16 {
        let delta = largest - smallest
        if delta == 0 { return 0 }
        let (sixth, difference) = largest == Int(red) ? (0, Int(green) - Int(blue))
            : largest == Int(green) ? (2, Int(blue) - Int(red)) : (4, Int(red) - Int(green))
        // Down to a fraction of a sixth, then toward zero to one of the circle.
        let part = Int64(difference) << 16, whole = Int64(delta)
        let floored = Int(part >= 0 ? part / whole : -((-part + whole - 1) / whole))
        return UInt16(truncatingIfNeeded: (sixth * one + floored) / 6)
    }

    public var cmy: CMYColor { CMYColor(cyan: ~red, magenta: ~green, yellow: ~blue) }

    public init(_ color: CMYColor) {
        self.init(red: ~color.cyan, green: ~color.magenta, blue: ~color.yellow)
    }

    public var hsv: HSVColor {
        let saturation = largest == 0 ? 0 : over(largest - smallest, largest)
        return HSVColor(hue: hue, saturation: clamped(saturation), value: UInt16(largest))
    }

    public init(_ color: HSVColor) {
        let value = Int(color.value), turn = Int(color.hue) * 6, part = turn & 0xFFFF
        let low = value - times(value, Int(color.saturation))
        let falling = value - times(value - low, part), rising = low + times(value - low, part)
        let channels = switch turn >> 16 {
        case 0: (value, rising, low)
        case 1: (falling, value, low)
        case 2: (low, value, rising)
        case 3: (low, falling, value)
        case 4: (rising, low, value)
        default: (value, low, falling)
        }
        self.init(red: clamped(channels.0), green: clamped(channels.1), blue: clamped(channels.2))
    }

    public var hsl: HSLColor {
        let sum = largest + smallest, delta = largest - smallest
        let saturation = delta == 0 ? 0 : over(delta, sum <= 0xFFFF ? sum : 2 * one - sum)
        return HSLColor(hue: hue, saturation: clamped(saturation), lightness: UInt16(sum / 2))
    }

    public init(_ color: HSLColor) {
        let lightness = Int(color.lightness), saturation = Int(color.saturation)
        let high = lightness < 0x8000 ? times(lightness, one + saturation)
            : lightness + saturation - times(lightness, saturation)
        let low = 2 * lightness - high
        func channel(_ hue: Int) -> UInt16 {
            let turn = (hue & 0xFFFF) * 6, part = turn & 0xFFFF
            return switch turn >> 16 {
            case 0: clamped(low + times(high - low, part))
            case 1, 2: clamped(high)
            case 3: clamped(low + times(high - low, one - part))
            default: clamped(low)
            }
        }
        let hue = Int(color.hue), third = 0x5555
        self.init(red: channel(hue + third), green: channel(hue), blue: channel(hue - third))
    }
}
