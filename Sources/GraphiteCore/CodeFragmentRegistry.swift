/// Symbol metadata supplied by a fragment loader. Addresses are opaque to CFM.
public struct FragmentSymbol<Address: Hashable & Sendable>: Hashable, Sendable {
    public enum Kind: UInt8, Sendable {
        case code = 0, data = 1, transitionVector = 2, toc = 3, glue = 4
    }

    public let name: PascalString
    public let address: Address
    public let kind: Kind

    public init(name: PascalString, address: Address, kind: Kind) {
        self.name = name
        self.address = address
        self.kind = kind
    }
}

/// CFM bookkeeping for fragments whose sections have been prepared by a host.
/// PEF loading, relocation, and execution remain the host's responsibility.
public struct CodeFragmentRegistry<Address: Hashable & Sendable>: Sendable {
    public struct ConnectionID: Hashable, Sendable {
        public let rawValue: UInt64
        public init(rawValue: UInt64) { self.rawValue = rawValue }
    }

    /// An identity assigned by the host to a loadable library, not an address.
    public struct LibraryIdentity: Hashable, Sendable {
        public let rawValue: UInt64
        public init(rawValue: UInt64) { self.rawValue = rawValue }
    }

    public struct PreparationID: Hashable, Sendable {
        public let rawValue: UInt64
        public init(rawValue: UInt64) { self.rawValue = rawValue }
    }

    public struct AvailableLibrary: Hashable, Sendable {
        public let identity: LibraryIdentity
        public let name: PascalString
        public let architecture: FourCharCode

        public init(identity: LibraryIdentity, name: PascalString, architecture: FourCharCode) {
            self.identity = identity
            self.name = name
            self.architecture = architecture
        }
    }

    /// A strong import the host could not resolve. CFM fails a load with a
    /// missing library differently from a missing symbol in a present library.
    public enum UnresolvedImport: Sendable {
        case library
        case symbol
    }

    public struct PreparedFragment: Sendable {
        public let libraryName: PascalString
        public let architecture: FourCharCode
        public let main: Address?
        public let initializer: Address?
        public let terminator: Address?
        public let exports: [FragmentSymbol<Address>]
        /// The first strong import that could not be resolved, if any. Weak
        /// imports that are missing do not belong here.
        public let unresolvedStrongImport: UnresolvedImport?
        /// Already initialized connections required by this fragment.
        public let dependencies: [ConnectionID]

        public init(libraryName: PascalString, architecture: FourCharCode, main: Address? = nil,
                    initializer: Address? = nil, terminator: Address? = nil,
                    exports: [FragmentSymbol<Address>], unresolvedStrongImport: UnresolvedImport? = nil,
                    dependencies: [ConnectionID] = []) {
            self.libraryName = libraryName
            self.architecture = architecture
            self.main = main
            self.initializer = initializer
            self.terminator = terminator
            self.exports = exports
            self.unresolvedStrongImport = unresolvedStrongImport
            self.dependencies = dependencies
        }
    }

    public enum ExecutionRequest: Sendable {
        case initialize(ConnectionID, Address)
        case terminate(ConnectionID, Address)
    }

    public enum Registration: Sendable {
        case ready(ConnectionID)
        case execute(ExecutionRequest)
    }

    public enum Visibility: Sendable {
        case shared
        case privateCopy
    }

    public enum LibraryRequest: Sendable {
        case connected(ConnectionID, Address?)
        /// The host must prepare a new instance and register it as private.
        case preparePrivateCopy(PreparationID, ConnectionID)
        /// The host must load and prepare the candidate before it can succeed.
        case prepareLibrary(PreparationID, AvailableLibrary, Visibility)
    }

    private enum State: Sendable { case initializing, ready, terminationQueued, terminating }
    private struct Connection: Sendable {
        let fragment: PreparedFragment
        let visibility: Visibility
        /// For a private copy made while the name was loaded, the shared
        /// connection it was made under. A flag-1 load can return the copy
        /// only while that connection is open.
        let original: ConnectionID?
        var state: State
        var references: Int
        var externalReferences: Int
    }
    private struct PendingPreparation: Sendable {
        let name: PascalString
        let architecture: FourCharCode
        let visibility: Visibility
        let source: ConnectionID?
        let original: ConnectionID?
    }

