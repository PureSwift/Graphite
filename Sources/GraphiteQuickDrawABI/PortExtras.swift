// What a port has that its record has no field for, kept by its address until
// the port is initialized again, closed or disposed of.

import CQuickDraw
import GraphiteCore

struct PortExtras {

    /// QDSetPatternOrigin's.
    var patternOrigin = GraphiteCore.Point(v: 0, h: 0)

    /// QDSwapPortTextFlags's; nil for the global ones.
    var textFlags: UInt32?

    /// SetPortCustomXFerProc's.
    var transfer: (proc: CustomXFerProcPtr?, flags: UInt32, refCon: UInt32) = (nil, 0, 0)

    nonisolated(unsafe) private static var all: [UnsafeMutableRawPointer: PortExtras] = [:]

    static subscript(port: GrafPtr) -> PortExtras {
        get { all.isEmpty ? PortExtras() : all[UnsafeMutableRawPointer(port)] ?? PortExtras() }
        set { all[UnsafeMutableRawPointer(port)] = newValue }
    }

    static func forget(_ port: GrafPtr) {
        all[UnsafeMutableRawPointer(port)] = nil
    }
}
