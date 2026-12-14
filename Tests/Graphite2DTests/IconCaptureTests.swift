import Foundation
import Testing
import GraphiteCore
import Graphite2D

// Icon Utilities and Icon Services compared with what Mac OS X 10.5.8 gave
// (ReferenceTests/Carbon/Icons-macos-10.5.8-ppc.txt, from IconsCapture.c).
// The icons are the probe's: built here the same way.
@Suite struct IconCaptureTests {

    // MARK: The capture

    private static let lines: [String] = {
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        let data = try! Data(contentsOf: root.appendingPathComponent("ReferenceTests/Carbon/Icons-macos-10.5.8-ppc.txt"))
        return String(decoding: data, as: UTF8.self).split(separator: "\n", omittingEmptySubsequences: false).map(String.init)
    }()

    /// The line starting with a prefix.
    private static func line(_ prefix: String) -> String? {
        lines.first { $0.hasPrefix(prefix) }
    }

    /// A plot's block: its heading and its rows.
    private static func block(_ heading: String) -> [String]? {
        guard let start = lines.firstIndex(where: { $0.hasPrefix("plot \(heading) ") || $0 == "plot \(heading)" }) else { return nil }
        var block = [lines[start]]
        for line in lines[(start + 1)...] {
            guard line.hasPrefix("  ") else { break }
            block.append(line)
        }
        return block
    }

    /// A region's block: its bounds and rows.
    private static func regionBlock(_ label: String) -> [String]? {
        guard let start = lines.firstIndex(where: { $0.hasPrefix("\(label) bounds ") }) else { return nil }
        var block = [lines[start]]
        for line in lines[(start + 1)...] {
            guard line.hasPrefix("  ") else { break }
            block.append(line)
        }
        return block
    }

    // MARK: The probe's icons

    private static func largeMask(_ x: Int, _ y: Int) -> Bool { x >= 2 && x <= 29 && y >= 2 && y <= 29 && !(y <= 9 && x >= 22) }
    private static func largeBit(_ x: Int, _ y: Int) -> Bool {
        guard largeMask(x, y) else { return false }
        return x == 2 || y == 29 || x == 29 || y == 2 || (y == 10 && x >= 22) || (x == 21 && y <= 9) || x == y
    }
    private static func smallMask(_ x: Int, _ y: Int) -> Bool { !(y >= 12 && x <= 3) }
    private static func smallBit(_ x: Int, _ y: Int) -> Bool {
        guard smallMask(x, y) else { return false }
        return x == 15 || y == 0 || x == 8 || y == 8 || (x == 0 && y < 12) || (y == 15 && x > 3)
    }

    private static func bits(_ size: Int, _ bit: (Int, Int) -> Bool, _ mask: (Int, Int) -> Bool) -> [UInt8] {
        let row = size / 8
        var bytes = [UInt8](repeating: 0, count: size * row * 2)
        for y in 0 ..< size {
            for x in 0 ..< size {
                if bit(x, y) { bytes[y * row + x / 8] |= 0x80 >> UInt8(x % 8) }
                if mask(x, y) { bytes[size * row + y * row + x / 8] |= 0x80 >> UInt8(x % 8) }
            }
        }
        return bytes
    }

    private static func indexed(_ size: Int, _ depth: Int, _ bit: (Int, Int) -> Bool, _ mask: (Int, Int) -> Bool) -> [UInt8] {
        var bytes = [UInt8](repeating: 0, count: size * size * depth / 8)
        for y in 0 ..< size {
            for x in 0 ..< size {
                let index = y * size + x
                let band = y < size / 3 ? 0 : y < 2 * size / 3 ? 1 : 2
                let value: UInt8 = !mask(x, y) ? 0 : bit(x, y) ? (depth == 8 ? 0xFF : 0xF)
                    : depth == 8 ? [0x23, 0xD8, 0x05][band] : [3, 8, 1][band]
                if depth == 8 { bytes[index] = value } else { bytes[index / 2] |= value << (index % 2 == 1 ? 0 : 4) }
            }
        }
        return bytes
    }

