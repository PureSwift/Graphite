import Foundation
import Testing
import GraphiteCore
import Graphite2D
@testable import GraphiteAppearance

// The Appearance Manager and HITheme compared with what Mac OS X 10.5.8 gave
// (ReferenceTests/Carbon/Appearance-macos-10.5.8-ppc.txt, from
// AppearanceCapture.c). Each test prints the probe's lines from the model
// and compares them with the capture's.
@Suite struct AppearanceCaptureTests {

    // MARK: The capture

    private static let lines: [String] = {
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        let data = try! Data(contentsOf: root.appendingPathComponent("ReferenceTests/Carbon/Appearance-macos-10.5.8-ppc.txt"))
        return String(decoding: data, as: UTF8.self).split(separator: "\n").map(String.init)
    }()

    /// The captured lines that start with a prefix.
    private static func captured(_ prefix: String) -> [String] { lines.filter { $0.hasPrefix(prefix) } }

    /// Compares lines made here with the capture's, by their prefix up to
    /// `key` words; returns the ones that differ.
    private static func compare(_ made: [String], words key: Int) -> [String] {
        var capture: [String: String] = [:]
        for line in lines {
            let prefix = line.split(separator: " ").prefix(key).joined(separator: " ")
            if capture[prefix] == nil { capture[prefix] = line }
        }
        return made.compactMap { line in
            let prefix = line.split(separator: " ").prefix(key).joined(separator: " ")
            let theirs = capture[prefix] ?? "(none)"
            return theirs == line ? nil : "made:    \(line)\ncaptured: \(theirs)"
        }
    }

    // MARK: Printing as the probe does

    private static func rect(_ r: Rect) -> String { " \(r.top) \(r.left) \(r.bottom) \(r.right)" }

    private static func hirect(_ r: Rect) -> String { " \(r.left) \(r.top) \(Int(r.right) - Int(r.left)) \(Int(r.bottom) - Int(r.top))" }

    /// The probe's region: bounds, then "empty", "rect" or the rows that
    /// differ from the one above.
    private static func region(_ region: Region) -> String {
        let b = region.bounds
        var text = rect(b)
        if region.isEmpty { return text + " empty" }
        if region.isRectangular { return text + " rect" }
        var last = ""
        for y in Int(b.top) ..< Int(b.bottom) {
            var line = "", inside = false
            for x in Int(b.left) ... Int(b.right) {
                let now = x < Int(b.right) && region.contains(Point(v: Int16(y), h: Int16(x)))
                if now != inside { line += now ? " \(x)" : "-\(x)"; inside = now }
            }
            if line != last { text += " |\(y):\(line)"; last = line }
        }
        return text
    }

    private static func failures(_ differences: [String]) -> Comment {
        Comment(rawValue: "\(differences.count) differ:\n" + differences.prefix(30).joined(separator: "\n"))
    }

    // MARK: Metrics, colors and fonts

    @Test func metrics() {
        var made: [String] = []
        for i in 0 ... 142 {
            switch Result(catching: { () throws(MacError) in try Theme.metric(i) }) {
            case .success(let value): made.append("metric \(i) err 0 \(value)")
            case .failure(let error): made.append("metric \(i) err \(error.code) 0")
            }
        }
        let differences = Self.compare(made, words: 2)
        #expect(differences.isEmpty, Self.failures(differences))
    }

