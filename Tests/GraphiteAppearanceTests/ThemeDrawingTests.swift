import Foundation
import Testing
import GraphiteCore
import Graphite2D
@testable import GraphiteAppearance

// The theme's drawing is plain shapes, not Aqua's artwork; these check that
// it stays within what Mac OS X 10.5.8 drew over, and draws wherever that did
// (the "draw" lines of ReferenceTests/Carbon/Appearance-macos-10.5.8-ppc.txt).
@Suite struct ThemeDrawingTests {

    private static let lines: [String] = {
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        let data = try! Data(contentsOf: root.appendingPathComponent("ReferenceTests/Carbon/Appearance-macos-10.5.8-ppc.txt"))
        return String(decoding: data, as: UTF8.self).split(separator: "\n").map(String.init)
    }()

    /// The captured draw lines with a label, in order: the area drawn, or
    /// nil for nothing.
    private static func drawn(_ label: String) -> [Rect?] {
        lines.filter { $0.hasPrefix("draw \(label) err ") }.map { line in
            guard let at = line.range(of: " in ") else { return nil }
            let n = line[at.upperBound...].split(separator: " ").prefix(4).map { Int16($0)! }
            return Rect(top: n[0], left: n[1], bottom: n[2], right: n[3])
        }
    }

    /// What the fills cover, within the probe's 320 by 240 world.
    private static func bounds(_ fills: [ThemeFill]) -> Rect? {
        let all = fills.reduce(Region()) { $0.union($1.region) }.intersection(Region(rect: Rect(top: 0, left: 0, bottom: 240, right: 320)))
        return all.isEmpty ? nil : all.bounds
    }

    private static func check(_ label: String, _ fills: [ThemeFill], _ captured: Rect?) -> String? {
        let mine = bounds(fills)
        switch (mine, captured) {
        case (nil, nil): return nil
        case (let mine?, let theirs?):
            let inside = mine.top >= theirs.top && mine.left >= theirs.left && mine.bottom <= theirs.bottom && mine.right <= theirs.right
            return inside ? nil : "\(label): drew \(mine), the Mac \(theirs)"
        default: return "\(label): drew \(String(describing: mine)), the Mac \(String(describing: captured))"
        }
    }

    @Test func buttons() {
        let sizes = [Rect(top: 20, left: 30, bottom: 40, right: 110), Rect(top: 20, left: 30, bottom: 70, right: 130), Rect(top: 20, left: 30, bottom: 30, right: 45)]
        var problems: [String] = []
        for kind in ThemeButtonKind.allCases {
            let captured = Self.drawn("button \(kind.rawValue) size")
            for (size, bounds) in sizes.enumerated() where size < captured.count {
                let fills = ThemeDrawing.button(ThemeButton(kind: kind, bounds: bounds), state: .active)
                if let problem = Self.check("button \(kind.rawValue) size \(size)", fills, captured[size]) { problems.append(problem) }
            }
        }
        #expect(problems.isEmpty, Comment(rawValue: problems.joined(separator: "\n")))
    }

    @Test func pieces() {
        let r = Rect(top: 40, left: 50, bottom: 100, right: 200)
        let cases: [(String, ThemePiece, Rect)] = [
            ("window header", .windowHeader, r), ("list header", .windowListViewHeader, r), ("placard", .placard, r),
            ("edit frame", .editTextFrame, r), ("list frame", .listBoxFrame, r), ("focus rect", .focusRect, r),
            ("primary group", .primaryGroup, r), ("secondary group", .secondaryGroup, r),
            ("separator", .separator, Rect(top: 40, left: 50, bottom: 42, right: 200)), ("separator tall", .separator, Rect(top: 40, left: 50, bottom: 100, right: 52)),
            ("separator thick", .separator, r), ("modeless frame", .modelessDialogFrame, r),
            ("well", .genericWell(filled: false), r), ("well filled", .genericWell(filled: true), r), ("tab pane", .tabPane, r), ("tick", .tickMark, r),
            ("menu bar", .menuBarBackground, r), ("menu separator", .menuSeparator, r),
        ]
        var problems: [String] = []
        for (label, piece, rect) in cases {
            if let problem = Self.check(label, ThemeDrawing.piece(piece, in: rect, state: .active), Self.drawn(label).first ?? nil) { problems.append(problem) }
        }
        let item = Rect(top: 60, left: 50, bottom: 78, right: 200)
        if let problem = Self.check("menu item", ThemeDrawing.menuItem(item, isSelected: false), nil) { problems.append(problem) }
        if let problem = Self.check("menu item selected", ThemeDrawing.menuItem(item, isSelected: true), Self.drawn("menu item selected").first ?? nil) { problems.append(problem) }
        if let problem = Self.check("focus region", ThemeDrawing.focusRegion(Region(rect: r)), Self.drawn("focus region").first ?? nil) { problems.append(problem) }
        for index in 0 ..< 1 {
            if let problem = Self.check("chasing arrows", ThemeDrawing.chasingArrows(in: r, index: UInt32(index), state: .active), Self.drawn("chasing arrows")[index]) { problems.append(problem) }
        }
        for orientation in 0 ..< 4 {
            for size in 0 ..< 4 {
                let label = "popup arrow \(orientation) \(size)"
                let fills = ThemeDrawing.popupArrow(in: r, orientation: UInt16(orientation), size: UInt16(size), state: .active)
                if let problem = Self.check(label, fills, Self.drawn(label).first ?? nil) { problems.append(problem) }
            }
        }
        #expect(problems.isEmpty, Comment(rawValue: problems.joined(separator: "\n")))
    }

