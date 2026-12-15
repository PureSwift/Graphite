// What OpenRgn, OpenPoly and OpenPicture have gathered for a port. A call's Graphite2D Port
// lasts no longer than the call, so what is being recorded is kept here, by the
// port's address, until CloseRgn or ClosePoly. The record's rgnSave and
// polySave are only marked, not NULL, while there is something; nothing here
// is read through them.

import CQuickDraw
import GraphiteCore
import Graphite2D

struct Recordings {

    var region: RegionRecording?

    /// The polygon so far, and the handle ClosePoly fills; nil once KillPoly
    /// has freed it.
    var polygon: (points: Graphite2D.Polygon, handle: PolyHandle?)?

    /// The picture ClosePicture finishes.
    var picture: PictureRecording?

    nonisolated(unsafe) private static var open: [UnsafeMutableRawPointer: Recordings] = [:]

    /// What rgnSave and polySave point to while recording: a handle to
    /// nothing, never freed.
    nonisolated(unsafe) private static let mark: UnsafeMutablePointer<UnsafeMutablePointer<CChar>?> = {
        let master = UnsafeMutablePointer<UnsafeMutablePointer<CChar>?>.allocate(capacity: 1)
        master.initialize(to: nil)
        return master
    }()

    static subscript(port: GrafPtr) -> Recordings {
        get { open[UnsafeMutableRawPointer(port)] ?? Recordings() }
        set {
            let key = UnsafeMutableRawPointer(port)
            open[key] = newValue.region == nil && newValue.polygon == nil && newValue.picture == nil ? nil : newValue
            PortRef(port).picSave = newValue.picture == nil ? nil : mark
            PortRef(port).rgnSave = newValue.region == nil ? nil : mark
            PortRef(port).polySave = newValue.polygon == nil ? nil : mark
        }
    }

    /// Drops a port's recordings, for InitPort and ClosePort.
    static func forget(_ port: GrafPtr) {
        open[UnsafeMutableRawPointer(port)] = nil
        PortExtras.forget(port)
    }

    /// Recordings a program has taken out of a port, by the handle it was
    /// given for each.
    nonisolated(unsafe) private static var taken: [CHandle: Recordings] = [:]

    /// SwapPortRegionSaveHandle and the rest: takes one of the port's
    /// recordings out of it, for a handle that stands for it, and puts in the
    /// one another such handle stands for. NULL is no recording.
    static func swap<T>(_ recording: WritableKeyPath<Recordings, T?>, of port: GrafPtr, for handle: CHandle?) -> CHandle? {
        var current = Recordings[port]
        var result: CHandle?
        if let value = current[keyPath: recording] {
            let stand = CHandle.allocate(capacity: 1)
            stand.initialize(to: nil)
            taken[stand, default: Recordings()][keyPath: recording] = value
            result = stand
        }
        current[keyPath: recording] = nil
        // Only a handle made here, and for this kind of recording.
        if let handle, let value = taken[handle]?[keyPath: recording] {
            current[keyPath: recording] = value
            taken[handle] = nil
            handle.deallocate()
        }
        Recordings[port] = current
        return result
    }

    /// Stops ClosePoly from filling a handle that is being freed.
    static func forget(_ handle: PolyHandle) {
        for (key, recordings) in open where recordings.polygon?.handle == handle {
            open[key]?.polygon?.handle = nil
        }
    }
}
