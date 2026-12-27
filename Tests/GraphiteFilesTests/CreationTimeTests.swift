#if canImport(Glibc)
import Glibc
#elseif canImport(Musl)
import Musl
#elseif canImport(Darwin)
import Darwin
#endif
import GraphiteCore
import Testing
@testable import GraphiteFiles

@Suite struct CreationTimeTests {

    @Test func aChangeKeepsTheCreationDate() throws {
        let temporary = TemporaryFolder()
        temporary.write("Letter", [1])
        let path = temporary.path("Letter")
        // Some file systems don't keep it, and then the date is the last change's.
        guard let made = ItemStatus.creationTime(path: path) else { return }
        let changed = try #require(ItemStatus(path: path)).changed
        #expect(abs(changed - made) <= 1)
        usleep(1_100_000)
        chmod(path, 0o600)
        #expect(try #require(ItemStatus(path: path)).changed > made)
        #expect(ItemStatus.creationTime(path: path) == made)
        let info = try temporary.fileSystem().catalogInfo(at: path)
        #expect(info.created == MacDate(unixTime: made))
    }

    @Test func aMissingItemHasNone() {
        #expect(ItemStatus.creationTime(path: TemporaryFolder().path("Nothing")) == nil)
    }
}