    private static let suite: [GraphiteCore.FourCharCode: [UInt8]] = [
        "ICN#": bits(32, largeBit, largeMask),
        "icl8": indexed(32, 8, largeBit, largeMask),
        "icl4": indexed(32, 4, largeBit, largeMask),
        "ics#": bits(16, smallBit, smallMask),
        "ics8": indexed(16, 8, smallBit, smallMask),
    ]
    private static let largeOnly: [GraphiteCore.FourCharCode: [UInt8]] = ["ICN#": bits(32, largeBit, largeMask)]
    private static let smallOnly: [GraphiteCore.FourCharCode: [UInt8]] = ["ics#": bits(16, smallBit, smallMask)]

    private static let iconHandle: [UInt8] = {
        var bytes = [UInt8](repeating: 0, count: 128)
        for y in 0 ..< 32 { for x in 0 ..< 32 where largeBit(x, y) { bytes[y * 4 + x / 8] |= 0x80 >> UInt8(x % 8) } }
        return bytes
    }()

    // MARK: Drawing as the probe dumps it

    /// A 48 by 48 white GWorld with a plot drawn into it, its mask's alpha
    /// blended.
    private static func canvas(_ plot: IconPlot?) -> [UInt32] {
        var pixels = [UInt32](repeating: 0xFFFFFF, count: 48 * 48)
        guard let plot else { return pixels }
        for row in 0 ..< Int(plot.bounds.height) {
            for column in 0 ..< Int(plot.bounds.width) {
                let x = Int(plot.bounds.left) + column, y = Int(plot.bounds.top) + row
                guard x >= 0, y >= 0, x < 48, y < 48 else { continue }
                pixels[y * 48 + x] = IconDrawing.blend(plot.image.value(column: column, row: row), over: pixels[y * 48 + x])
            }
        }
        return pixels
    }

    /// The probe's dump: the colors in order of first appearance, then the
    /// rows as letters, to the last row that isn't all the first color.
    private static func dump(_ heading: String, _ pixels: [UInt32]) -> [String] {
        var colors: [UInt32] = []
        var rows: [String] = []
        for y in 0 ..< 48 {
            var row = ""
            for x in 0 ..< 48 {
                let value = pixels[y * 48 + x]
                var index = colors.firstIndex(of: value) ?? colors.count
                if index == colors.count, colors.count < 52 { colors.append(value) } else if index >= 52 { index = 52 }
                row.append(index < 26 ? Character(UnicodeScalar(UInt8(97 + index))) : index < 52 ? Character(UnicodeScalar(UInt8(65 + index - 26))) : "?")
            }
            rows.append(row)
        }
        var last = 47
        while last > 0, rows[last].allSatisfy({ $0 == "a" }) { last -= 1 }
        let palette = colors.enumerated().map { index, color in
            " \(index < 26 ? Character(UnicodeScalar(UInt8(97 + index))) : Character(UnicodeScalar(UInt8(65 + index - 26))))=\(String(format: "%06x", color))"
        }.joined()
        return ["plot \(heading) colors\(palette)"] + rows[0 ... last].map { "  \($0)" }
    }

    /// Writes a mismatch side by side, when GRAPHITE_ICON_DIFF names a folder.
    private static func show(_ ours: [String], _ expected: [String]?) {
        guard let folder = ProcessInfo.processInfo.environment["GRAPHITE_ICON_DIFF"], let expected, ours != expected else { return }
        let count = max(ours.count, expected.count)
        let text = (0 ..< count).map { (($0 < ours.count ? ours[$0] : "").padding(toLength: 52, withPad: " ", startingAt: 0)) + ($0 < expected.count ? expected[$0] : "") }.joined(separator: "\n")
        try? text.write(toFile: folder + "/" + ours[0].prefix(40).replacingOccurrences(of: " ", with: "_").replacingOccurrences(of: "/", with: "_") + ".txt", atomically: true, encoding: .utf8)
    }

    private static func data(_ members: [GraphiteCore.FourCharCode: [UInt8]]) -> IconDrawing.Data {
        { members[$0] }
    }

    private static func rect(_ top: Int16, _ left: Int16, _ bottom: Int16, _ right: Int16) -> Rect {
        Rect(top: top, left: left, bottom: bottom, right: right)
    }

