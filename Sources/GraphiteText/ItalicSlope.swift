// The C library's tangent, kept apart from the files that use QuickDraw's
// Point and Rect, which Darwin's MacTypes names too.

#if canImport(Glibc)
import Glibc
#elseif canImport(Musl)
import Musl
#elseif canImport(Darwin)
import Darwin
#endif

/// How far right a font's carets lean for each pixel up, from its italic
/// angle in degrees (negative leans right).
func italicSlope(degrees: Double) -> Double {
    degrees == 0 ? 0 : -tan(degrees * .pi / 180)
}
