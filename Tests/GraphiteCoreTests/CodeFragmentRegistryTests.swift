import Testing
import GraphiteCore

@Suite struct CodeFragmentRegistryTests {
    typealias Registry = CodeFragmentRegistry<UInt32>

    @Test func symbolsAndLifetime() throws {
        var registry = Registry()
        let fragment = Registry.PreparedFragment(libraryName: "Example", architecture: "pwpc", main: 42,
            terminator: 99, exports: [
                FragmentSymbol(name: "First", address: 1, kind: .data),
                FragmentSymbol(name: "Second", address: 2, kind: .transitionVector)
            ])
        guard case .ready(let id) = try registry.register(fragment) else {
            Issue.record("Expected ready connection")
            return
        }
        #expect(try registry.countSymbols(id) == 2)
        #expect(try registry.symbol(id, index: 0).address == 1)
        #expect(try registry.symbol(id, index: 1).kind == .transitionVector)
        #expect(throws: MacError(-2802)) { try registry.symbol(id, index: 2) }
        #expect(throws: MacError(-2802)) { try registry.findSymbol(id, name: "first") }
        #expect(try registry.findSymbol(id, name: "First").address == 1)
        #expect(throws: MacError(-50)) {
            try registry.getSharedLibrary(name: "Example", architecture: "pwpc", loadFlags: 2)
        }
        #expect(throws: MacError(-50)) {
            try registry.getSharedLibrary(name: "Example", architecture: "m68k", loadFlags: 1)
        }
        guard case .preparePrivateCopy(let ticket, let source) = try registry.getSharedLibrary(
            name: "Example", architecture: "pwpc", loadFlags: 5) else {
            Issue.record("Expected a private preparation request")
            return
        }
        #expect(source == id)
        try registry.cancelPreparation(ticket)
        let (found, main) = try registry.sharedLibrary(name: "Example", architecture: "pwpc", retain: true)
        #expect(found == id && main == 42)
        #expect(try registry.close(id) == nil)
        guard case .terminate(let terminating, let target) = try registry.close(id) else {
            Issue.record("Expected termination request")
            return
        }
        #expect(terminating == id && target == 99)
        #expect(throws: MacError(-2801)) { try registry.countSymbols(id) }
        try registry.completeTermination(id)
        #expect(throws: MacError(-2801)) { try registry.countSymbols(id) }
    }

    @Test func initializationRequiresSuccessfulHostExecution() throws {
        var registry = Registry()
        let fragment = Registry.PreparedFragment(libraryName: "Example", architecture: "pwpc",
                                                  initializer: 7, exports: [])
        try registry.registerAvailable(.init(identity: .init(rawValue: 1), name: "Example", architecture: "pwpc"))
        guard case .execute(.initialize(let failed, let address)) = try registry.register(fragment) else {
            Issue.record("Expected initialization request")
            return
        }
        #expect(address == 7)
        #expect(throws: MacError(-2801)) { try registry.countSymbols(failed) }
        #expect(throws: MacError(-2812)) {
            try registry.getSharedLibrary(name: "Example", architecture: "pwpc", loadFlags: 1)
        }
        #expect(throws: MacError(-2821)) { try registry.completeInitialization(failed, result: -1) }
        #expect(throws: MacError(-2801)) { try registry.countSymbols(failed) }
        guard case .execute(.initialize(let id, _)) = try registry.register(fragment) else {
            Issue.record("Expected initialization request")
            return
        }
        #expect(id != failed)
        try registry.completeInitialization(id, result: 0)
        #expect(try registry.countSymbols(id) == 0)
        #expect(throws: MacError(-2804)) {
            try registry.sharedLibrary(name: "Missing", architecture: "pwpc", retain: false)
        }
        #expect(throws: MacError(-2805)) { try registry.register(fragment) }
    }

    @Test func unresolvedStrongImportsPreventRegistration() throws {
        var registry = Registry()
        let missingSymbol = Registry.PreparedFragment(libraryName: "Broken", architecture: "pwpc",
                                                      exports: [], unresolvedStrongImport: .symbol)
        #expect(throws: MacError(-2807)) { try registry.register(missingSymbol) }
        let missingLibrary = Registry.PreparedFragment(libraryName: "Broken", architecture: "pwpc",
                                                       exports: [], unresolvedStrongImport: .library)
        #expect(throws: MacError(-2804)) { try registry.register(missingLibrary) }
        // A rejected fragment leaves nothing registered under its name.
        let resolved = Registry.PreparedFragment(libraryName: "Broken", architecture: "pwpc", exports: [])
        guard case .ready = try registry.register(resolved) else {
            Issue.record("Expected a ready connection")
            return
        }
    }

    @Test func registeredPrivateCopiesHaveIndependentLifetimeAndAreNotDiscoverable() throws {
        var registry = Registry()
        let shared = Registry.PreparedFragment(libraryName: "Example", architecture: "pwpc", main: 1, exports: [])
        let copy = Registry.PreparedFragment(libraryName: "Example", architecture: "pwpc", main: 2, exports: [])
        guard case .ready(let sharedID) = try registry.register(shared),
              case .ready(let privateID) = try registry.register(copy, visibility: .privateCopy) else {
            Issue.record("Expected two ready connections")
            return
        }
        let (found, main) = try registry.sharedLibrary(name: "Example", architecture: "pwpc", retain: false)
        #expect(found == sharedID && main == 1 && privateID != sharedID)
        try registry.close(sharedID)
        #expect(throws: MacError(-2804)) {
            try registry.sharedLibrary(name: "Example", architecture: "pwpc", retain: false)
        }
        #expect(try registry.countSymbols(privateID) == 0)
        try registry.close(privateID)
    }

    /// Replays GetSharedLibrary load-flag sequences captured from Mac OS X 10.5.8
    /// CarbonCore (`CodeFragmentsLifetime-macos-10.5.8-ppc.txt`), labelling
    /// connections in order of first appearance as the probe does.
    @Test(arguments: [
        ([1, 1], "1:c0 1:c0"),
        ([1, 1, 1], "1:c0 1:c0 1:c0"),
        ([1, 5, 1], "1:c0 5:c1 1:c1"),
        ([1, 5, 5, 1], "1:c0 5:c1 5:c2 1:c2"),
        ([5, 1, 1], "5:c0 1:c1 1:c1"),
        ([5, 5], "5:c0 5:c1"),
        ([5, 1, 5, 1], "5:c0 1:c1 5:c2 1:c2"),
        ([1, 5, 1, 1], "1:c0 5:c1 1:c1 1:c1"),
    ])
    func loadFlagSequencesMatchCarbonCore(flags: [UInt32], expected: String) throws {
        var registry = Registry()
        try registry.registerAvailable(.init(identity: .init(rawValue: 1), name: "CarbonLib", architecture: "pwpc"))
        let fragment = Registry.PreparedFragment(libraryName: "CarbonLib", architecture: "pwpc", exports: [])
        var held: [Registry.ConnectionID] = []
        var labels: [Registry.ConnectionID: Int] = [:]
        var output: [String] = []
        for flag in flags {
            let id: Registry.ConnectionID
            switch try registry.getSharedLibrary(name: "CarbonLib", architecture: "pwpc", loadFlags: flag) {
            case .connected(let found, _):
                id = found
            case .preparePrivateCopy(let ticket, _), .prepareLibrary(let ticket, _, _):
                guard case .ready(let prepared) = try registry.completePreparation(ticket, fragment: fragment) else {
                    Issue.record("Expected ready connection")
                    return
                }
                id = prepared
            }
            let label = labels[id] ?? labels.count
            labels[id] = label
            output.append("\(flag):c\(label)")
            held.append(id)
        }
        #expect(output.joined(separator: " ") == expected)
        // Every load is an owning reference, including a flag-1 load that
        // returned a private copy, so each closes once.
        for id in held { try registry.close(id) }
        for _ in labels { #expect(registry.nextReleasedConnection() != nil) }
        #expect(registry.nextReleasedConnection() == nil)
    }

    /// CarbonCore's `original_closed_*` capture: once the shared connection a
    /// private copy was made under closes, a flag-1 load no longer returns the
    /// still-open copy.
    @Test func privateCopyIsNotReturnedAfterItsOriginalCloses() throws {
        var registry = Registry()
        try registry.registerAvailable(.init(identity: .init(rawValue: 1), name: "CarbonLib", architecture: "pwpc"))
        let fragment = Registry.PreparedFragment(libraryName: "CarbonLib", architecture: "pwpc", exports: [])
        guard case .prepareLibrary(let sharedTicket, _, .shared) = try registry.getSharedLibrary(
                name: "CarbonLib", architecture: "pwpc", loadFlags: 1),
              case .ready(let original) = try registry.completePreparation(sharedTicket, fragment: fragment),
              case .preparePrivateCopy(let copyTicket, original) = try registry.getSharedLibrary(
                name: "CarbonLib", architecture: "pwpc", loadFlags: 5),
              case .ready(let copy) = try registry.completePreparation(copyTicket, fragment: fragment) else {
            Issue.record("Expected a shared connection and a private copy of it")
            return
        }
        try registry.close(original)
        #expect(registry.nextReleasedConnection() == original)
        #expect(try registry.countSymbols(copy) == 0)
        guard case .prepareLibrary(let againTicket, _, .shared) = try registry.getSharedLibrary(
                name: "CarbonLib", architecture: "pwpc", loadFlags: 1),
              case .ready(let again) = try registry.completePreparation(againTicket, fragment: fragment) else {
            Issue.record("Expected a new shared preparation, not the private copy")
            return
        }
        #expect(again != copy && again != original)
        try registry.close(again)
        try registry.close(copy)
    }

    @Test func availableLibraryNeedsHostPreparation() throws {
        var registry = Registry()
        let candidate = Registry.AvailableLibrary(identity: .init(rawValue: 17),
                                                  name: "Example", architecture: "pwpc")
        try registry.registerAvailable(candidate)
        #expect(throws: MacError(-2805)) { try registry.registerAvailable(candidate) }
        guard case .prepareLibrary(let ticket, let requested, .shared) = try registry.getSharedLibrary(
            name: "Example", architecture: "pwpc", loadFlags: 1) else {
            Issue.record("Expected shared preparation request")
            return
        }
        #expect(requested == candidate)
        #expect(throws: MacError(-2812)) {
            try registry.getSharedLibrary(name: "Example", architecture: "pwpc", loadFlags: 1)
        }
        guard case .prepareLibrary(let privateTicket, _, .privateCopy) = try registry.getSharedLibrary(
            name: "Example", architecture: "pwpc", loadFlags: 5) else {
            Issue.record("Expected private preparation request")
            return
        }
        try registry.cancelPreparation(privateTicket)
        #expect(throws: MacError(-50)) { try registry.cancelPreparation(privateTicket) }
        #expect(throws: MacError(-2804)) {
            try registry.sharedLibrary(name: "Example", architecture: "pwpc", retain: false)
        }
        let prepared = Registry.PreparedFragment(libraryName: "Example", architecture: "pwpc", exports: [])
        let wrong = Registry.PreparedFragment(libraryName: "Other", architecture: "pwpc", exports: [])
        #expect(throws: MacError(-50)) { try registry.completePreparation(ticket, fragment: wrong) }
        guard case .ready(let id) = try registry.completePreparation(ticket, fragment: prepared) else {
            Issue.record("Expected ready connection")
            return
        }
        #expect(throws: MacError(-50)) { try registry.completePreparation(ticket, fragment: prepared) }
        guard case .connected(let found, _) = try registry.getSharedLibrary(
            name: "Example", architecture: "pwpc", loadFlags: 1) else {
            Issue.record("Expected connected library")
            return
        }
        #expect(found == id)
        try registry.unregisterAvailable(candidate.identity)
        #expect(throws: MacError(-2804)) { try registry.unregisterAvailable(candidate.identity) }
        try registry.close(id)
        try registry.close(id)
        #expect(throws: MacError(-2804)) {
            try registry.getSharedLibrary(name: "Example", architecture: "pwpc", loadFlags: 1)
        }
    }

    @Test func privatePreparationRejectsStaleSource() throws {
        var registry = Registry()
        let fragment = Registry.PreparedFragment(libraryName: "Example", architecture: "pwpc", exports: [])
        guard case .ready(let id) = try registry.register(fragment),
              case .preparePrivateCopy(let ticket, _) = try registry.getSharedLibrary(
                name: "Example", architecture: "pwpc", loadFlags: 5) else {
            Issue.record("Expected private preparation request")
            return
        }
        try registry.close(id)
        #expect(throws: MacError(-2801)) { try registry.completePreparation(ticket, fragment: fragment) }
        try registry.cancelPreparation(ticket)
    }

    @Test func dependenciesOutliveTheirExternalReferences() throws {
        var registry = Registry()
        let library = Registry.PreparedFragment(libraryName: "Library", architecture: "pwpc",
                                                 terminator: 11, exports: [])
        guard case .ready(let libraryID) = try registry.register(library) else {
            Issue.record("Expected ready library")
            return
        }
        let plugin = Registry.PreparedFragment(libraryName: "Plugin", architecture: "pwpc",
                                               terminator: 22, exports: [], dependencies: [libraryID])
        guard case .ready(let pluginID) = try registry.register(plugin) else {
            Issue.record("Expected ready plugin")
            return
        }
        #expect(try registry.close(libraryID) == nil)
        #expect(try registry.countSymbols(libraryID) == 0)
        #expect(throws: MacError(-2801)) { try registry.close(libraryID) }
        guard case .terminate(let first, let target) = try registry.close(pluginID) else {
            Issue.record("Expected plugin termination")
            return
        }
        #expect(first == pluginID && target == 22)
        #expect(try registry.countSymbols(libraryID) == 0)
        try registry.completeTermination(pluginID)
        #expect(throws: MacError(-2812)) { try registry.completeTermination(libraryID) }
        guard case .terminate(let second, let secondTarget) = registry.nextTermination() else {
            Issue.record("Expected dependency termination")
            return
        }
        #expect(second == libraryID && secondTarget == 11)
        try registry.completeTermination(libraryID)
        #expect(throws: MacError(-2801)) { try registry.countSymbols(libraryID) }
    }

    @Test func failedInitializationReleasesDependencies() throws {
        var registry = Registry()
        let library = Registry.PreparedFragment(libraryName: "Library", architecture: "pwpc",
                                                 terminator: 11, exports: [])
        guard case .ready(let libraryID) = try registry.register(library) else {
            Issue.record("Expected ready library")
            return
        }
        let plugin = Registry.PreparedFragment(libraryName: "Plugin", architecture: "pwpc",
                                               initializer: 22, exports: [], dependencies: [libraryID])
        guard case .execute(.initialize(let pluginID, _)) = try registry.register(plugin) else {
            Issue.record("Expected initialization")
            return
        }
        #expect(try registry.close(libraryID) == nil)
        #expect(throws: MacError(-2821)) { try registry.completeInitialization(pluginID, result: -1) }
        guard case .terminate(let terminated, _) = registry.nextTermination() else {
            Issue.record("Expected dependency termination after failed initialization")
            return
        }
        #expect(terminated == libraryID)
        try registry.completeTermination(libraryID)
    }

    @Test func rejectsInvalidDependenciesWithoutChangingReferences() throws {
        var registry = Registry()
        let library = Registry.PreparedFragment(libraryName: "Library", architecture: "pwpc", exports: [])
        guard case .ready(let id) = try registry.register(library) else { return }
        let duplicate = Registry.PreparedFragment(libraryName: "Plugin", architecture: "pwpc", exports: [],
                                                   dependencies: [id, id])
        #expect(throws: MacError(-50)) { try registry.register(duplicate) }
        let stale = Registry.PreparedFragment(libraryName: "Plugin", architecture: "pwpc", exports: [],
                                               dependencies: [id, .init(rawValue: 999)])
        #expect(throws: MacError(-2801)) { try registry.register(stale) }
        #expect(try registry.close(id) == nil)
        #expect(throws: MacError(-2801)) { try registry.countSymbols(id) }
    }

    @Test func hostReceivesReleaseNotificationsAfterTermination() throws {
        var registry = Registry()
        let dep1 = Registry.PreparedFragment(libraryName: "One", architecture: "pwpc", terminator: 1, exports: [])
        let dep2 = Registry.PreparedFragment(libraryName: "Two", architecture: "pwpc", terminator: 2, exports: [])
        guard case .ready(let id1) = try registry.register(dep1),
              case .ready(let id2) = try registry.register(dep2) else {
            Issue.record("Expected ready dependencies")
            return
        }
        let owner = Registry.PreparedFragment(libraryName: "Owner", architecture: "pwpc", exports: [],
                                               dependencies: [id1, id2])
        guard case .ready(let ownerID) = try registry.register(owner) else {
            Issue.record("Expected ready owner")
            return
        }
        #expect(try registry.close(id1) == nil)
        #expect(try registry.close(id2) == nil)
        #expect(registry.nextReleasedConnection() == nil)
        guard case .terminate(let first, _) = try registry.close(ownerID) else {
            Issue.record("Expected dependency termination")
            return
        }
        #expect(registry.nextReleasedConnection() == ownerID)
        #expect(registry.nextReleasedConnection() == nil)
        guard case .terminate(let second, _) = registry.nextTermination() else {
            Issue.record("Expected second dependency termination")
            return
        }
        #expect(Set([first, second]) == Set([id1, id2]))
        try registry.completeTermination(first)
        #expect(registry.nextReleasedConnection() == first)
        #expect(registry.nextReleasedConnection() == nil)
        try registry.completeTermination(second)
        #expect(registry.nextReleasedConnection() == second)
        #expect(registry.nextReleasedConnection() == nil)
    }

    @Test func failedInitializerReleasesHostResourcesWithoutTerminating() throws {
        var registry = Registry()
        let fragment = Registry.PreparedFragment(libraryName: "Broken", architecture: "pwpc",
                                                  initializer: 1, terminator: 2, exports: [])
        guard case .execute(.initialize(let id, _)) = try registry.register(fragment) else {
            Issue.record("Expected initialization request")
            return
        }
        #expect(registry.nextReleasedConnection() == nil)
        #expect(throws: MacError(-2821)) { try registry.completeInitialization(id, result: -1) }
        #expect(registry.nextReleasedConnection() == id)
        #expect(registry.nextReleasedConnection() == nil)
        #expect(registry.nextTermination() == nil)
    }
}