    // MARK: Suites

    @Test func suiteMembersAndVisits() throws {
        var suite = IconSuite<Int>()
        for (index, type) in (["ICN#", "icl8", "icl4", "ics#", "ics8"] as [GraphiteCore.FourCharCode]).enumerated() {
            try suite.add(index, type: type)
        }
        #expect(throws: MacError.parameter) { try suite.add(9, type: "abcd") }
        try suite.add(nil, type: "icm#")
        #expect(try suite.member("ICN#") == 0)
        #expect(try suite.member("ics4") == nil)
        #expect(try suite.member("icm#") == nil)
        #expect(throws: MacError.parameter) { try suite.member("abcd") }
        let sizes: [Int: Int] = [0: 256, 1: 1024, 2: 512, 3: 64, 4: 256]
        func visits(_ selector: IconSelector) -> String {
            suite.visits(selector).map { " \($0.type):\($0.member.map { sizes[$0]! } ?? -1)" }.joined()
        }
        #expect("each all:" + visits(.allAvailable) + " err 0" == Self.line("each all:"))
        #expect("each large:" + visits(.allLarge) + " err 0" == Self.line("each large:"))
        #expect("each 8-bit:" + visits(IconSelector(rawValue: 0x0404_0404)) + " err 0" == Self.line("each 8-bit:"))
        try suite.setLabel(3)
        #expect(throws: MacError.parameter) { try suite.setLabel(8) }
        #expect(suite.label == 3)
    }

    @Test func labels() throws {
        for number: Int16 in 0 ... 7 {
            let (color, name) = try IconLabel.label(number)
            let expected = String(format: "label %d err 0 color %04x %04x %04x name ", number, color.red, color.green, color.blue) + name
            #expect(Self.line("label \(number) err") == expected)
        }
        #expect(throws: MacError.parameter) { try IconLabel.label(8) }
    }

    // MARK: Plotting

    @Test(arguments: [
        ("32", rect(0, 0, 32, 32), IconAlignment.none, IconTransform.none, "suite"),
        ("16", rect(0, 0, 16, 16), .none, .none, "suite"),
        ("48", rect(0, 0, 48, 48), .none, .none, "suite"),
        ("24", rect(0, 0, 24, 24), .none, .none, "suite"),
        ("40x20 none", rect(4, 4, 24, 44), .none, .none, "suite"),
        ("48x40 center", rect(0, 0, 40, 48), .absoluteCenter, .none, "suite"),
        ("48x40 topleft", rect(0, 0, 40, 48), IconAlignment(rawValue: 10), .none, "suite"),
        ("48x40 bottomright", rect(0, 0, 40, 48), IconAlignment(rawValue: 15), .none, "suite"),
        ("20x16 center", rect(2, 2, 18, 22), .absoluteCenter, .none, "suite"),
        ("48x40 vcenter", rect(0, 0, 40, 48), .verticalCenter, .none, "suite"),
        ("40x48 left", rect(0, 0, 48, 40), .left, .none, "suite"),
        ("37x35 center", rect(1, 2, 36, 39), .absoluteCenter, .none, "suite"),
        ("offline offset", rect(3, 5, 35, 37), .none, .offline, "suite"),
        ("open offset", rect(3, 5, 35, 37), .none, .open, "suite"),
        ("disabled", rect(0, 0, 32, 32), .none, .disabled, "suite"),
        ("offline", rect(0, 0, 32, 32), .none, .offline, "suite"),
        ("open", rect(0, 0, 32, 32), .none, .open, "suite"),
        ("selected", rect(0, 0, 32, 32), .none, .selected, "suite"),
        ("label3", rect(0, 0, 32, 32), .none, .label(3), "suite"),
        ("selected open", rect(0, 0, 32, 32), .none, IconTransform(rawValue: 0x4003), "suite"),
        ("1-bit 32", rect(0, 0, 32, 32), .none, .none, "large"),
        ("1-bit 16", rect(0, 0, 16, 16), .none, .none, "large"),
        ("1-bit selected", rect(0, 0, 32, 32), .none, .selected, "large"),
        ("1-bit disabled", rect(0, 0, 32, 32), .none, .disabled, "large"),
        ("small-only 32", rect(0, 0, 32, 32), .none, .none, "small"),
    ])
    func plotSuite(label: String, rect: Rect, alignment: IconAlignment, transform: IconTransform, which: String) throws {
        let members = which == "suite" ? Self.suite : which == "large" ? Self.largeOnly : Self.smallOnly
        let plot = IconDrawing.plot(in: rect, alignment: alignment, transform: transform, data: Self.data(members))
        let expected = try #require(Self.block("suite \(label) err 0"))
        let ours = Self.dump("suite \(label) err 0", Self.canvas(plot))
        #expect(ours == expected)
        Self.show(ours, expected)
    }

