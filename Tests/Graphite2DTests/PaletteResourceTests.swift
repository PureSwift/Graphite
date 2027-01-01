import Foundation
import GraphiteCore
import Testing
@testable import Graphite2D

/// 'pltt' resources, built here as Inside Macintosh: Advanced Color Imaging
/// lays them out.
@Suite struct PaletteResourceTests {

    /// Two entries: a tolerant white, and an animated gray with a tolerance.
    private let resource: [UInt8] = [0, 2] + [UInt8](repeating: 0x11, count: 14)
        + [0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0, 2, 0, 0] + [UInt8](repeating: 0x22, count: 6)
        + [0x80, 0x00, 0x80, 0x00, 0x80, 0x00, 0, 4, 0x10, 0x00] + [UInt8](repeating: 0, count: 6)

    @Test func entriesAreRead() throws {
        let palette = try Palette(pltt: resource)
        #expect(palette.count == 2)
        #expect(try palette.color(at: 0) == .white)
        #expect(try palette.usage(at: 0) == (.tolerant, 0))
        #expect(try palette.color(at: 1) == RGBColor(red: 0x8000, green: 0x8000, blue: 0x8000))
        #expect(try palette.usage(at: 1) == (.animated, 0x1000))
    }

    @Test func anEmptyPaletteIsOnlyItsHeader() throws {
        #expect(try Palette(pltt: [UInt8](repeating: 0, count: 16)).count == 0)
    }

    @Test func aCutOffResourceIsRefused() {
        #expect(throws: MacError.self) { try Palette(pltt: Array(resource.dropLast())) }
        #expect(throws: MacError.self) { try Palette(pltt: Array(resource.prefix(10))) }
        #expect(throws: MacError.self) { try Palette(pltt: [0xFF, 0xFF] + [UInt8](repeating: 0, count: 14)) }
    }

    @Test func aPaletteIsWrittenAsItWasRead() throws {
        // But for the Palette Manager's own bytes, which are written as zeros.
        var expected = resource
        for index in Array(2 ..< 16) + Array(26 ..< 32) { expected[index] = 0 }
        #expect(try Palette(pltt: resource).pltt == expected)
        #expect(try Palette(pltt: try Palette(pltt: resource).pltt).entries == (try Palette(pltt: resource).entries))
    }
}
