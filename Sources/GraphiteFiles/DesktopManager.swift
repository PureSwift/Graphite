// The Desktop Manager's calls that find a volume's desktop database,
// PBDTGetPath and the lookups made through the reference number it gives
// (ReferenceTests/Retro68/DesktopManager-macos-9.2.2-ppc.txt). A volume has
// one reference number, positive and the same each time it is asked for; each
// volume has its own. A volume that is not mounted is nsvErr and leaves the
// caller's reference number as it was. Graphite's volumes keep no desktop
// database, so every lookup through a reference number (an application, an
// icon, a comment) finds nothing: afpItemNotFound, -5012, with nothing
// written; a number that is no database's is rfNumErr (-51).

import GraphiteCore

public extension MacError {

    /// afpItemNotFound: the desktop database has no such application, icon or comment.
    static var desktopItemNotFound: MacError { MacError(-5012) }
}

public final class DesktopManager {

    /// A finished PBDTGetPath.
    public struct PathOutcome: Hashable, Sendable {
        public var result: MacError
        /// ioDTRefNum, for the host to write when the call succeeded.
        public var referenceNumber: Int16?
    }

    private let files: FileSystem
    private var references: [Int16: Int16] = [:]

    public init(files: FileSystem) {
        self.files = files
    }

    /// PBDTGetPath for a volume number (0 is the default volume). The name at
    /// ioNamePtr is not used.
    public func path(volume: Int16) -> PathOutcome {
        guard volume == 0 || files.mountedVolumes.contains(volume) else {
            return PathOutcome(result: .noSuchVolume, referenceNumber: nil)
        }
        let reference = volume == 0 ? files.defaultVolume : volume
        if let number = references[reference] { return PathOutcome(result: .success, referenceNumber: number) }
        let number = Int16(references.count + 1)
        references[reference] = number
        return PathOutcome(result: .success, referenceNumber: number)
    }

    /// PBDTGetAPPL, PBDTGetIcon, PBDTGetIconInfo and PBDTGetComment: what they
    /// answer for a database with nothing in it.
    public func lookup(referenceNumber: Int16) -> MacError {
        references.values.contains(referenceNumber) ? .desktopItemNotFound : .referenceNumber
    }
}