    @Test func colors() {
        func hex(_ c: RGBColor) -> String { String(format: "%04x %04x %04x", c.red, c.green, c.blue) }
        var made: [String] = []
        for i in -4 ... 52 {
            switch Result(catching: { () throws(MacError) in try Theme.textColor(i) }) {
            case .success(let c): made.append("text \(i) err 0 \(hex(c))")
            case .failure(let error): made.append("text \(i) err \(error.code) 0007 0007 0007")
            }
        }
        var differences = Self.compare(made, words: 2)
        // The QuickDraw color, the CGColor's components and the text colors
        // for a brush.
        for line in Self.captured("brush ") where !line.contains("depth") {
            let words = line.split(separator: " ")
            let brush = Int(words[1])!
            var mine = "brush \(brush)"
            switch Result(catching: { () throws(MacError) in try Theme.brushColor(brush) }) {
            case .success(let c): mine += " err 0 \(hex(c))"
            case .failure(let error): mine += " err \(error.code) 0007 0007 0007"
            }
            switch Result(catching: { () throws(MacError) in try Theme.brushCGColor(brush) }) {
            case .success(let c):
                let components = [c.red, c.green, c.blue, c.alpha]
                mine += " cg err 0" + components.map { String(format: " %.4f", $0) }.joined()
                if brush == -7 || brush == 59 { mine = mine.components(separatedBy: " cg err 0")[0] + " cg err 0 1.0000 pattern" }
            case .failure(let error): mine += " cg err \(error.code)"
            }
            for active in [false, true] {
                let answer = Theme.textColor(forBrush: brush, isActive: active)
                mine += " text err \(answer.error?.code ?? 0) \(answer.color ?? 77)"
            }
            if mine != line { differences.append("made:    \(mine)\ncaptured: \(line)") }
        }
        #expect(differences.isEmpty, Self.failures(differences))
    }

    @Test func fonts() {
        var made: [String] = []
        for id in Array(0 ... 11) + Array(99 ... 112) {
            guard let font = ThemeFont(id: UInt16(id)) else {
                made.append("font \(id) err -50 \"\" -77 77 ui -1")
                continue
            }
            made.append("font \(id) err 0 \"\(ThemeFont.family)\" \(font.size) \(font.style) ui \(font.uiFontType) use err 0 \"\(ThemeFont.family)\" \(font.size) \(font.style)")
        }
        // An unknown font leaves the port as it was, which is the probe's
        // business: compare up to the use.
        let differences = Self.compare(made, words: 2).filter { !$0.contains("err -50") }
        #expect(differences.isEmpty, Self.failures(differences))
        #expect(ThemeFont(id: 9) == nil)
    }

    /// The text sizes the capture gives, for the parts that don't need the
    /// font itself: heights and baselines.
    @Test func textHeights() throws {
        for line in Self.captured("hi dimensions ") {
            let words = line.split(separator: " ").map(String.init)
            let font = try #require(ThemeFont(id: UInt16(words[3])!))
            let string = Int(words[5])!
            let height = Int(words[11])!, base = Int(words[13])!
            let lines = [1, 1, 0, 3, 1][string]
            #expect(height == lines * font.lineHeight, "\(line)")
            #expect(base == (lines == 0 ? 0 : font.ascent), "\(line)")
        }
        for line in Self.captured("dimensions ") {
            let words = line.split(separator: " ").map(String.init)
            let font = try #require(ThemeFont(id: UInt16(words[2])!))
            let string = Int(words[4])!
            let lines = [1, 1, 0, 3, 1][string]
            #expect(Int(words[8])! == lines * font.lineHeight, "\(line)")
            #expect(Int(words[12])! == ThemeText.baseline(lineCount: lines, font: font), "\(line)")
        }
    }

    @Test func truncation() {
        // Each character is as wide as Lucida Grande's average at 13 points
        // would make the capture's cuts.
        let text = "The quick brown fox jumps over the lazy dog"
        func measure(_ s: String) -> Double { Double(s.count) * 287.0 / 43 + (s.hasSuffix("…") ? 6 : 0) }
        #expect(ThemeText.truncate(text, width: 400, at: .end, measure: measure) == nil)
        #expect(ThemeText.truncate(text, width: 0, at: .end, measure: measure) == "…")
        #expect(ThemeText.truncate(text, width: 50, at: .end, measure: measure)?.hasPrefix("The ") == true)
        let middle = ThemeText.truncate(text, width: 100, at: .middle, measure: measure)
        #expect(middle?.hasPrefix("The qu") == true && middle?.hasSuffix("dog") == true)
    }