    @Test func windows() throws {
        let content = Rect(top: 60, left: 40, bottom: 200, right: 260)
        let all: ThemeWindowAttributes = [.grow, .fullZoom, .closeBox, .collapseBox, .titleText]
        var problems: [String] = []
        for t: UInt16 in [0, 2, 3, 4, 8, 9, 10, 11] {
            let window = ThemeWindow(type: ThemeWindowType(rawValue: t)!, content: content, attributes: all, titleWidth: 80)
            let fills = try ThemeDrawing.window(window, state: .active)
            if let problem = Self.check("window \(t)", fills, Self.drawn("window \(t)").first ?? nil) { problems.append(problem) }
        }
        #expect(problems.isEmpty, Comment(rawValue: problems.joined(separator: "\n")))
    }

    @Test func tracks() {
        // The capture's track cases, as AppearanceCaptureTests has them, by
        // the bounds their draw lines give.
        let cases: [(Int, ThemeTrack)] = [
            (0, ThemeTrack(kind: .scrollBar, bounds: Rect(top: 20, left: 30, bottom: 220, right: 45), maximum: 100, attributes: .showThumb)),
            (5, ThemeTrack(kind: .scrollBar, bounds: Rect(top: 20, left: 30, bottom: 35, right: 230), maximum: 100, value: 50, attributes: [.showThumb, .horizontal], viewSize: 30)),
            (10, ThemeTrack(kind: .scrollBarSmall, bounds: Rect(top: 20, left: 30, bottom: 220, right: 41), maximum: 100, value: 50, attributes: .showThumb, viewSize: 30)),
            (22, ThemeTrack(kind: .progressBar, bounds: Rect(top: 20, left: 30, bottom: 32, right: 230), maximum: 100, value: 50, attributes: .horizontal)),
            (23, ThemeTrack(kind: .progressBarLarge, bounds: Rect(top: 20, left: 30, bottom: 36, right: 230), maximum: 100, value: 50, attributes: .horizontal)),
        ]
        var problems: [String] = []
        for (index, track) in cases {
            if let problem = Self.check("track \(index)", ThemeDrawing.track(track, state: .active), Self.drawn("track \(index)").first ?? nil) { problems.append(problem) }
        }
        #expect(problems.isEmpty, Comment(rawValue: problems.joined(separator: "\n")))
    }

    /// A progress bar's done part.
    private static func done(_ bounds: Rect, _ minimum: Int32, _ maximum: Int32, _ value: Int32,
                             _ attributes: ThemeTrackAttributes = .horizontal) -> Rect? {
        ThemeDrawing.track(ThemeTrack(kind: .progressBar, bounds: bounds, minimum: minimum, maximum: maximum, value: value,
                                      attributes: attributes), state: .active).last?.region.bounds
    }

    @Test func aProgressBarsValuesCanBeAnyInt32() {
        // The length times the value, and then the range, pass 32 bits.
        let bar = Rect(top: 20, left: 30, bottom: 32, right: 232)
        #expect(Self.done(bar, 0, 100, 50) == Rect(top: 21, left: 31, bottom: 31, right: 131))
        #expect(Self.done(bar, 0, 2_000_000_000, 1_000_000_000) == Rect(top: 21, left: 31, bottom: 31, right: 131))
        #expect(Self.done(bar, .min, .max, 0) == Rect(top: 21, left: 31, bottom: 31, right: 131))
        #expect(Self.done(bar, .min, .max, .max) == Rect(top: 21, left: 31, bottom: 31, right: 231))
        #expect(Self.done(Rect(top: 20, left: 30, bottom: 222, right: 42), 0, 2_000_000_000, 1_000_000_000, [])
            == Rect(top: 121, left: 31, bottom: 221, right: 41))
    }

    @Test func aProgressBarCanBeWiderThanAnInt16() {
        let bar = Rect(top: 20, left: -30001, bottom: 32, right: 30001)
        #expect(Self.done(bar, 0, 100, 50) == Rect(top: 21, left: -30000, bottom: 31, right: 0))
        #expect(Self.done(bar, 0, 100, 100) == Rect(top: 21, left: -30000, bottom: 31, right: 30000))
    }

    @Test func portFills() throws {
        let port = Port(pixels: PixelBuffer(bounds: Rect(top: 0, left: 0, bottom: 20, right: 20), format: try #require(PixelFormat(depth: 32))))
        port.eraseAll()
        port.draw([ThemeFill(Rect(top: 2, left: 2, bottom: 5, right: 5), .black)])
        #expect(port.pixels?.color(at: Point(v: 3, h: 3)) == .black)
        #expect(port.pixels?.color(at: Point(v: 6, h: 6)) == .white)
    }
}
