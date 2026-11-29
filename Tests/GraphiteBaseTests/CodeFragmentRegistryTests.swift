import Testing
import GraphiteBase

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

    @Test func unresolvedStrongImportsPreventRegistration() {
        var registry = Registry()
        let fragment = Registry.PreparedFragment(libraryName: "Broken", architecture: "pwpc",
                                                  exports: [], hasUnresolvedStrongImports: true)
        #expect(throws: MacError(-2807)) { try registry.register(fragment) }
    }

    @Test func privateCopiesHaveIndependentLifetimeAndAreNotDiscoverable() throws {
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
}
