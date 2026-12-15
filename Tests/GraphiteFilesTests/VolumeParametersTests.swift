import Testing
import Foundation
import GraphiteCore
import GraphiteFiles

/// PBHGetVolParms, replayed against what Mac OS 9.2.2 answered
/// (ReferenceTests/Retro68, VolumeParmsCapture.c).
@Suite struct VolumeParametersTests {

    private static let capture: [String] = {
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
            .deletingLastPathComponent().deletingLastPathComponent()
        let data = try! Data(contentsOf: root.appendingPathComponent("ReferenceTests/Retro68/VolumeParms-macos-9.2.2-ppc.txt"))
        return String(decoding: data, as: UTF8.self).split(separator: "\r").map(String.init)
    }()

    /// The text after a label and a word, as the capture has it.
    private func captured(_ label: String, _ word: String) -> String? {
        let prefix = label + " " + word + " "
        return Self.capture.first { $0.hasPrefix(prefix) }.map { String($0.dropFirst(prefix.count)) }
    }

    @Test func answersAsMacOSDoesForEveryRequestSize() throws {
        let files = FileSystem(defaultFolder: NSTemporaryDirectory(), knowsUserFolders: false)
        for count in [0, 1, 2, 4, 6, 8, 10, 12, 14, 16, 18, 20, 22, 24, 32, 64] {
            let label = "VolParms by number, \(count) bytes"
            let line = try #require(Self.capture.first { $0.hasPrefix(label + " -> ") })
            let outcome = files.volumeParameters(volume: 0, requestCount: Int32(count))
            #expect(line.hasPrefix(label + " -> \(outcome.result.code) act \(outcome.actualCount ?? -7) touched \(outcome.buffer.count)"), "\(label)")
            // The capture's raw line: what was written, with 0xAA where nothing was.
            let raw = try #require(captured(label, "raw")).replacingOccurrences(of: " ", with: "")
            let written = outcome.buffer.map { String(format: "%02x", $0) }.joined()
            #expect(raw.hasPrefix(written), "\(label)")
        }
    }

    @Test func refusesAVolumeThatIsNotMounted() throws {
        let files = FileSystem(defaultFolder: NSTemporaryDirectory(), knowsUserFolders: false)
        for (label, volume) in [("VolParms by -1234", Int16(-1234)), ("VolParms by 99", 99)] {
            let outcome = files.volumeParameters(volume: volume, requestCount: 64)
            #expect(Self.capture.contains("\(label) -> \(outcome.result.code) act -7 touched 0"), "\(label)")
            #expect(outcome.buffer.isEmpty && outcome.actualCount == nil)
        }
        // The default volume and the one mounted are described.
        #expect(files.volumeParameters(volume: files.volume.reference, requestCount: 24).result == .success)
    }
}