    @Test func plotIconHandles() throws {
        // 10.5.8's QuickDraw PlotIcon draws a 32 by 32 icon 33 by 33, and
        // stretches by no nearest-pixel rule; ours stretches as the suites do.
        withKnownIssue("PlotIcon's stretching on 10.5.8") {
            let opaque = IconDrawing.plot(icon: Self.iconHandle, in: Self.rect(0, 0, 32, 32), isOpaque: true)
            #expect(Self.dump("PlotIcon 32", Self.canvas(opaque)) == Self.block("PlotIcon 32"))
            let stretched = IconDrawing.plot(icon: Self.iconHandle, in: Self.rect(0, 0, 24, 48), isOpaque: true)
            #expect(Self.dump("PlotIcon 48x24", Self.canvas(stretched)) == Self.block("PlotIcon 48x24"))
        }
        let handle = IconDrawing.plot(icon: Self.iconHandle, in: Self.rect(0, 0, 32, 32))
        #expect(Self.dump("PlotIconHandle 32 err 0", Self.canvas(handle)) == Self.block("PlotIconHandle 32 err 0"))
        let selected = IconDrawing.plot(icon: Self.iconHandle, in: Self.rect(0, 0, 40, 48), alignment: .absoluteCenter, transform: .selected)
        #expect(Self.dump("PlotIconHandle center selected err 0", Self.canvas(selected)) == Self.block("PlotIconHandle center selected err 0"))
    }

    @Test func getterIsAskedInOrder() throws {
        var asked: [String] = []
        let data: IconDrawing.Data = { type in
            let member = Self.suite[type]
            asked.append("get \(type)\(member == nil ? "-" : "")")
            return member
        }
        let plot = IconDrawing.plot(in: Self.rect(0, 0, 32, 32), data: data)
        #expect("method plot: " + asked.joined(separator: " ") + " err 0" == Self.line("method plot:"))
        #expect(Self.dump("method 32", Self.canvas(plot)) == Self.block("method 32"))
        asked = []
        _ = IconDrawing.plot(in: Self.rect(0, 0, 16, 16), data: data)
        #expect("method 16: " + asked.joined(separator: " ") + " err 0" == Self.line("method 16:"))
        asked = []
        let inside = IconDrawing.contains(Point(v: 5, h: 5), iconRect: Self.rect(0, 0, 32, 32), data: data)
        #expect(inside)
        #expect(Self.line("method pt:")?.hasPrefix("method pt: " + asked.joined(separator: " ") + " -> 1") == true)
    }

    @Test func labelTransforms() throws {
        let stripes: [UInt8] = [0x00, 0xFF, 0x23, 0x05, 0xD8, 0xE3, 0xF8, 0x2A]
        let members: [GraphiteCore.FourCharCode: [UInt8]] = [
            "ICN#": [UInt8](repeating: 0, count: 128) + [UInt8](repeating: 0xFF, count: 128),
            "icl8": (0 ..< 1024).map { stripes[($0 % 32) / 4] },
        ]
        func row(_ transform: IconTransform, label: Int16 = 0) -> String {
            let pixels = Self.canvas(IconDrawing.plot(in: Self.rect(0, 0, 32, 32), transform: transform, label: label, data: Self.data(members)))
            return (0 ..< 8).map { String(format: " %06x", pixels[48 + $0 * 4 + 1]) }.joined()
        }
        for raw: Int16 in [0, 0x100, 0x200, 0x300, 0x400, 0x500, 0x600, 0x700, 0x4200, 0x0601, 0x0402, 0x0103] {
            let heading = String(format: "label transform %04x err 0:", raw)
            #expect(heading + row(IconTransform(rawValue: raw)) == Self.line(heading))
        }
        #expect("suite label 2:" + row(.none, label: 2) == Self.line("suite label 2:"))
        #expect("suite label 2 with label 5:" + row(.label(5), label: 2) == Self.line("suite label 2 with label 5:"))
    }

