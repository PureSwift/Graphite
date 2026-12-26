import GraphiteCore

/// Where ports sit on the screen. A port drawn on the screen itself has
/// that in its pixels' bounds; one over a buffer of its own, as a window's
/// is, has bounds that only say where the buffer starts. Whoever places
/// such ports answers for them here, and LocalToGlobal and GlobalToLocal
/// add it.
public enum PortOrigins {

    /// The global point where the pixels of the port at an address start,
    /// or nil for a port that isn't placed. It is asked at each conversion,
    /// so a port that moves needs no report.
    nonisolated(unsafe) public static var provider: ((UInt) -> Point?)?

    /// What to add to a point in a port's coordinates to have a global one.
    public static func offset(ofPortAt address: UInt, pixelBounds: Rect) -> Point {
        (provider?(address) ?? Point(v: 0, h: 0)) - pixelBounds.topLeft
    }
}
