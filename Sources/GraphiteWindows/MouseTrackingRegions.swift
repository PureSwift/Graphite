import GraphiteCore
import Graphite2D

/// What names a mouse tracking region: its creator's signature and a
/// number of the creator's own.
public struct MouseTrackingRegionID: Hashable, Sendable {
    public var signature: FourCharCode
    public var id: Int32

    public init(signature: FourCharCode, id: Int32) {
        self.signature = signature
        self.id = id
    }
}

/// An area of a window that tells when the mouse comes into it and when
/// it leaves.
public final class MouseTrackingRegion {
    /// The coordinates a region is given in, and with them what of the
    /// window always clips it.
    public enum Coordinates: Sendable {
        /// The window's own, from its content's corner; clipped to the
        /// content region.
        case local
        /// The screen's; clipped to the structure region.
        case global
    }

    public let id: MouseTrackingRegionID
    public let coordinates: Coordinates
    /// The area, in the region's coordinates.
    public var region: Region
    /// A further clip, in the same coordinates; none for the window's
    /// standard clipping alone.
    public var clip: Region?
    /// A region that isn't enabled tells nothing, and forgets the mouse:
    /// enabled again with the mouse inside, it tells of an entry.
    public var isEnabled = true {
        didSet { if !isEnabled { containsMouse = false } }
    }
    /// Whether the mouse was in the region when last looked for.
    public fileprivate(set) var containsMouse = false
    fileprivate var retainCount = 1

    public init(id: MouseTrackingRegionID, region: Region, clip: Region? = nil, coordinates: Coordinates = .local) {
        self.id = id
        self.region = region
        self.clip = clip
        self.coordinates = coordinates
    }

    /// The live part of the region on the screen: the region within its
    /// clip, and within the window's content or structure.
    public func active(contentOrigin: Point, content: Region, structure: Region) -> Region {
        let clipped = clip.map { region.intersection($0) } ?? region
        switch coordinates {
        case .local: return clipped.offsetBy(dh: contentOrigin.h, dv: contentOrigin.v).intersection(content)
        case .global: return clipped.intersection(structure)
        }
    }
}

/// The mouse coming into a tracking region, or leaving it.
public struct MouseTrackingCrossing {
    public let region: MouseTrackingRegion
    public let entered: Bool
}

/// The mouse tracking regions of one window.
public struct MouseTrackingRegionList {
    public private(set) var regions: [MouseTrackingRegion] = []

    public init() {}

    public func contains(_ region: MouseTrackingRegion) -> Bool { regions.contains { $0 === region } }

    /// Adds a region. Names are the creator's to keep apart: two regions
    /// of one name are two regions. A region the window has stays once.
    public mutating func add(_ region: MouseTrackingRegion) {
        guard !contains(region) else { return }
        regions.append(region)
    }

    /// The window's regions of a name, in the order they were added.
    public func regions(named id: MouseTrackingRegionID) -> [MouseTrackingRegion] { regions.filter { $0.id == id } }

    /// One more owner of a region.
    public func retain(_ region: MouseTrackingRegion) { region.retainCount += 1 }

    /// One owner fewer; the region its last owner lets go leaves the
    /// window. Answers whether it left.
    @discardableResult
    public mutating func release(_ region: MouseTrackingRegion) -> Bool {
        region.retainCount -= 1
        guard region.retainCount <= 0 else { return false }
        regions.removeAll { $0 === region }
        return true
    }

    private func named(_ signature: FourCharCode) -> [MouseTrackingRegion] { regions.filter { $0.id.signature == signature } }

    /// Sets the clip of every region of a signature; nil for the standard
    /// clipping alone.
    public func clip(signature: FourCharCode, to clip: Region?) {
        for region in named(signature) { region.clip = clip }
    }

    /// Moves every region of a signature, and sets their clip.
    public func move(signature: FourCharCode, dh: Int16, dv: Int16, clip: Region?) {
        for region in named(signature) {
            region.region = region.region.offsetBy(dh: dh, dv: dv)
            region.clip = clip
        }
    }

    /// Enables or disables every region of a signature.
    public func setEnabled(_ enabled: Bool, signature: FourCharCode) {
        for region in named(signature) { region.isEnabled = enabled }
    }

    /// Lets go of every region of a signature once; those with no other
    /// owner leave the window, and are answered.
    @discardableResult
    public mutating func release(signature: FourCharCode) -> [MouseTrackingRegion] {
        named(signature).filter { release($0) }
    }

    /// The mouse is at a point of the screen, over this window or not:
    /// the enabled regions it left, then those it came into, each in the
    /// order they were added. Over another window it is in none.
    public func mouseMoved(to point: Point, isOverWindow: Bool, contentOrigin: Point, content: Region,
                           structure: Region) -> [MouseTrackingCrossing] {
        var exits: [MouseTrackingCrossing] = [], entries: [MouseTrackingCrossing] = []
        for region in regions where region.isEnabled {
            let inside = isOverWindow
                && region.active(contentOrigin: contentOrigin, content: content, structure: structure).contains(point)
            guard inside != region.containsMouse else { continue }
            region.containsMouse = inside
            if inside {
                entries.append(MouseTrackingCrossing(region: region, entered: true))
            } else {
                exits.append(MouseTrackingCrossing(region: region, entered: false))
            }
        }
        return exits + entries
    }
}