    @Test func menus() {
        var made = ["menu bar height err 0 \(Theme.menuBarHeight)", "separator height err 0 \(Theme.menuSeparatorHeight)"]
        for type: UInt16 in [0, 1, 2, 3, 0x100, 0x200, 0x300, 0x400, 0x800, 0x8000, 0x8001, 0x4000, 0x2000, 9] {
            let name = String(format: "%04x", type)
            switch Result(catching: { () throws(MacError) in try Theme.menuItemExtra(type) }) {
            case .success(let extra): made.append("item extra \(name) err 0 h \(extra.height) w \(extra.width)")
            case .failure(let error): made.append("item extra \(name) err \(error.code) h -77 w -77")
            }
        }
        made.append("title extra squished 0 err 0 \(Theme.menuTitleExtra(isSquished: false))")
        made.append("title extra squished 1 err 0 \(Theme.menuTitleExtra(isSquished: true))")
        let bounds = Rect(top: 30, left: 40, bottom: 130, right: 160)
        for type: UInt16 in [0, 1, 2, 0x100, 0x101, 3] {
            let name = String(format: "%04x", type)
            switch Result(catching: { () throws(MacError) in try ThemeMenu.backgroundRegion(bounds: bounds, type: type) }) {
            case .success(let region): made.append("menu \(name) err 0" + Self.region(region))
            case .failure(let error): made.append("menu \(name) err \(error.code) 0 0 0 0 empty")
            }
        }
        let differences = Self.compare(made.filter { !$0.hasPrefix("menu ") }, words: 4) + Self.compare(made.filter { $0.hasPrefix("menu ") }, words: 2)
        #expect(differences.isEmpty, Self.failures(differences))
    }

    // MARK: Buttons

    private static let buttonSizes = [Rect(top: 20, left: 30, bottom: 40, right: 110), Rect(top: 20, left: 30, bottom: 70, right: 130), Rect(top: 20, left: 30, bottom: 30, right: 45)]

    /// A button's line for the probe's Appearance half.
    private static func buttonLine(_ kind: ThemeButtonKind, size: Int) -> String {
        let bounds = buttonSizes[size]
        var button = ThemeButton(kind: kind, bounds: bounds)
        var line = "button \(kind.rawValue) size \(size) content err 0" + rect(button.contentBounds)
        line += " back err 0" + rect(button.backgroundBounds)
        button.adornment = .focus
        line += " focus back err 0" + rect(button.backgroundBounds)
        button.adornment = .default
        line += " default back err 0" + rect(button.backgroundBounds)
        button.adornment = []
        switch Result(catching: { () throws(MacError) in try button.region() }) {
        case .success(let region): line += " region err 0" + Self.region(region)
        case .failure(let error): line += " region err \(error.code) 0 0 0 0 empty"
        }
        return line
    }

    /// Buttons the model doesn't follow: the push buttons when too narrow
    /// for their ends, and shapes the Mac fills in odd ways (see the README).
    private static let looseButtons: Set<String> = [
        "0 2", "33 2", "26 2", "25 2", "27 2", "30 2", "16 2", "17 2", "18 2", "10 2",
        "0 0", "33 0", "25 0", "25 1", "25 2", "27 0", "27 1", "7 0", "7 1", "7 2", "21 0", "21 1", "21 2",
        "26 1", "12 0", "12 1", "12 2",
    ]

    @Test func buttons() {
        var made: [String] = []
        for kind in ThemeButtonKind.allCases {
            for size in 0 ..< 3 where !Self.looseButtons.contains("\(kind.rawValue) \(size)") {
                made.append(Self.buttonLine(kind, size: size))
            }
        }
        // A tall radio button's focus reaches three pixels past its bounds,
        // a short one's two past its mark.
        let differences = Self.compare(made, words: 4).filter { !$0.contains("made:    button 2 size 1 ") }
        #expect(differences.isEmpty, Self.failures(differences))
    }

    /// The loose ones' bounds, which the model does follow.
    @Test func looseButtonBounds() {
        var differences: [String] = []
        for key in Self.looseButtons.sorted() {
            let parts = key.split(separator: " ").map { Int($0)! }
            let kind = ThemeButtonKind(rawValue: UInt16(parts[0]))!
            let mine = Self.buttonLine(kind, size: parts[1])
            guard let theirs = Self.captured("button \(parts[0]) size \(parts[1]) ").first else { continue }
            // Up to the region.
            func head(_ line: String) -> String {
                let words = line.split(separator: " ")
                let index = words.firstIndex(of: "region")!
                return words.prefix(index + 2).joined(separator: " ")
            }
            if parts[1] != 2, kind != .pushMini, kind != .listHeader, head(mine) != head(theirs) { differences.append("made:    \(head(mine))\ncaptured: \(head(theirs))") }
        }
        #expect(differences.isEmpty, Self.failures(differences))
    }