    private var connections: [ConnectionID: Connection] = [:]
    private var availableLibraries: [AvailableLibrary] = []
    private var nextID: UInt64 = 1
    private var preparations: [PreparationID: PendingPreparation] = [:]
    private var nextPreparationID: UInt64 = 1
    private var terminationRequests: [ExecutionRequest] = []
    private var releasedConnections: [ConnectionID] = []
    public init() {}

    /// Registers a host-provided loadable candidate without claiming that it
    /// has been loaded, resolved, or initialized.
    public mutating func registerAvailable(_ library: AvailableLibrary) throws(MacError) {
        guard !library.name.isEmpty, library.name.count <= 63 else { throw .parameter }
        guard !availableLibraries.contains(where: {
            $0.identity == library.identity || ($0.name.bytes == library.name.bytes &&
                                                $0.architecture == library.architecture)
        }) else { throw MacError(-2805) }
        availableLibraries.append(library)
    }

    public mutating func unregisterAvailable(_ identity: LibraryIdentity) throws(MacError) {
        guard let index = availableLibraries.firstIndex(where: { $0.identity == identity })
        else { throw MacError(-2804) }
        availableLibraries.remove(at: index)
    }

    /// Registers a prepared shared-library connection. Initialization is not
    /// committed until `completeInitialization` reports successful execution.
    /// A private copy registered here is never returned by a flag-1 load; one
    /// prepared from an existing connection by `getSharedLibrary` can be.
    public mutating func register(_ fragment: PreparedFragment,
                                  visibility: Visibility = .shared) throws(MacError) -> Registration {
        try register(fragment, visibility: visibility, original: nil)
    }

    private mutating func register(_ fragment: PreparedFragment, visibility: Visibility,
                                   original: ConnectionID?) throws(MacError) -> Registration {
        guard !fragment.libraryName.isEmpty, fragment.libraryName.count <= 63 else { throw .parameter }
        if let unresolved = fragment.unresolvedStrongImport {
            // Mac OS X 10.5 CarbonCore: -2804 for a missing library, -2807 for a
            // missing symbol in a present library.
            switch unresolved {
            case .library: throw MacError(-2804)
            case .symbol: throw MacError(-2807)
            }
        }
        guard Set(fragment.dependencies).count == fragment.dependencies.count else { throw .parameter }
        for dependency in fragment.dependencies {
            let connection = try readyConnection(dependency)
            guard connection.references < Int.max else { throw MacError(-2809) }
        }
        if case .shared = visibility {
            guard !connections.values.contains(where: {
                if case .privateCopy = $0.visibility { return false }
                return $0.fragment.libraryName.bytes == fragment.libraryName.bytes &&
                    $0.fragment.architecture == fragment.architecture
            }) else { throw MacError(-2805) }
        }
        guard nextID != 0 else { throw MacError(-2811) }
        let id = ConnectionID(rawValue: nextID)
        nextID &+= 1
        let state: State = fragment.initializer == nil ? .ready : .initializing
        connections[id] = Connection(fragment: fragment, visibility: visibility,
                                     original: original, state: state,
                                     references: 1, externalReferences: 1)
        for dependency in fragment.dependencies {
            connections[dependency]?.references += 1
        }
        if let initializer = fragment.initializer { return .execute(.initialize(id, initializer)) }
        return .ready(id)
    }

    public mutating func completeInitialization(_ id: ConnectionID, result: Int16) throws(MacError) {
        guard var connection = connections[id] else { throw MacError(-2801) }
        guard case .initializing = connection.state else { throw MacError(-2812) }
        guard result == 0 else {
            connections.removeValue(forKey: id)
            releasedConnections.append(id)
            releaseDependencies(connection.fragment.dependencies)
            throw MacError(-2821)
        }
        connection.state = .ready
        connections[id] = connection
    }

