// PtToAngle, SlopeFromAngle and AngleFromSlope: the angle of a point seen from a
// rectangle's center, by way of the slopes QuickDraw keeps for whole degrees. The slopes and the rounding are
// what Mac OS 9.2.2 gave (ReferenceTests/Retro68/Utilities-macos-9.2.2-ppc.txt).

import GraphiteCore

/// SlopeFromAngle's magnitudes for 0 to 89 degrees, in 16.16 fixed point; the
/// larger angles are not quite the tangents.
private let slopes: [Int] = [
        0, 1144, 2289, 3435, 4583, 5734, 6888, 8047,
        9210, 10380, 11556, 12739, 13930, 15130, 16340, 17560,
        18792, 20036, 21294, 22566, 23853, 25157, 26478, 27818,
        29179, 30560, 31964, 33392, 34846, 36327, 37837, 39378,
        40951, 42560, 44205, 45889, 47615, 49385, 51202, 53070,
        54991, 56970, 59009, 61113, 63287, 65536, 67865, 70279,
        72785, 75391, 78103, 80930, 83882, 86969, 90203, 93595,
        97161, 100917, 104879, 109070, 113512, 118230, 123255, 128622,
        134369, 140542, 147196, 154393, 162207, 170727, 180059, 190330,
        201699, 214358, 228551, 244584, 262850, 283867, 308322, 337153,
        371673, 413777, 466312, 533747, 623533, 749079, 937205, 1250493,
        1876695, 3754544,
]

/// AngleFromSlope stays with a degree until the slope is this much past its.
private let margin = 501

/// SlopeFromAngle: the slope QuickDraw keeps for a whole angle, in 16.16 fixed
/// point. Angles from 1 to 89 give the negative of the table's slope, 90 gives
/// the largest, and 91 to 180 give the slope of the supplementary angle. Only 0
/// through 180 were captured; others give 0.
public func slope(fromAngle angle: Int16) -> Int32 {
    switch angle {
    case 0: return 0
    case 1..<90: return -Int32(slopes[Int(angle)])
    case 90: return .max
    case 91...180: return Int32(slopes[180 - Int(angle)])
    default: return 0
    }
}

/// AngleFromSlope: the whole angle, 0 through 180, whose slope is nearest. A
/// negative slope gives 0 to 90, a positive one or zero gives 90 to 180.
public func angle(fromSlope slope: Int32) -> Int16 {
    let degrees = degrees(forMagnitude: abs(Int64(slope)))
    return Int16(slope < 0 ? degrees : 180 - degrees)
}

private func degrees(forMagnitude slope: Int64) -> Int {
    slopes.firstIndex { slope < Int64($0 + margin) } ?? 90
}

extension Rect {

    /// PtToAngle: degrees clockwise from twelve o'clock, scaled so that 45
    /// degrees passes through the rectangle's corner.
    public func angle(to point: Point) -> Int16 {
        let dv = Int(point.v) - (Int(top) + Int(bottom)) >> 1
        let dh = Int(point.h) - (Int(left) + Int(right)) >> 1
        if dh == 0 { return dv > 0 ? 180 : 0 }

        let height = Int(bottom) - Int(top), width = Int(right) - Int(left)
        // The angle as if the point were right of the center.
        let half: Int
        if width == 0 {
            half = 90
        } else if height == 0 {
            half = 180
        } else if dv == 0 {
            half = 90
        } else {
            // Either product, and the shifted one, can pass 32 bits.
            let across = Int64(dh) * Int64(height), down = Int64(dv) * Int64(width)
            let slope = min((abs(across) << 16) / abs(down), Int64(Int32.max))
            let degrees = degrees(forMagnitude: slope)
            half = (across < 0) != (down < 0) ? degrees : 180 - degrees
        }
        return Int16(dh < 0 ? (half + 180) % 360 : half)
    }
}