    // MARK: Hit testing

    @Test func pointsAndRectangles() throws {
        let data = Self.data(Self.suite)
        let points: [(Int16, Int16)] = [(5, 5), (5, 25), (10, 25), (1, 1), (2, 2), (29, 29), (30, 30), (13, 2), (14, 1), (-1, 5)]
        for (v, h) in points {
            let point = Point(v: v, h: h)
            func hit(_ rect: Rect, _ alignment: IconAlignment = .none) -> Int { IconDrawing.contains(point, iconRect: rect, alignment: alignment, data: data) ? 1 : 0 }
            let line = "pt \(v),\(h) in 32 \(hit(Self.rect(0, 0, 32, 32))) in 16 \(hit(Self.rect(0, 0, 16, 16))) in 48x40 center \(hit(Self.rect(0, 0, 40, 48), .absoluteCenter))"
            #expect(Self.line("pt \(v),\(h) ") == line)
        }
        let tests = [Self.rect(0, 0, 2, 2), Self.rect(0, 22, 9, 32), Self.rect(0, 21, 3, 23), Self.rect(30, 30, 40, 40), Self.rect(10, 10, 11, 11), Self.rect(14, 0, 16, 4)]
        for test in tests {
            func hit(_ rect: Rect) -> Int { IconDrawing.intersects(test, iconRect: rect, data: data) ? 1 : 0 }
            let heading = "rect \(test.top) \(test.left) \(test.bottom) \(test.right) "
            #expect(Self.line(heading) == heading + "in 32 \(hit(Self.rect(0, 0, 32, 32))) in 16 \(hit(Self.rect(0, 0, 16, 16)))")
        }
    }

    private static func regionDump(_ label: String, _ region: Region) -> [String] {
        let bounds = region.bounds
        var block = ["\(label) bounds \(bounds.top) \(bounds.left) \(bounds.bottom) \(bounds.right)"]
        for v in bounds.top ..< bounds.bottom {
            block.append("  " + String((bounds.left ..< bounds.right).map { region.contains(Point(v: v, h: $0)) ? "#" : "." }))
        }
        return block
    }

    @Test(arguments: [
        ("rgn 32", rect(0, 0, 32, 32), IconAlignment.none, "suite"),
        ("rgn 16", rect(0, 0, 16, 16), .none, "suite"),
        ("rgn 48x40 center", rect(0, 0, 40, 48), .absoluteCenter, "suite"),
        ("rgn 24", rect(0, 0, 24, 24), .none, "suite"),
        ("rgn small-only 32", rect(0, 0, 32, 32), .none, "small"),
        ("IconIDToRgn 129", rect(0, 0, 32, 32), .none, "large"),
    ])
    func regions(label: String, rect: Rect, alignment: IconAlignment, which: String) throws {
        let members = which == "suite" ? Self.suite : which == "large" ? Self.largeOnly : Self.smallOnly
        let region = try #require(IconDrawing.region(iconRect: rect, alignment: alignment, data: Self.data(members)))
        Self.show(Self.regionDump(label, region), Self.regionBlock(label))
        #expect(Self.regionDump(label, region) == Self.regionBlock(label))
    }

    // MARK: Families

    private static func elements(_ label: String, _ family: IconFamily) -> String {
        let bytes = family.icnsBytes
        return "\(label) size \(bytes.count) header icns \(bytes.count):" + family.orderedTypes.map { " \($0) \(family.members[$0]!.count + 8)" }.joined()
    }

    private static func sum(_ bytes: [UInt8]) -> UInt32 {
        bytes.reduce(UInt32(0)) { $0 &* 31 &+ UInt32($1) }
    }

