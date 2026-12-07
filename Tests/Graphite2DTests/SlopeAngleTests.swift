import Foundation
import Testing
import Graphite2D

// SlopeFromAngle and AngleFromSlope, compared with what Mac OS 9.2.2 gave
// (ReferenceTests/Retro68/Utilities-macos-9.2.2-ppc.txt).
@Suite struct SlopeAngleTests {

    /// The words after each line's " -> ", by what comes before it.
    private static let capture: [String: [Substring]] = {
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        let data = try! Data(contentsOf: root.appendingPathComponent("ReferenceTests/Retro68/Utilities-macos-9.2.2-ppc.txt"))
        var lines: [String: [Substring]] = [:]
        for line in String(decoding: data, as: UTF8.self).split(separator: "\r") where line.contains(" -> ") {
            let parts = line.components(separatedBy: " -> ")
            lines[parts[0]] = parts[1].split(separator: " ")
        }
        return lines
    }()

    @Test func slopesOfWholeAngles() throws {
        let words = try #require(Self.capture["SlopeFromAngle"])
        let values = words.map { Int32(truncatingIfNeeded: UInt32($0, radix: 16)!) }
        #expect(values.count == 181)
        for (angle, expected) in values.enumerated() {
            #expect(slope(fromAngle: Int16(angle)) == expected, "angle \(angle)")
        }
    }

    @Test func anglesOfSlopes() throws {
        #expect(try #require(Self.capture["AngleFromSlope of zero"]) == ["180"])
        #expect(angle(fromSlope: 0) == 180)
        for sign in ["positive", "negative"] {
            let steps = try #require(Self.capture["AngleFromSlope \(sign)"]).map { $0.split(separator: ":") }
            #expect(steps.count == 91)
            for step in steps {
                let low = Int32(UInt32(step[0], radix: 16)!), expected = Int16(step[1])!
                #expect(angle(fromSlope: sign == "positive" ? low : -low) == expected, "\(sign) \(low)")
                // One less still gives the angle before.
                if low > 1 {
                    #expect(angle(fromSlope: sign == "positive" ? low - 1 : 1 - low) != expected, "\(sign) \(low - 1)")
                }
            }
        }
    }

    @Test func extremes() {
        #expect(angle(fromSlope: .max) == 90)
        #expect(angle(fromSlope: .min) == 90)
    }
}
