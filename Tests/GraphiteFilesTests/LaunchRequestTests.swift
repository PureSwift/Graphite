import Testing
import GraphiteFiles

@Suite struct LaunchRequestTests {

    private let there: Set<String> = ["/Users/me/Notes.txt", "/Users/me/Draft.rtf", "/Applications/Editor.app", "http://example.com/"]

    private func result(_ request: LaunchRequest) -> Result<[String], LaunchRequest.Failure> {
        do throws(LaunchRequest.Failure) { return .success(try request.itemsToOpen(exists: there.contains)) } catch { return .failure(error) }
    }

    // The answers of LSOpenFromURLSpec on macOS 27.0.1 for a launch
    // specification with no application and no items, or an empty array of
    // them: paramErr.
    @Test func nothingToOpen() {
        #expect(result(LaunchRequest(items: [])) == .failure(.nothingToOpen))
        #expect(LaunchRequest.Failure.nothingToOpen.status == -50)
    }

    // The answers of LSOpenCFURLRef and LSOpenFromURLSpec on macOS 27.0.1
    // for an item or an application that isn't there: fnfErr.
    @Test func missingItems() {
        #expect(result(LaunchRequest(items: ["/Users/me/Gone.txt"])) == .failure(.itemNotFound))
        #expect(result(LaunchRequest(items: ["/Users/me/Notes.txt", "/Users/me/Gone.txt"])) == .failure(.itemNotFound))
        #expect(result(LaunchRequest(application: "/Applications/Gone.app", items: [])) == .failure(.itemNotFound))
        #expect(result(LaunchRequest(application: "/Applications/Gone.app", items: ["/Users/me/Notes.txt"])) == .failure(.itemNotFound))
        #expect(LaunchRequest.Failure.itemNotFound.status == -43)
    }

    @Test func itemsGoToTheOpenerInOrder() {
        #expect(result(LaunchRequest(items: ["/Users/me/Notes.txt"])) == .success(["/Users/me/Notes.txt"]))
        #expect(result(LaunchRequest(items: ["/Users/me/Draft.rtf", "http://example.com/", "/Users/me/Notes.txt"]))
                == .success(["/Users/me/Draft.rtf", "http://example.com/", "/Users/me/Notes.txt"]))
        #expect(result(LaunchRequest(items: ["/Applications/Editor.app"], flags: [])) == .success(["/Applications/Editor.app"]))
    }

    @Test func anApplicationCannotBeAsked() {
        #expect(result(LaunchRequest(application: "/Applications/Editor.app", items: [])) == .failure(.applicationNotFound))
        #expect(result(LaunchRequest(application: "/Applications/Editor.app", items: ["/Users/me/Notes.txt"])) == .failure(.applicationNotFound))
        #expect(LaunchRequest.Failure.applicationNotFound.status == -10814)
    }

    @Test func nothingPrints() {
        #expect(result(LaunchRequest(items: ["/Users/me/Notes.txt"], flags: [.defaults, .andPrint])) == .failure(.applicationNotFound))
        // What isn't there is said first.
        #expect(result(LaunchRequest(items: ["/Users/me/Gone.txt"], flags: .andPrint)) == .failure(.itemNotFound))
    }

    @Test func programCandidates() {
        #expect(LaunchRequest.programCandidates(named: "xdg-open", searchPath: "/usr/local/bin:/usr/bin/:/bin")
                == ["/usr/local/bin/xdg-open", "/usr/bin/xdg-open", "/bin/xdg-open"])
        #expect(LaunchRequest.programCandidates(named: "xdg-open", searchPath: "/bin::") == ["/bin/xdg-open", "./xdg-open", "./xdg-open"])
        #expect(LaunchRequest.programCandidates(named: "xdg-open", searchPath: "") == ["./xdg-open"])
        #expect(LaunchRequest.programCandidates(named: "/opt/open", searchPath: "/bin") == ["/opt/open"])
        #expect(LaunchRequest.programCandidates(named: "tools/open", searchPath: "/bin") == ["tools/open"])
        #expect(LaunchRequest.programCandidates(named: "", searchPath: "/bin").isEmpty)
    }
}