    @Test func familiesFromSuites() throws {
        func family(_ selector: IconSelector) -> IconFamily {
            var family = IconFamily()
            for (type, bit) in IconKind.suiteTypes where selector.contains(bit) {
                family.setData(Self.suite[type], for: type)
            }
            return family
        }
        var whole = family(.allAvailable)
        #expect(Self.elements("family", whole) == Self.line("family size"))
        #expect(Self.elements("family large", family(.allLarge)) == Self.line("family large size"))
        #expect(Self.elements("family small 8", family(.small8Bit)) == Self.line("family small 8 size"))
        for type: GraphiteCore.FourCharCode in ["ICN#", "icl8", "icl4", "ics#", "ics8", "il32", "l8mk", "is32", "it32", "ICON", "abcd"] {
            let line = try #require(Self.lines.first { $0.hasPrefix("get \(type) err") && $0.contains(" sum ") })
            do {
                let bytes = try whole.data(for: type)
                #expect(line == "get \(type) err 0 size \(bytes.count) sum \(Self.sum(bytes))")
            } catch {
                #expect(line == "get \(type) err \(error.code) size 0 sum 0")
            }
        }

        var rgb = [UInt8](repeating: 0, count: 4096), mask = [UInt8](repeating: 0, count: 1024)
        for y in 0 ..< 32 {
            for x in 0 ..< 32 {
                rgb[(y * 32 + x) * 4 ..< (y * 32 + x) * 4 + 4] = [0xFF, UInt8(x * 8), 0x40, (y / 4) % 2 == 1 ? 0xC0 : 0x10]
                mask[y * 32 + x] = Self.largeMask(x, y) ? UInt8(0x80 + x * 4) : 0
            }
        }
        whole.setData(rgb, for: "il32")
        whole.setData(mask, for: "l8mk")
        #expect(Self.elements("family with il32", whole) == Self.line("family with il32"))
        let packed = try #require(whole.members["il32"])
        #expect("il32 packed " + packed.map { String(format: "%02x", $0) }.joined() == Self.line("il32 packed "))
        let back = try whole.data(for: "il32")
        #expect(back.count == 4096 && back[0] == 0 && Array(back[1 ..< 4]) == Array(rgb[1 ..< 4]))
        #expect(try whole.data(for: "l8mk") == mask)

        whole.setData([UInt8](repeating: 0, count: 10), for: "is32")
        #expect(Self.elements("family after short", whole) == Self.line("family after short"))
        whole.setData([UInt8](repeating: 0xAA, count: 256), for: "ICN#")
        #expect(Self.elements("family replaced", whole) == Self.line("family replaced"))
        whole.setData(nil, for: "ICN#")
        #expect(Self.elements("family set nil", whole) == Self.line("family set nil"))
        whole.setData([], for: "ICN#")
        #expect(Self.elements("family set empty", whole) == Self.line("family set empty"))

        var flat = IconFamily()
        flat.setData([UInt8](repeating: 0x33, count: 4096), for: "il32")
        #expect(Self.elements("flat family", flat) == Self.line("flat family"))
        #expect("flat packed " + flat.members["il32"]!.map { String(format: "%02x", $0) }.joined() == Self.line("flat packed "))

        var mixed = IconFamily()
        let pixels = (0 ..< 256).flatMap { i -> [UInt8] in [0, UInt8(i), i % 3 != 0 ? 0x55 : UInt8(i), 0x77] }
        mixed.setData(pixels, for: "is32")
        #expect(Self.elements("mixed family", mixed) == Self.line("mixed family"))
        #expect("mixed packed " + mixed.members["is32"]!.map { String(format: "%02x", $0) }.joined() == Self.line("mixed packed "))
    }

    // MARK: Icon Services

