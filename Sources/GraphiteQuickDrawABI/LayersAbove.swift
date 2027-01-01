// What the layers over QuickDraw ask of it in Swift: drawing it has no C
// call for, in the port a program made current, and a region of theirs in a
// region handle of the program's.

import CQuickDraw
import GraphiteCore
import Graphite2D

public enum QuickDrawPorts {

    /// Composites an icon's plot into the current port, as the Icon
    /// Utilities plot one. False, with nothing drawn, if there is no current
    /// port.
    @discardableResult
    public static func draw(_ plot: IconPlot) -> Bool {
        guard currentPort() != nil else { return false }
        drawing { $0.draw(plot) }
        return true
    }

    /// Makes a region handle's region the one given. The handle is a
    /// RgnHandle of NewRgn's.
    public static func setRegion(_ handle: UnsafeMutableRawPointer, to region: Graphite2D.Region) {
        RegionStorage.store(region, in: handle.assumingMemoryBound(to: UnsafeMutablePointer<CQuickDraw.Region>?.self))
    }
}