    /// Finds a registered, initialized library. `retain` models an owning
    /// reference; a non-owning find does not extend its lifetime.
    ///
    /// Mac OS X 10.5 CarbonCore returns the most recently loaded connection for
    /// the name, including a private copy made while the name was already
    /// loaded (loads 1, 5, 1 yield c0, c1, c1). A private copy loaded first is
    /// not returned (5, 1 yields c0, c1), and neither is a copy whose shared
    /// original has closed.
    public mutating func sharedLibrary(name: PascalString, architecture: FourCharCode,
                                       retain: Bool) throws(MacError) -> (ConnectionID, Address?) {
        guard let entry = connections.filter({
            isDiscoverable($0.value) && $0.value.fragment.libraryName.bytes == name.bytes &&
                $0.value.fragment.architecture == architecture
        }).max(by: { $0.key.rawValue < $1.key.rawValue }),
              case .ready = entry.value.state else { throw MacError(-2804) }
        if retain {
            guard entry.value.references < Int.max else { throw MacError(-2809) }
            connections[entry.key]?.references += 1
            connections[entry.key]?.externalReferences += 1
        }
        return (entry.key, entry.value.fragment.main)
    }

    /// GetSharedLibrary's Mac OS X PowerPC surface for registered libraries.
    /// A private copy request is not a connection until the host prepares and
    /// registers the distinct instance, including its own writable sections.
    public mutating func getSharedLibrary(name: PascalString, architecture: FourCharCode,
                                         loadFlags: UInt32) throws(MacError) -> LibraryRequest {
        guard architecture == "pwpc" else { throw .parameter }
        switch loadFlags {
        case 1:
            do {
                let (id, main) = try sharedLibrary(name: name, architecture: architecture, retain: true)
                return .connected(id, main)
            } catch {
                guard error.code == -2804 else { throw error }
            }
            try checkNoPendingSharedConnection(name: name, architecture: architecture)
            guard let candidate = availableLibraries.first(where: {
                $0.name.bytes == name.bytes && $0.architecture == architecture
            }) else { throw MacError(-2804) }
            let ticket = try beginPreparation(name: name, architecture: architecture, visibility: .shared)
            return .prepareLibrary(ticket, candidate, .shared)
        case 5:
            do {
                let (id, _) = try sharedLibrary(name: name, architecture: architecture, retain: false)
                let original = connections.first(where: {
                    $0.value.visibility == .shared && $0.value.fragment.libraryName.bytes == name.bytes &&
                        $0.value.fragment.architecture == architecture
                })?.key
                let ticket = try beginPreparation(name: name, architecture: architecture,
                                                  visibility: .privateCopy, source: id, original: original)
                return .preparePrivateCopy(ticket, id)
            } catch {
                guard error.code == -2804 else { throw error }
            }
            guard let candidate = availableLibraries.first(where: {
                $0.name.bytes == name.bytes && $0.architecture == architecture
            }) else { throw MacError(-2804) }
            let ticket = try beginPreparation(name: name, architecture: architecture, visibility: .privateCopy)
            return .prepareLibrary(ticket, candidate, .privateCopy)
        default:
            throw .parameter
        }
    }

    /// Completes a host preparation exactly once. Failed validation leaves the
    /// request pending so the host can correct it or explicitly cancel it.
    public mutating func completePreparation(_ id: PreparationID,
                                             fragment: PreparedFragment) throws(MacError) -> Registration {
        guard let pending = preparations[id] else { throw .parameter }
        guard fragment.libraryName.bytes == pending.name.bytes,
              fragment.architecture == pending.architecture else { throw .parameter }
        if let source = pending.source { _ = try readyConnection(source) }
        let registration = try register(fragment, visibility: pending.visibility, original: pending.original)
        preparations.removeValue(forKey: id)
        return registration
    }

    /// Abandons a preparation after a loader error or cancellation.
    public mutating func cancelPreparation(_ id: PreparationID) throws(MacError) {
        guard preparations.removeValue(forKey: id) != nil else { throw .parameter }
    }

    public func countSymbols(_ id: ConnectionID) throws(MacError) -> Int {
        try readyConnection(id).fragment.exports.count
    }