    @Test func iconRefCounting() throws {
        let registry = IconRegistry()
        var family = IconFamily()
        family.setData(Self.suite["ICN#"], for: "ICN#")
        let reference = registry.register(family, creator: "Prby", type: "tst1")
        #expect(try registry.owners(reference) == 1)
        let again = registry.reference(creator: "Prby", type: "tst1")
        #expect(again === reference)
        #expect(try registry.owners(reference) == 2)
        try registry.acquire(reference)
        #expect(try registry.owners(reference) == 3)
        try registry.release(reference)
        #expect(try registry.owners(reference) == 2)
        let generic = registry.reference(creator: "Prby", type: "none")
        #expect(generic !== reference)
        // "register again err 0 same 0 owners 1": a new IconRef, and the old
        // one loses the registration's owner until the new one is gone.
        let replacement = registry.register(family, creator: "Prby", type: "tst1")
        #expect(replacement !== reference)
        #expect(try registry.owners(reference) == 1)
        try registry.release(replacement)
        #expect(registry.isRegistered(creator: "Prby", type: "tst1"))

        let (open, openTransform) = try registry.variant(of: reference, kind: "open")
        #expect(open === reference && openTransform.rawValue == 3)
        let (drop, dropTransform) = try registry.variant(of: reference, kind: "drop")
        #expect(drop === reference && dropTransform.rawValue == 16384)
        let (tile, _) = try registry.variant(of: reference, kind: "tile")
        #expect(tile !== reference)

        var small = IconFamily()
        small.setData(Self.suite["ics#"], for: "ics#")
        let foreground = registry.register(small, creator: "Prby", type: "tst2")
        let before = try registry.owners(reference)
        let composite = try registry.composite(background: reference, foreground: foreground)
        #expect(composite.composite?.background === reference && composite.composite?.foreground === foreground)
        #expect(try registry.owners(reference) == before + 1)
        try registry.override(reference, with: small)
        #expect(reference.sizes(.allAvailable).rawValue == 0x100)
        try registry.removeOverride(reference)
        try registry.removeOverride(reference)
        #expect(reference.sizes(.allAvailable).rawValue == 0x1)
        #expect(throws: MacError.noSuchIcon) { try registry.update(reference) }

        try registry.unregister(creator: "Prby", type: "tst1")
        #expect(throws: MacError.invalidIconRef) { try registry.owners(reference) }
        #expect(throws: MacError.noSuchIcon) { try registry.unregister(creator: "Prby", type: "tst1") }
        #expect(throws: MacError.invalidIconRef) { try registry.release(reference) }
    }

    @Test func iconRefPlots32BitData() throws {
        // The family the probe registers: the suite's members less ICN#, a
        // short is32, and the il32 and l8mk above.
        var family = IconFamily()
        for type: GraphiteCore.FourCharCode in ["ics#", "ics8", "icl4", "icl8"] { family.setData(Self.suite[type], for: type) }
        var rgb = [UInt8](repeating: 0, count: 4096), mask = [UInt8](repeating: 0, count: 1024)
        for y in 0 ..< 32 {
            for x in 0 ..< 32 {
                rgb[(y * 32 + x) * 4 ..< (y * 32 + x) * 4 + 4] = [0xFF, UInt8(x * 8), 0x40, (y / 4) % 2 == 1 ? 0xC0 : 0x10]
                mask[y * 32 + x] = Self.largeMask(x, y) ? UInt8(0x80 + x * 4) : 0
            }
        }
        family.setData(rgb, for: "il32")
        family.setData(mask, for: "l8mk")
        family.setData([UInt8](repeating: 0, count: 10), for: "is32")
        #expect(Self.elements("ref family", family) == Self.line("ref family size"))
        let reference = IconRegistry().register(family, creator: "Prby", type: "tst1")
        #expect(String(format: "sizes err 0 %08x", reference.sizes(.allAvailable).rawValue) == Self.line("sizes err"))
        #expect(String(format: "sizes large err 0 %08x", reference.sizes(.allLarge).rawValue) == Self.line("sizes large err"))
        #expect(reference.isMaskEmpty == false)
        for (label, rect, alignment) in [("32", Self.rect(0, 0, 32, 32), IconAlignment.none), ("48x40 center", Self.rect(0, 0, 40, 48), .absoluteCenter)] {
            let plot = IconDrawing.plot(in: rect, alignment: alignment) { reference.member($0) }
            Self.show(Self.dump("ref \(label) err 0", Self.canvas(plot)), Self.block("ref \(label) err 0"))
            #expect(Self.dump("ref \(label) err 0", Self.canvas(plot)) == Self.block("ref \(label) err 0"))
        }
    }
}