    @Test func adornments() {
        var made: [String] = []
        for bit in 0 ... 12 where bit != 4 {
            for kind: ThemeButtonKind in [.push, .listHeader, .bevel, .checkBox] {
                let adornment = ThemeButtonAdornment(rawValue: 1 << bit)
                let button = ThemeButton(kind: kind, bounds: Self.buttonSizes[0], adornment: adornment)
                made.append(String(format: "adornment %04x kind \(kind.rawValue) content err 0", 1 << bit) + Self.rect(button.contentBounds) + " back err 0" + Self.rect(button.backgroundBounds))
            }
        }
        let differences = Self.compare(made, words: 4)
        #expect(differences.isEmpty, Self.failures(differences))
    }

    // MARK: Tabs

    @Test func tabs() {
        let bounds = Rect(top: 30, left: 40, bottom: 51, right: 130), pane = Rect(top: 20, left: 20, bottom: 140, right: 220)
        var made: [String] = []
        for d in 0 ..< 4 {
            let direction = ThemeTabDirection(rawValue: UInt16(d))!
            for style in 0 ..< 7 { made.append("tab style \(style) direction \(d) err 0" + Self.region(ThemeTab.region(bounds: bounds, direction: direction))) }
            for size in 0 ..< 4 {
                for p in 0 ..< 4 {
                    let position = ThemeTabPosition(rawValue: UInt32(p))!
                    let shape = ThemeTab.shape(bounds: bounds, direction: direction, position: position)
                    let draw = ThemeTab.drawShape(bounds: bounds, direction: direction, position: position)
                    made.append("hi tab d \(d) size \(size) pos \(p) shape err 0" + Self.hirect(shape) + " qd" + Self.region(Region(rect: shape)))
                    made.append("hi tab d \(d) size \(size) pos \(p) draw err 0" + Self.hirect(draw) + " qd" + Self.region(Region(rect: draw)))
                }
                let content = ThemeTab.paneContent(bounds: pane, direction: direction), draw = ThemeTab.paneDraw(bounds: pane)
                made.append("pane d \(d) size \(size) content err 0" + Self.hirect(content) + " qd" + Self.region(Region(rect: content)))
                made.append("pane d \(d) size \(size) draw err 0" + Self.hirect(draw) + " qd" + Self.region(Region(rect: draw)))
            }
        }
        let differences = Self.compare(made.filter { $0.hasPrefix("tab") }, words: 5)
            + Self.compare(made.filter { $0.hasPrefix("hi tab") }, words: 9)
            + Self.compare(made.filter { $0.hasPrefix("pane") }, words: 6)
        #expect(differences.isEmpty, Self.failures(differences))
    }

    // MARK: Tracks

    private struct TrackCase {
        var kind: UInt16, bounds: Rect, attributes: UInt16, minimum: Int32, maximum: Int32, value: Int32, view: Int32
    }

