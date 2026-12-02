// The Notification Manager's queue of requests, as NMInstall and NMRemove
// keep it on Mac OS 9.2.2 (ReferenceTests/Retro68/
// NotificationManager-macos-9.2.2-ppc.txt). A request is an NMRec in the
// program's own memory, linked through its qLink field, so every call says
// which fields of which records the host is to write; presenting a request
// (the alert, the mark in the menu bar, the response procedure) is the host's.

/// The queue of notification requests.
public struct NotificationManager: Sendable {

    /// nmType: the qType of a notification request.
    public static var requestType: Int16 { 8 }

    /// What a successful NMInstall did to the guest's records.
    public struct Installation: Hashable, Sendable {
        /// The value for the installed record's nmReserved field.
        public var reserved: Int16
        /// qLink writes, in order: record address and the value of its qLink.
        public var links: [(address: UInt32, link: UInt32)]

        public static func == (lhs: Installation, rhs: Installation) -> Bool {
            lhs.reserved == rhs.reserved && lhs.links.elementsEqual(rhs.links) { $0 == $1 }
        }

        public func hash(into hasher: inout Hasher) {
            hasher.combine(reserved)
            for link in links { hasher.combine(link.address); hasher.combine(link.link) }
        }
    }

    /// The requests, the first installed first, by the guest address of their records.
    public private(set) var requests: [UInt32] = []

    /// What nmReserved is set to: Mac OS 9.2.2 set 550 for every request the capture installed.
    public var reserved: Int16

    public init(reserved: Int16 = 550) {
        self.reserved = reserved
    }

    /// NMInstall: the record joins the end of the queue. nmTypErr for a
    /// qType other than nmType, with the record left as it was. A record
    /// already queued isn't an error and isn't queued twice; as measured for
    /// one alone in the queue, its qLink then points at itself.
    public mutating func install(at address: UInt32, type: Int16) throws(MacError) -> Installation {
        guard type == Self.requestType else { throw .notificationType }
        // The new end's link is cleared, then the old end's points to it.
        var links: [(address: UInt32, link: UInt32)] = [(address, 0)]
        if let last = requests.last { links.append((last, address)) }
        if !requests.contains(address) { requests.append(address) }
        return Installation(reserved: reserved, links: links)
    }

    /// NMRemove: the record leaves the queue, the one before it linking to the
    /// one after. nmTypErr for another qType, qErr (-1) for a record that
    /// isn't queued. The removed record's own qLink is left as it was.
    public mutating func remove(at address: UInt32, type: Int16) throws(MacError) -> [(address: UInt32, link: UInt32)] {
        guard type == Self.requestType else { throw .notificationType }
        guard let index = requests.firstIndex(of: address) else { throw .queue }
        requests.remove(at: index)
        guard index > 0 else { return [] }
        return [(requests[index - 1], index < requests.count ? requests[index] : 0)]
    }
}
