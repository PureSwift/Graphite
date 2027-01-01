import Testing
import GraphiteCore
@testable import Graphite2D

@Suite struct IconReferenceTableTests {

    /// A 32 by 32 icon and mask whose left half is set.
    private static var family: IconFamily {
        var bytes = [UInt8](repeating: 0, count: 256)
        for row in 0 ..< 32 {
            for half in [0, 128] { bytes[half + row * 4] = 0xFF; bytes[half + row * 4 + 1] = 0xFF }
        }
        var family = IconFamily()
        family.setData(bytes, for: "ICN#")
        return family
    }

    private static let whole = Rect(top: 0, left: 0, bottom: 32, right: 32)

    @Test func addressesLastWhileValid() throws {
        let table = IconReferenceTable()
        let icon = try table.address { $0.register(Self.family, creator: "Tabl", type: "one ") }
        #expect(icon != 0 && table.isValid(icon) && !table.isValid(0) && !table.isValid(icon &+ 4))
        #expect(try table.with(icon) { reference, _ in reference.owners } == 1)
        // The registered one again, with another owner.
        #expect(try table.address { $0.reference(creator: "Tabl", type: "one ") } == icon)
        #expect(try table.with(icon) { reference, _ in reference.owners } == 2)
        try table.with(icon) { (reference, registry) throws(MacError) in try registry.release(reference) }
        #expect(table.isValid(icon))
        try table.with(icon) { (reference, registry) throws(MacError) in try registry.release(reference) }
        #expect(!table.isValid(icon))
        #expect(throws: MacError.invalidIconRef) { try table.with(icon) { _, _ in } }

        let other = try table.address { $0.register(Self.family, creator: "Tabl", type: "two ") }
        try table.withRegistry { (registry) throws(MacError) in try registry.unregister(creator: "Tabl", type: "two ") }
        #expect(!table.isValid(other))
        #expect(throws: MacError.noSuchIcon) {
            try table.withRegistry { (registry) throws(MacError) in try registry.unregister(creator: "Tabl", type: "two ") }
        }
        #expect(throws: MacError.parameter) { try table.address { (_) throws(MacError) in throw MacError.parameter } }
    }

    @Test func compositesAndVariants() throws {
        let table = IconReferenceTable()
        let back = try table.address { $0.register(Self.family, creator: "Tabl", type: "back") }
        let front = try table.address { $0.reference(family: IconFamily()) }
        #expect(try table.parts(of: back) == nil)
        let both = try table.composite(background: back, foreground: front)
        let parts = try #require(try table.parts(of: both))
        #expect(parts.background == back && parts.foreground == front)
        #expect(try table.with(back) { reference, _ in reference.owners } == 2)
        #expect(throws: MacError.invalidIconRef) { try table.composite(background: back, foreground: 12) }
        #expect(throws: MacError.invalidIconRef) { try table.parts(of: 12) }

        let (open, transform) = try table.variant(of: back, kind: "open")
        #expect(open == back && transform == .open)
        let (tile, none) = try table.variant(of: back, kind: "tile")
        #expect(tile != back && table.isValid(tile) && none == .none)
        #expect(throws: MacError.invalidIconRef) { try table.variant(of: 12, kind: "open") }
    }

    @Test func whatAReferencePlots() throws {
        let table = IconReferenceTable()
        let back = try table.address { $0.register(Self.family, creator: "Tabl", type: "plot") }
        let front = try table.address { $0.reference(family: IconFamily()) }
        let both = try table.composite(background: back, foreground: front)
        try table.with(back) { reference, _ in
            #expect(reference.plots(in: Self.whole).count == 1)
            #expect(reference.plottingData("ICN#") != nil && reference.plottingData("icl8") == nil)
            #expect(reference.maskRegion(in: Self.whole)?.bounds == Rect(top: 0, left: 0, bottom: 32, right: 16))
            #expect(reference.family(.allAvailable).members.keys.sorted { $0.rawValue < $1.rawValue } == ["ICN#"])
            #expect(reference.family(.large8Bit).members.isEmpty)
            #expect(reference.family(.large1Bit).members["ICN#"] != nil)
        }
        try table.with(front) { reference, _ in
            #expect(reference.plots(in: Self.whole).isEmpty && reference.maskRegion(in: Self.whole) == nil)
        }
        // A composite: its background's data where the foreground has none, and only the parts that have an icon plot.
        try table.with(both) { reference, _ in
            #expect(reference.plottingData("ICN#") != nil)
            #expect(reference.plots(in: Self.whole).count == 1)
            #expect(reference.maskRegion(in: Self.whole)?.bounds == Rect(top: 0, left: 0, bottom: 32, right: 16))
        }
        // Only an 8-bit mask: hit testing sees it, the region doesn't.
        var deep = IconFamily()
        deep.setData([UInt8](repeating: 0xFF, count: 1024), for: "l8mk")
        let masked = try table.address { $0.reference(family: deep) }
        try table.with(masked) { reference, _ in
            #expect(IconDrawing.contains(Point(v: 5, h: 5), iconRect: Self.whole, data: reference.plottingData))
            #expect(reference.maskRegion(in: Self.whole) == nil)
        }
    }
}