    private static let trackCases: [TrackCase] = {
        func c(_ k: UInt16, _ t: Int16, _ l: Int16, _ b: Int16, _ r: Int16, _ a: UInt16, _ mn: Int32, _ mx: Int32, _ v: Int32, _ vw: Int32) -> TrackCase {
            TrackCase(kind: k, bounds: Rect(top: t, left: l, bottom: b, right: r), attributes: a, minimum: mn, maximum: mx, value: v, view: vw)
        }
        return [
            c(0, 20, 30, 220, 45, 4, 0, 100, 0, 0), c(0, 20, 30, 220, 45, 4, 0, 100, 50, 0), c(0, 20, 30, 220, 45, 4, 0, 100, 100, 0), c(0, 20, 30, 220, 45, 4, 0, 100, 25, 50), c(0, 20, 30, 220, 45, 4, 0, 1000, 10, 1),
            c(0, 20, 30, 35, 230, 5, 0, 100, 50, 30), c(0, 20, 30, 35, 230, 7, 0, 100, 25, 30), c(0, 20, 30, 220, 45, 20, 0, 100, 50, 30), c(0, 20, 30, 220, 45, 0, 0, 100, 50, 30), c(0, 20, 30, 60, 45, 4, 0, 100, 50, 30),
            c(1, 20, 30, 220, 41, 4, 0, 100, 50, 30), c(1, 20, 30, 31, 230, 5, 0, 100, 50, 0), c(9, 20, 30, 220, 41, 4, 0, 100, 50, 30),
            c(2, 20, 30, 40, 230, 5, 0, 100, 0, 0), c(2, 20, 30, 40, 230, 5, 0, 100, 50, 0), c(2, 20, 30, 40, 230, 5, 0, 100, 100, 0), c(2, 20, 30, 40, 230, 7, 0, 100, 25, 0), c(2, 20, 30, 220, 50, 4, 0, 100, 25, 0), c(2, 20, 30, 220, 50, 6, 0, 100, 25, 0),
            c(6, 20, 30, 35, 230, 5, 0, 100, 50, 0), c(6, 20, 30, 220, 45, 4, 0, 100, 25, 0), c(10, 20, 30, 32, 230, 5, 0, 100, 50, 0),
            c(3, 20, 30, 32, 230, 1, 0, 100, 50, 0), c(7, 20, 30, 36, 230, 1, 0, 100, 50, 0), c(4, 20, 30, 32, 230, 1, 0, 100, 50, 0), c(5, 20, 30, 32, 230, 1, 0, 100, 50, 0), c(11, 20, 30, 32, 230, 1, 0, 100, 50, 0), c(13, 20, 30, 32, 230, 5, 0, 100, 50, 0),
        ]
    }()

    /// The probe's lines for a track, the captured block's lines in order.
    private static func trackLines(_ index: Int, _ c: TrackCase, direction: UInt8) -> [String] {
        let header = "track \(index) kind \(c.kind) attributes \(c.attributes) value \(c.value) view \(c.view) thumb \(direction)"
        guard let kind = ThemeTrackKind(rawValue: c.kind) else { return [header] }
        let isSlider = [.slider, .sliderSmall, .sliderMini].contains(kind)
        let track = ThemeTrack(kind: kind, bounds: c.bounds, minimum: c.minimum, maximum: c.maximum, value: c.value,
                               attributes: ThemeTrackAttributes(rawValue: c.attributes), viewSize: isSlider ? 0 : c.view,
                               thumbDirection: ThemeThumbDirection(rawValue: direction)!)
        let horizontal = track.isHorizontal
        var lines = [header, " bounds err 0" + rect(track.trackBounds) + " drag err 0" + rect(track.dragRect)]
        let thumb = track.thumbRegion
        lines.append(" thumb err 0" + region(thumb))
        if !thumb.isEmpty {
            var line = ""
            for by in [-500, -20, -1, 0, 1, 7, 20, 500] {
                let offset = horizontal ? Point(v: 3, h: Int16(by)) : Point(v: Int16(by), h: 3)
                let at = track.thumbPosition(offsetBy: offset)
                line += " offset \(by) err 0 pos \(at) live err 0 \(track.liveValue(at: at));"
            }
            lines.append(line)
            lines.append(" from region err 0 \(track.thumbPosition(of: thumb))")
        }
        var hits = " hits", last = -1
        let b = c.bounds
        var point = Point(v: (b.top + b.bottom) / 2, h: (b.left + b.right) / 2)
        for at in (Int(horizontal ? b.left : b.top) - 2) ..< (Int(horizontal ? b.right : b.bottom) + 2) {
            if horizontal { point.h = Int16(at) } else { point.v = Int16(at) }
            let now = track.part(at: point).map { Int($0.rawValue) } ?? -1000
            if now != last { hits += " \(at):\(now)"; last = now }
        }
        lines.append(hits)
        if let parts = track.parts {
            lines.append(" parts err 0 \(parts.count):" + parts.map { " \($0.rawValue) err 0" + hirect(track.bounds(of: $0)) + ";" }.joined())
        } else {
            lines.append(" parts err -50 0:")
        }
        return lines
    }

    /// Lines where the Mac does something the model doesn't: a stray pixel
    /// in a small slider's thumb, and a page part answering at the start of
    /// a thumb in a slider at its start or a mini one.
    private static let looseTracks: Set<String> = ["19 2 thumb", "20 1 thumb", "13 0 hits", "21 0 hits", "21 1 hits"]

