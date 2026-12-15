import Testing
import Foundation
import GraphiteCore
import GraphiteFiles

/// PBDTGetPath and the lookups behind it, replayed against what Mac OS 9.2.2
/// answered (ReferenceTests/Retro68, DesktopManagerCapture.c).
@Suite struct DesktopManagerTests {

    private static let capture: [String] = {
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
            .deletingLastPathComponent().deletingLastPathComponent()
        let data = try! Data(contentsOf: root.appendingPathComponent("ReferenceTests/Retro68/DesktopManager-macos-9.2.2-ppc.txt"))
        return String(decoding: data, as: UTF8.self).split(separator: "\r").map(String.init)
    }()

    private func has(_ line: String) -> Bool { Self.capture.contains(line) }

    private func manager() throws -> (DesktopManager, FileSystem) {
        let files = FileSystem(defaultFolder: NSTemporaryDirectory(), knowsUserFolders: false)
        try files.mount(SnapshotCatalog(volume: -101, name: "Other", contents: []))
        return (DesktopManager(files: files), files)
    }

    @Test func givesEachVolumeItsOwnStableReferenceNumber() throws {
        let (desktop, files) = try manager()
        let startup = desktop.path(volume: files.volume.reference)
        let again = desktop.path(volume: files.volume.reference)
        let byDefault = desktop.path(volume: 0)
        let other = desktop.path(volume: -101)
        for outcome in [startup, again, byDefault, other] {
            #expect(outcome.result == .success && (outcome.referenceNumber ?? 0) > 0)
        }
        #expect(has("GetPath startup volume -> 0 refnum positive"))
        #expect(has("GetPath twice gives the same reference number"))
        #expect(startup.referenceNumber == again.referenceNumber && startup.referenceNumber == byDefault.referenceNumber)
        #expect(has("mounted volume 1 same reference number as the startup volume's: no"))
        #expect(other.referenceNumber != startup.referenceNumber)
    }

    @Test func refusesAVolumeThatIsNotMounted() throws {
        let (desktop, _) = try manager()
        for (label, volume) in [("GetPath by -1234", Int16(-1234)), ("GetPath by 99", 99)] {
            let outcome = desktop.path(volume: volume)
            #expect(has("\(label) -> \(outcome.result.code) refnum untouched"), "\(label)")
            #expect(outcome.referenceNumber == nil)
        }
    }

    @Test func findsNothingInADesktopDatabaseThatHasNothing() throws {
        let (desktop, files) = try manager()
        let reference = try #require(desktop.path(volume: files.volume.reference).referenceNumber)
        let found = desktop.lookup(referenceNumber: reference)
        for label in ["GetAPPL MACS index 0", "GetIcon MACS type 1", "GetIconInfo zzzz index 1", "GetComment own file"] {
            #expect(Self.capture.contains { $0.hasPrefix("\(label) -> \(found.code)") }, "\(label)")
        }
        // A number that is no database's.
        for number: Int16 in [999, 0] {
            let bad = desktop.lookup(referenceNumber: number)
            #expect(has("GetAPPL by reference number \(number) -> \(bad.code)"))
        }
    }
}