    /// Mac OS X 10.5 CarbonCore uses zero-based indices for GetIndSymbol.
    public func symbol(_ id: ConnectionID, index: Int) throws(MacError) -> FragmentSymbol<Address> {
        let exports = try readyConnection(id).fragment.exports
        guard exports.indices.contains(index) else { throw MacError(-2802) }
        return exports[index]
    }

    public func findSymbol(_ id: ConnectionID, name: PascalString) throws(MacError) -> FragmentSymbol<Address> {
        guard let symbol = try readyConnection(id).fragment.exports.first(where: { $0.name.bytes == name.bytes })
        else { throw MacError(-2802) }
        return symbol
    }

    /// Releases an owning reference. Termination requests produced by this or
    /// another completed termination can be retrieved with `nextTermination`.
    public mutating func close(_ id: ConnectionID) throws(MacError) -> ExecutionRequest? {
        let connection = try readyConnection(id)
        guard connection.externalReferences > 0 else { throw MacError(-2801) }
        connections[id]?.externalReferences -= 1
        releaseDependencies([id])
        return nextTermination()
    }

    public mutating func completeTermination(_ id: ConnectionID) throws(MacError) {
        guard let connection = connections[id] else { throw MacError(-2801) }
        guard case .terminating = connection.state else { throw MacError(-2812) }
        connections.removeValue(forKey: id)
        releasedConnections.append(id)
        releaseDependencies(connection.fragment.dependencies)
    }

    /// Returns the next guest termination request, if any. Complete each
    /// request before releasing the resources belonging to its connection.
    public mutating func nextTermination() -> ExecutionRequest? {
        guard !terminationRequests.isEmpty else { return nil }
        let request = terminationRequests.removeFirst()
        if case .terminate(let id, _) = request {
            connections[id]?.state = .terminating
        }
        return request
    }

    /// Returns a connection whose guest resources the host can release.
    /// A connection with a terminator is reported only after that request is
    /// completed. A failed initializer is reported without a terminator call.
    public mutating func nextReleasedConnection() -> ConnectionID? {
        guard !releasedConnections.isEmpty else { return nil }
        return releasedConnections.removeFirst()
    }

    private mutating func releaseDependencies(_ dependencies: [ConnectionID]) {
        var work = dependencies
        while let id = work.popLast() {
            // These references were validated and retained at registration.
            guard var connection = connections[id], case .ready = connection.state else { continue }
            connection.references -= 1
            if connection.references > 0 {
                connections[id] = connection
            } else if let terminator = connection.fragment.terminator {
                connection.state = .terminationQueued
                connections[id] = connection
                terminationRequests.append(.terminate(id, terminator))
            } else {
                connections.removeValue(forKey: id)
                releasedConnections.append(id)
                work.append(contentsOf: connection.fragment.dependencies)
            }
        }
    }

    private func isDiscoverable(_ connection: Connection) -> Bool {
        if case .shared = connection.visibility { return true }
        guard let original = connection.original, let shared = connections[original],
              case .ready = shared.state else { return false }
        return true
    }

    private func readyConnection(_ id: ConnectionID) throws(MacError) -> Connection {
        guard let connection = connections[id], case .ready = connection.state else { throw MacError(-2801) }
        return connection
    }

    private func checkNoPendingSharedConnection(name: PascalString, architecture: FourCharCode) throws(MacError) {
        if connections.values.contains(where: {
            if case .privateCopy = $0.visibility { return false }
            return $0.fragment.libraryName.bytes == name.bytes && $0.fragment.architecture == architecture
        }) { throw MacError(-2812) }
        if preparations.values.contains(where: {
            if case .privateCopy = $0.visibility { return false }
            return $0.name.bytes == name.bytes && $0.architecture == architecture
        }) { throw MacError(-2812) }
    }

    private mutating func beginPreparation(name: PascalString, architecture: FourCharCode,
                                           visibility: Visibility, source: ConnectionID? = nil,
                                           original: ConnectionID? = nil) throws(MacError) -> PreparationID {
        guard nextPreparationID != 0 else { throw MacError(-2809) }
        let id = PreparationID(rawValue: nextPreparationID)
        nextPreparationID &+= 1
        preparations[id] = PendingPreparation(name: name, architecture: architecture,
                                              visibility: visibility, source: source, original: original)
        return id
    }
}