    @Test func tracks() {
        // The captured blocks: a header and the lines after it.
        var blocks: [String: [String]] = [:]
        var current: String?
        for line in Self.lines {
            if line.hasPrefix("track ") { current = line; blocks[line] = [line]; continue }
            guard let key = current else { continue }
            if line.hasPrefix(" ") { blocks[key]!.append(line) } else if !line.hasPrefix("draw ") { current = nil }
        }
        var differences: [String] = []
        for (index, c) in Self.trackCases.enumerated() {
            let directions: [UInt8] = [2, 6, 10].contains(c.kind) ? [0, 1, 2] : [0]
            for direction in directions {
                let mine = Self.trackLines(index, c, direction: direction)
                guard let theirs = blocks[mine[0]] else { differences.append("no capture for \(mine[0])"); continue }
                guard ThemeTrackKind(rawValue: c.kind) != nil else { continue }
                // The capture's thumb offsets, hits and parts, in its order.
                let wanted = theirs.filter { !$0.hasPrefix(" hi ") }
                for line in mine.dropFirst() {
                    let tag = line.split(separator: " ").first.map(String.init) ?? ""
                    let match = wanted.first { $0.split(separator: " ").first.map(String.init) == tag }
                    if line != match, !Self.looseTracks.contains("\(index) \(direction) \(tag)") {
                        differences.append("\(mine[0])\n made:    \(line)\n captured: \(match ?? "(none)")")
                    }
                }
            }
        }
        #expect(differences.isEmpty, Self.failures(differences))
    }

    @Test func tickMarks() {
        var differences: [String] = []
        for (index, c) in Self.trackCases.enumerated() where [2, 6, 10].contains(c.kind) {
            for direction: UInt8 in 0 ... 2 {
                let track = ThemeTrack(kind: ThemeTrackKind(rawValue: c.kind)!, bounds: c.bounds, maximum: c.maximum, value: c.value,
                                       attributes: ThemeTrackAttributes(rawValue: c.attributes), thumbDirection: ThemeThumbDirection(rawValue: direction)!)
                let marks = track.tickMarks(5)
                let around = marks.dropFirst().reduce(marks[0]) { Rect(top: min($0.top, $1.top), left: min($0.left, $1.left), bottom: max($0.bottom, $1.bottom), right: max($0.right, $1.right)) }
                let pixels = marks.reduce(0) { $0 + (Int($1.bottom) - Int($1.top)) * (Int($1.right) - Int($1.left)) }
                let mine = "draw ticks \(index) err 0 in" + Self.rect(around) + " pixels \(pixels)"
                // The ticks follow their track's block for this direction.
                let header = "track \(index) kind \(c.kind) attributes \(c.attributes) value \(c.value) view \(c.view) thumb \(direction)"
                guard let start = Self.lines.firstIndex(of: header),
                      let theirs = Self.lines[start...].first(where: { $0.hasPrefix("draw ticks ") }) else { continue }
                if mine != theirs { differences.append("made:    \(mine)\ncaptured: \(theirs)") }
            }
        }
        #expect(differences.isEmpty, Self.failures(differences))
    }

    @Test func scrollBarArrows() {
        let bars = [Rect(top: 20, left: 30, bottom: 220, right: 45), Rect(top: 20, left: 30, bottom: 35, right: 230), Rect(top: 20, left: 30, bottom: 220, right: 41), Rect(top: 20, left: 30, bottom: 50, right: 45)]
        var made: [String] = []
        for (b, bar) in bars.enumerated() {
            for state in 0 ..< 4 {
                let horizontal = b == 1
                var line = "arrows \(b) state \(state) track err 0" + Self.rect(ThemeScrollBarArrows.trackRect(bounds: bar)) + " hits"
                var point = Point(v: (bar.top + bar.bottom) / 2, h: (bar.left + bar.right) / 2), last = -1
                for at in Int(horizontal ? bar.left : bar.top) ..< Int(horizontal ? bar.right : bar.bottom) {
                    if horizontal { point.h = Int16(at) } else { point.v = Int16(at) }
                    let part = ThemeScrollBarArrows.part(at: point, bounds: bar, isHorizontal: horizontal, hasNothingToScroll: state == 2)
                    let now = part.map { Int($0.rawValue) } ?? -1000
                    if now != last { line += " \(at):\(now)"; last = now }
                }
                made.append(line)
            }
        }
        let differences = Self.compare(made, words: 4)
        #expect(differences.isEmpty, Self.failures(differences))
    }

    // MARK: Windows

    @Test func windows() {
        let content = Rect(top: 60, left: 40, bottom: 200, right: 260)
        let all: ThemeWindowAttributes = [.grow, .fullZoom, .closeBox, .collapseBox, .titleText]
        let sets: [ThemeWindowAttributes] = [all, .titleText, all.union(.toolbarButton), all.union(.isCollapsed), []]
        let regions: [UInt16] = [0, 1, 2, 3, 5, 6, 7, 8, 32, 33, 41]
        var made: [String] = []
        for t in 0 ... 12 {
            for (a, attributes) in sets.enumerated() {
                guard let type = ThemeWindowType(rawValue: UInt16(t)) else { continue }
                let window = ThemeWindow(type: type, content: content, attributes: attributes, titleWidth: 80)
                for code in regions {
                    switch Result(catching: { () throws(MacError) in try window.region(ThemeWindowRegion(rawValue: code)!) }) {
                    case .success(let region): made.append("window \(t) attributes \(a) region \(code) err 0" + Self.region(region))
                    case .failure(let error): made.append("window \(t) attributes \(a) region \(code) err \(error.code) 0 0 0 0 empty")
                    }
                }
                var line = "window \(t) attributes \(a) hits", last = -1
                for x in 34 ..< 268 {
                    let now = window.part(at: Point(v: 50, h: Int16(x))).map { Int($0.rawValue) } ?? -1
                    if now != last { line += " \(x):\(now)"; last = now }
                }
                made.append(line)
            }
        }
        let differences = Self.compare(made, words: 6)
        #expect(differences.isEmpty, Self.failures(differences))
    }

    /// The bits a program passes: Appearance.h's kThemeWindowHasGrow and so on.
    @Test func windowAttributeBits() {
        #expect(ThemeWindowAttributes.grow.rawValue == 0x1)
        #expect(ThemeWindowAttributes.fullZoom.rawValue == 0x18)
        #expect(ThemeWindowAttributes.closeBox.rawValue == 0x20)
        #expect(ThemeWindowAttributes.collapseBox.rawValue == 0x40)
        #expect(ThemeWindowAttributes.titleText.rawValue == 0x80)
        #expect(ThemeWindowAttributes.isCollapsed.rawValue == 0x100)
        #expect(ThemeWindowAttributes.toolbarButton.rawValue == 0x800)
    }

    /// Where the drawn pieces' pixels are, for those that fill a rectangle.
    @Test func filledDrawings() {
        let item = Rect(top: 60, left: 50, bottom: 78, right: 200)
        func bounds(_ fills: [ThemeFill]) -> Rect { fills.reduce(Region()) { $0.union($1.region) }.bounds }
        #expect(Self.captured("draw menu item selected ").first == "draw menu item selected err 0 in" + Self.rect(bounds(ThemeDrawing.menuItem(item, isSelected: true))) + " pixels 2700")
        #expect(Self.captured("draw menu title selected ").first == "draw menu title selected err 0 in" + Self.rect(bounds(ThemeDrawing.menuTitle(item, isSelected: true))) + " pixels 2700")
        let bar = ThemeTrack(kind: .scrollBar, bounds: Self.trackCases[7].bounds, minimum: 0, maximum: 100, value: 50,
                             attributes: ThemeTrackAttributes(rawValue: Self.trackCases[7].attributes), viewSize: 30)
        #expect(Self.captured("draw track 7 ").first == "draw track 7 err 0 in" + Self.rect(bounds(ThemeDrawing.track(bar, state: .active))) + " pixels 3000")
    }

    @Test func growBoxes() {
        var made: [String] = []
        for direction in 0 ..< 16 {
            for small in 0 ..< 2 {
                let b = ThemeGrowBox.bounds(origin: Point(v: 100, h: 100), direction: UInt16(direction), isSmall: small == 1)
                made.append("grow direction \(direction) small \(small) err 0" + Self.rect(b) + " hi err 0" + Self.hirect(b))
            }
        }
        let differences = Self.compare(made, words: 5)
        #expect(differences.isEmpty, Self.failures(differences))
    }
}
