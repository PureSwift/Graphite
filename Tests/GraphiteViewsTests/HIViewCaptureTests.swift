import Foundation
import Testing
import GraphiteCore
import Graphite2D
@testable import GraphiteViews

// What ReferenceTests/Carbon/HIViewCapture.c did, done to Graphite's views, and
// compared line by line with what Mac OS X 10.5.8 printed. Left out are how
// often it asks views for their regions and their next focus candidate, which
// is its own business, and the calls that are only their host's.

/// The probe's views: each has a name and logs what it is told.
private final class Probe: ViewHandler {

    var lines: [String] = []
    private var events = ""
    private var isLogging = false
    private var names: [(view: View, name: String)] = []
    var focusable: [(view: View, part: ViewPart)] = []

    func name(_ view: View?) -> String {
        guard let view else { return "-" }
        return names.first { $0.view === view }?.name ?? "?"
    }

    func view(_ name: String) -> View {
        let view = View(handler: self)
        names.append((view, name))
        view.setVisible(true)
        return view
    }

    func view(_ name: String, in parent: View, _ x: Double, _ y: Double, _ width: Double, _ height: Double) -> View {
        let view = view(name)
        view.setFrame(ViewRect(x: x, y: y, width: width, height: height))
        try! parent.addSubview(view)
        return view
    }

    private func note(_ text: String) { if isLogging { events += " " + text } }

    func log(_ body: () -> Void) -> String {
        isLogging = true
        body()
        isLogging = false
        defer { events = "" }
        return events.isEmpty ? "" : " sent" + events
    }

    func call(_ label: String, _ body: () throws -> Void) {
        var code: Int32 = 0
        let sent = log { do { try body() } catch { code = (error as! ViewError).rawValue } }
        lines.append("\(label) err \(code)\(sent)")
    }

    // MARK: ViewHandler

    func view(_ view: View, did change: ViewChange) {
        let name = name(view)
        switch change {
        case .bounds(let change, let old, let new):
            note("bounds:\(name)/\(String(change.rawValue, radix: 16))(\(corners(old))>\(corners(new)))")
        case .owningWindow(let old, let new): note("window:\(name)(\(old == nil ? 0 : 1)>\(new == nil ? 0 : 1))")
        case .addedSubview(let subview): note("added:\(name)<\(self.name(subview))")
        case .removingSubview(let subview): note("removing:\(name)<\(self.name(subview))")
        case .value: note("control151:\(name)")
        case .visibility: note("control157:\(name)")
        case .text: note("control158:\(name)")
        case .hilite: note("control160:\(name)")
        case .enabled: note("control161:\(name)")
        case .activated: note("control9:\(name)")
        case .deactivated: note("control10:\(name)")
        }
    }

    func view(_ view: View, drawIn area: Region) { note("draw:\(name(view))") }

    func view(_ view: View, partAt point: ViewPoint) -> ViewPart { ViewPart(rawValue: view.bounds.contains(point) ? 7 : 0) }

    func view(_ view: View, setFocus part: ViewPart) -> ViewPart? {
        note("focus:\(name(view))/\(part.rawValue)")
        guard let index = focusable.firstIndex(where: { $0.view === view }) else { return nil }
        let isMoving = part == .next || part == .previous
        focusable[index].part = isMoving ? (focusable[index].part == .none ? ViewPart(rawValue: 3) : .none) : part
        return focusable[index].part
    }

    // MARK: Printing

    func print(_ line: String) { lines.append(line) }

    func places(_ label: String, _ view: View) {
        let pixels = view.frame.pixels
        print("\(label) \(name(view)) frame err 0 \(text(view.frame)) bounds err 0 \(text(view.bounds)) "
            + "control \(pixels.top) \(pixels.left) \(pixels.bottom) \(pixels.right)")
    }

    func order(_ label: String, _ view: View) {
        let forward = sequence(first: view.subviews.first) { $0?.next }.prefix { $0 != nil }.map { " " + name($0) }.joined()
        let back = sequence(first: view.subviews.last) { $0?.previous }.prefix { $0 != nil }.map { " " + name($0) }.joined()
        var indexed = ""
        for index in 0 ... view.subviews.count + 1 {
            do { indexed += " \(index):0:\(name(try view.subview(at: index)))" } catch { indexed += " \(index):\(error.rawValue):-" }
        }
        print("\(label) count \(view.subviews.count) first \(name(view.subviews.first)) last \(name(view.subviews.last)) "
            + "forward\(forward) back\(back) indexed\(indexed)")
    }
}

private func corners(_ rect: Rect) -> String { "\(rect.top),\(rect.left),\(rect.bottom),\(rect.right)" }
private func text(_ value: Double) -> String { String(format: "%g", value) }
private func text(_ point: ViewPoint) -> String { "\(text(point.x)) \(text(point.y))" }
private func text(_ rect: ViewRect) -> String { "\(text(rect.origin)) \(text(rect.size.width)) \(text(rect.size.height))" }
private func flag(_ value: Bool) -> Int { value ? 1 : 0 }

@Suite struct HIViewCaptureTests {

    /// The capture's lines by section, without the events left out.
    private static let capture: [String: [String]] = {
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        let data = try! Data(contentsOf: root.appendingPathComponent("ReferenceTests/Carbon/HIView-macos-10.5.8-ppc.txt"))
        var sections: [String: [String]] = [:], section = ""
        for line in String(decoding: data, as: UTF8.self).split(separator: "\n") {
            if line.hasPrefix("== ") { section = String(line.dropFirst(3)); continue }
            let words = line.split(separator: " ", omittingEmptySubsequences: false).filter { word in
                !["region:", "getfocus:", "control14:"].contains { word.hasPrefix($0) }
            }
            var text = words.joined(separator: " ")
            if text.hasSuffix(" sent") { text.removeLast(5) }
            sections[section, default: []].append(text)
        }
        return sections
    }()

    /// Compares what was printed with a section of the capture up to a line,
    /// less those that are only their host's. `pairs` are those whose next
    /// line goes too, and `kept` one that stays all the same.
    private func compare(_ probe: Probe, _ section: String, without skipped: [String] = [], pairs: [String] = [], keeping kept: String? = nil,
                         upTo end: String? = nil) throws {
        var expected: [String] = [], isSecond = false
        for line in try #require(Self.capture[section]) {
            if let end, line.hasPrefix(end) { break }
            if isSecond { isSecond = false; continue }
            if pairs.contains(where: { line.hasPrefix($0) }) { isSecond = true; continue }
            if kept.map({ line.hasPrefix($0) }) == true || !skipped.contains(where: { line.hasPrefix($0) }) { expected.append(line) }
        }
        for (index, (line, other)) in zip(expected, probe.lines).enumerated() where line != other {
            Issue.record("\(section) \(index): Mac \"\(line)\", Graphite \"\(other)\"")
        }
        #expect(expected.count == probe.lines.count)
    }

    private func window(_ probe: Probe, isCompositing: Bool = true, isVisible: Bool = false) -> ViewTree {
        probe.print("window err 0")
        let tree = ViewTree(structure: ViewRect(x: 100, y: 78, width: 400, height: 322), content: ViewRect(x: 100, y: 100, width: 400, height: 300),
                            isCompositing: isCompositing)
        tree.isVisible = isVisible
        if isVisible { probe.print("shown 1") }
        return tree
    }

    @Test func tree() throws {
        let probe = Probe(), tree = window(probe), root = tree.root, content = try #require(tree.content)
        probe.print("root 1 content 1 super is root \(flag(content.superview === root)) root's super nil \(flag(root.superview == nil)) compositing 1")
        probe.places("content", content)
        probe.places("root", root)
        let a = probe.view("a"), b = probe.view("b"), d = probe.view("d"), g = probe.view("g")
        probe.places("new", a)
        probe.call("add a") { try content.addSubview(a) }
        probe.call("add b") { try content.addSubview(b) }
        probe.call("add d") { try content.addSubview(d) }
        probe.call("add g to a") { try a.addSubview(g) }
        probe.order("order", content)
        probe.order("in a", a)
        probe.call("add a again") { try content.addSubview(a) }
        probe.order("order", content)
        probe.call("add to itself") { try b.addSubview(b) }
        probe.call("remove root") { root.removeFromSuperview() }
        let changes: [(String, View, UInt32, View?)] = [
            ("a to top", a, 1, nil), ("a to bottom", a, 2, nil), ("a above b", a, 1, b), ("d below b", d, 2, b), ("b below a", b, 2, a),
            ("a above itself", a, 1, a), ("a above its subview", a, 1, g),
        ]
        for (label, view, operation, other) in changes {
            probe.call(label) { try view.setOrder(try #require(View.Order(rawValue: operation)), other) }
            probe.order("order", content)
        }
        probe.call("move g to c") { try content.addSubview(g) }
        probe.order("order", content)
        probe.order("in a", a)
        probe.call("remove b") { b.removeFromSuperview() }
        probe.order("order", content)
        probe.call("remove b again") { b.removeFromSuperview() }
        g.id = ViewID(signature: "prob", number: 5)
        #expect(try root.find(g.id) === g)
        #expect(throws: ViewError.notFound) { try root.find(ViewID(signature: "prob", number: 6)) }
        // An operation there isn't and no view each print the order again.
        try compare(probe, "Tree", without: [
            "new visible", "retain", "add nil", "add to nil", "remove nil", "nil ", "b window", "id err", "kind err", "release", "dispose",
        ], pairs: ["a bad op", "nil err"])
    }

    @Test func geometry() throws {
        let probe = Probe(), tree = window(probe), c = try #require(tree.content)
        let a = probe.view("a", in: c, 10, 20, 200, 150), b = probe.view("b", in: a, 30, 40, 50, 60), d = probe.view("d", in: c, 100, 100, 80, 80)
        for (label, view) in [("a", a), ("b", b), ("d", d)] { probe.places(label, view) }
        let frames: [(Double, Double, Double, Double)] = [
            (12, 24, 200, 150), (12, 24, 220, 160), (12, 24, 220, 160), (10.5, 20.25, 100.5, 50.75), (Double(Float(10.6)), Double(Float(20.6)), Double(Float(100.6)), Double(Float(50.6))),
            (5, 5, -10, 20), (-30, -40, 10, 10), (0, 0, 40000, 10), (10, 20, 200, 150),
        ]
        for (index, frame) in frames.enumerated() {
            probe.call("set frame \(index)") { a.setFrame(ViewRect(x: frame.0, y: frame.1, width: frame.2, height: frame.3)) }
            probe.places(" a", a)
            probe.places(" b", b)
        }
        probe.call("move by") { a.move(by: ViewPoint(x: 5, y: -3)) }
        probe.places(" a", a)
        probe.call("move by 0") { a.move(by: .zero) }
        probe.call("move by half") { a.move(by: ViewPoint(x: 0.5, y: 0.5)) }
        probe.places(" a", a)
        probe.call("place at") { a.place(at: ViewPoint(x: 10, y: 20)) }
        probe.places(" a", a)
        probe.call("place there again") { a.place(at: ViewPoint(x: 10, y: 20)) }
        probe.call("bounds origin") { a.setBoundsOrigin(ViewPoint(x: 7, y: 9)) }
        probe.places(" a", a)
        probe.places(" b", b)
        probe.call("bounds origin again") { a.setBoundsOrigin(ViewPoint(x: 7, y: 9)) }
        let loose = probe.view("l")
        let pairs: [(String, View?, View?)] = [
            ("a to content", a, c), ("b to content", b, c), ("content to b", c, b), ("b to d", b, d), ("d to b", d, b), ("b to nil", b, nil),
            ("nil to b", nil, b), ("a to a", a, a), ("nil to nil", nil, nil), ("b to loose", b, loose),
        ]
        for (label, source, destination) in pairs {
            var delta = ViewPoint.zero, code: Int32 = 0
            do { delta = try View.offset(from: source, to: destination) } catch { code = error.rawValue }
            let x = Int(delta.x), y = Int(delta.y)
            probe.print("convert \(label) point err \(code) \(10 + x) \(20 + y) rect err \(code) \(1 + x) \(2 + y) 3 4 "
                + "region err \(code) \(6 + y) \(5 + x) \(26 + y) \(15 + x)")
        }
        let spaces: [ViewSpace] = [.screen, .screen, .window(tree), .view(b)]
        for (i, source) in spaces.enumerated() {
            for (j, destination) in spaces.enumerated() {
                let delta = ViewSpace.offset(from: source, to: destination)
                probe.print("space \(i + 1) to \(j + 1) point \(text(ViewPoint(x: 10, y: 20) + delta)) rect \(text(ViewPoint(x: 1, y: 2) + delta)) 3 4 size 5 6")
            }
        }
        probe.call("bounds origin back") { a.setBoundsOrigin(.zero) }
        probe.print("set control bounds" + probe.log { b.setFrame(ViewRect(x: 40, y: 30, width: 100, height: 60)) })
        probe.places(" b", b)
        probe.print("move and size control" + probe.log {
            b.place(at: ViewPoint(x: 1, y: 2))
            b.setFrame(ViewRect(origin: b.frame.origin, size: ViewSize(width: 33, height: 44)))
        })
        probe.places(" b", b)
        #expect(a.defaultOptimalBounds == ViewRect(x: 10, y: 20, width: 0, height: 0))
        try compare(probe, "Geometry", without: [
            "scale", "set frame nil", "get ", "scroll", "constraints", "optimal",
        ])
    }

    @Test func state() throws {
        let probe = Probe(), tree = window(probe, isVisible: true), c = try #require(tree.content)
        let a = probe.view("a", in: c, 10, 20, 200, 150), b = probe.view("b", in: a, 30, 40, 50, 60)
        func seen(_ label: String) {
            probe.print("\(label) a visible \(flag(a.isVisible)) latent \(flag(a.isVisibleItself)) b visible \(flag(b.isVisible)) latent \(flag(b.isVisibleItself))")
        }
        func enabled(_ label: String) {
            probe.print("\(label) a enabled \(flag(a.isEnabled)) latent \(flag(a.isLatentlyEnabled)) b enabled \(flag(b.isEnabled)) latent \(flag(b.isLatentlyEnabled))")
        }
        func active(_ label: String) {
            probe.print("\(label) a active \(flag(a.isActive)) latent \(flag(a.isLatentlyActive)) b active \(flag(b.isActive)) latent \(flag(b.isLatentlyActive))")
        }
        func values() { probe.print(" values \(a.value) \(a.minimum) \(a.maximum) \(a.viewSize)") }
        seen("start")
        probe.call("hide a") { a.setVisible(false) }
        seen("hidden a")
        probe.call("hide a again") { a.setVisible(false) }
        probe.call("hide b") { b.setVisible(false) }
        seen("hidden both")
        probe.call("show a") { a.setVisible(true) }
        seen("shown a")
        probe.call("show b") { b.setVisible(true) }
        seen("shown both")
        enabled("start")
        probe.call("disable a") { a.setEnabled(false) }
        enabled("disabled a")
        probe.call("disable a again") { a.setEnabled(false) }
        probe.call("disable b") { b.setEnabled(false) }
        probe.call("enable a") { a.setEnabled(true) }
        enabled("enabled a")
        probe.call("enable b") { b.setEnabled(true) }
        enabled("enabled both")
        active("start")
        probe.call("deactivate a") { a.setActivated(false) }
        active("deactivated a")
        probe.call("deactivate a again") { a.setActivated(false) }
        probe.call("activate a") { a.setActivated(true) }
        active("activated a")
        probe.print("values 0 0 0 0")
        let changes: [(String, () -> Void)] = [
            ("value over", { a.setValue(5) }), ("maximum", { a.setMaximum(100) }), ("value", { a.setValue(50) }), ("value same", { a.setValue(50) }),
            ("minimum", { a.setMinimum(60) }), ("maximum under", { a.setMaximum(40) }), ("value high", { a.setValue(1000) }),
            ("value low", { a.setValue(-1000) }), ("view size", { a.setViewSize(10) }), ("view size negative", { a.setViewSize(-10) }),
        ]
        for (label, change) in changes {
            probe.call(label, change)
            values()
        }
        probe.print("text nil 0 length 0")
        probe.call("set text") { a.setText("Hello") }
        probe.print("text \"\(a.text)\"")
        probe.call("set text same") { a.setText("Hello") }
        for part in [1, 1, 254, 0] as [Int16] {
            probe.call("hilite \(part)") { a.setHilite(ViewPart(rawValue: part)) }
            probe.print(" hilite \(a.hilite.rawValue)")
        }
        try a.changeAttributes(set: .sendCommandToUserFocus, clear: [])
        #expect(throws: ViewError.parameter) { try a.changeAttributes(set: ViewAttributes(rawValue: 0x80), clear: []) }
        #expect(throws: ViewError.parameter) { try a.changeAttributes(set: .sendCommandToUserFocus, clear: .sendCommandToUserFocus) }
        #expect(a.attributes == .sendCommandToUserFocus)
        try a.changeFeatures(set: [.isOpaque, .ignoresClicks], clear: .allowsSubviews)
        #expect(a.features.rawValue == 0x2200_0000)
        #expect(throws: ViewError.parameter) { try a.changeFeatures(set: ViewFeatures(rawValue: .max), clear: []) }
        #expect(c.features.rawValue == 0x0200_0002 && tree.root.features.rawValue == 2)
        a.setDrawingEnabled(false)
        #expect(!a.isDrawingEnabled && !b.isDrawingEnabled)
        a.setDrawingEnabled(false)
        a.setDrawingEnabled(true)
        #expect(!a.isDrawingEnabled)
        a.setDrawingEnabled(true)
        #expect(a.isDrawingEnabled)
        try compare(probe, "State", without: ["set text nil", "text nil 0", "command", "attributes", "features", "drawing", "text info", "flush", "nil "], keeping: "text nil 0 length")
    }

    @Test func shapes() throws {
        let probe = Probe(), tree = window(probe, isVisible: true), c = try #require(tree.content)
        let a = probe.view("a", in: c, 10, 20, 200, 150), b = probe.view("b", in: a, 30, 40, 50, 60), d = probe.view("d", in: c, 100, 100, 180, 80)
        let h = probe.view("h", in: a, -5, -5, 20, 20)
        for part in [0, 7, -1, -2, -3, -4, -5, 129] as [Int16] {
            do {
                let shape = try b.shape(of: ViewPart(rawValue: part)), bounds = shape.bounds
                probe.print("shape part \(part) err 0 \(bounds.left) \(bounds.top) \(bounds.width) \(bounds.height)\(shape.isEmpty ? " empty" : "")\(shape.isRectangular ? " rect" : "")")
            } catch {
                probe.print("shape part \(part) err \(error.rawValue) nil")
            }
        }
        func hit(_ label: String, _ view: View, _ x: Double, _ y: Double) {
            let point = ViewPoint(x: x, y: y)
            probe.print("hit \(label) \(text(x)) \(text(y)) part err 0 \(view.part(at: point).rawValue) subview err 0 "
                + "\(probe.name(view.subview(at: point, deep: false))) deep err 0 \(probe.name(view.subview(at: point, deep: true)))")
        }
        for (x, y) in [(5, 5), (15, 25), (45, 65), (150, 150), (250, 150), (6, 16)] as [(Double, Double)] { hit("content", c, x, y) }
        for (x, y) in [(35, 45), (190, 140), (500, 500), (200, 150)] as [(Double, Double)] { hit("a", a, x, y) }
        d.setVisible(false)
        hit("with d hidden", c, 150, 150)
        a.setEnabled(false)
        hit("with a disabled", c, 45, 65)
        a.setEnabled(true)
        try a.changeFeatures(set: .ignoresClicks, clear: [])
        hit("with a ignoring clicks", c, 45, 65)
        hit("with a ignoring clicks", c, 15, 100)
        try a.changeFeatures(set: [], clear: .ignoresClicks)
        d.setVisible(true)
        #expect(tree.root.viewForMouse(at: ViewPoint(x: 45, y: 87)) === b)
        tree.render(tree.root)
        func needs(_ view: View) -> Int { flag(view.needsDisplay) }
        probe.print("needs display \(needs(a)) \(needs(b))")
        probe.call("needs display") { a.setNeedsDisplay(true) }
        probe.print("needs a \(needs(a)) b \(needs(b)) d \(needs(d)) content \(needs(c))")
        probe.call("render a") { tree.render(a) }
        probe.print("needs a \(needs(a)) b \(needs(b))")
        let near = Region(rect: Rect(top: 0, left: 0, bottom: 10, right: 10)), far = Region(rect: Rect(top: 100, left: 150, bottom: 110, right: 160))
        probe.call("needs in rect") { a.setNeedsDisplay(true, in: near) }
        probe.print("needs a \(needs(a)) b \(needs(b)) h \(needs(h))")
        try compare(probe, "Shapes", without: [
            "hit nil", "view for mouse", "simulate click", "render err", "not in rect", "needs a 0 h 0", "subviews in shape", "needs in shape",
            "needs in region", "render with", "reshape", "region changed", "render hidden", "render nil", "offscreen", "transform", "tracking",
        ], upTo: "not in rect")
        // What was drawn after the rest: h is out of it.
        a.setNeedsDisplay(false, in: near)
        #expect(!a.needsDisplay)
        c.setNeedsDisplay(false)
        a.setNeedsDisplay(true, in: far)
        b.setNeedsDisplay(true, in: Region(rect: Rect(top: 0, left: 0, bottom: 5, right: 5)))
        #expect(probe.log { tree.render(tree.root) } == " sent draw:a draw:b draw:d")
        try d.changeFeatures(set: .isOpaque, clear: [])
        c.setNeedsDisplay(true)
        #expect(probe.log { tree.render(tree.root) } == " sent draw:a draw:b draw:h draw:d")
        b.setVisible(false)
        tree.render(tree.root)
        #expect(probe.log { tree.render(b) } == "")
    }

    @Test func layout() throws {
        let probe = Probe(), tree = window(probe), c = try #require(tree.content)
        let a = probe.view("a", in: c, 0, 0, 200, 100), b = probe.view("b", in: a, 20, 10, 60, 30), d = probe.view("d", in: a, 120, 50, 40, 20)
        func info(_ label: String, _ view: View) {
            let l = view.layout
            let sides = [l.top, l.left, l.bottom, l.right].map { " \(probe.name($0.view))/\($0.kind.rawValue)/\(text($0.offset))" }.joined()
            let scales = [l.scaleX, l.scaleY].map { " \(probe.name($0.view))/\($0.kind)/\(text($0.ratio))" }.joined()
            let positions = [l.positionX, l.positionY].map { " \(probe.name($0.view))/\($0.kind.rawValue)/\(text($0.offset))" }.joined()
            probe.print("\(label) err 0 version 0 binding\(sides) scale\(scales) position\(positions) active \(flag(view.isLayoutActive)) latent \(flag(view.isLayoutLatentlyActive))")
        }
        let big = ViewRect(x: 0, y: 0, width: 300, height: 160), small = ViewRect(x: 0, y: 0, width: 200, height: 100)
        let tiny = ViewRect(x: 0, y: 0, width: 50, height: 30), place = ViewRect(x: 20, y: 10, width: 60, height: 30)
        func kind(_ value: UInt16) -> SideBinding { SideBinding(SideBinding.Kind(rawValue: value)) }
        func reset() {
            b.setLayout(ViewLayout())
            b.setFrame(place)
        }
        info("default", b)
        for v in 0 ..< 3 as Range<UInt16> {
            for u in 0 ..< 3 as Range<UInt16> {
                a.setFrame(small)
                reset()
                var layout = ViewLayout()
                (layout.left, layout.right, layout.top, layout.bottom) = (kind(v), kind(u), kind(u), kind(v))
                probe.call("bind left \(v) right \(u) top \(u) bottom \(v)") { b.setLayout(layout) }
                probe.places(" set", b)
                if v == 1, u == 2 { info(" info", b) }
                probe.call(" grow") { a.setFrame(big) }
                probe.places(" grown", b)
                a.setFrame(tiny)
                probe.places(" shrunk", b)
                a.setFrame(small)
                probe.places(" back", b)
            }
        }
        var layout = ViewLayout()
        layout.left = SideBinding(.min, to: d)
        layout.top = SideBinding(.max, to: d, offset: 5)
        b.setFrame(place)
        probe.call("bind to d") { b.setLayout(layout) }
        probe.places(" set", b)
        info(" info", b)
        probe.call(" move d") { d.setFrame(ViewRect(x: 130, y: 55, width: 40, height: 25)) }
        probe.places(" moved", b)
        probe.places(" applied", b)
        layout = ViewLayout()
        layout.left = SideBinding(.min, offset: 12)
        layout.right = SideBinding(.max, offset: -8)
        reset()
        probe.call("offsets") { b.setLayout(layout) }
        probe.places(" set", b)
        probe.places(" applied", b)
        a.setFrame(big)
        probe.places(" grown", b)
        a.setFrame(small)
        func follow(_ label: String, _ layout: ViewLayout) {
            reset()
            probe.call(label) { b.setLayout(layout) }
            probe.places(" set", b)
            probe.places(" applied", b)
            a.setFrame(big)
            probe.places(" grown", b)
            a.setFrame(small)
        }
        for step in 1 ... 3 {
            layout = ViewLayout()
            layout.scaleX = AxisScale(ratio: Double(step) * 0.5)
            layout.scaleY = AxisScale(ratio: step == 2 ? 0.25 : 0)
            follow("scale \(text(Double(step) * 0.5))", layout)
        }
        for kind in 0 ... 4 as ClosedRange<UInt16> {
            layout = ViewLayout()
            layout.positionX = AxisPosition(AxisPosition.Kind(rawValue: kind), offset: 3)
            layout.positionY = AxisPosition(AxisPosition.Kind(rawValue: kind), offset: -4)
            follow("position \(kind)", layout)
        }
        layout = ViewLayout()
        layout.scaleX = AxisScale(ratio: 0.5)
        layout.scaleY = AxisScale(ratio: 0.5)
        layout.positionX = AxisPosition(.center)
        layout.positionY = AxisPosition(.center)
        layout.left = SideBinding(.min)
        b.setFrame(place)
        probe.call("all three") { b.setLayout(layout) }
        probe.places(" applied", b)
        a.setFrame(big)
        probe.places(" grown", b)
        a.setFrame(small)
        layout = ViewLayout()
        layout.right = SideBinding(.max)
        reset()
        b.setLayout(layout)
        probe.call("suspend") { b.suspendLayout() }
        info(" info", b)
        a.setFrame(big)
        probe.places(" grown", b)
        probe.call("resume") { b.resumeLayout() }
        probe.places(" resumed", b)
        info(" info", b)
        a.setFrame(small)
        probe.places(" small", b)
        probe.call("suspend a") { a.suspendLayout() }
        info(" b", b)
        probe.call("resume a") { a.resumeLayout() }
        probe.call("resume a again") { a.resumeLayout() }
        // One bound to itself goes nowhere by itself.
        layout = ViewLayout()
        layout.left = SideBinding(.min, to: b)
        probe.call("bind to itself") { b.setLayout(layout) }
        b.setFrame(place)
        #expect(b.frame == place)
        try compare(probe, "Layout", without: [" apply", "bad ", "nil ", "apply nil", "with d gone"])
    }

    @Test func focus() throws {
        let probe = Probe(), tree = window(probe), root = tree.root, c = try #require(tree.content)
        let a = probe.view("a", in: c, 0, 0, 200, 100), b = probe.view("b", in: a, 20, 10, 60, 30), d = probe.view("d", in: a, 120, 50, 40, 20)
        let g = probe.view("g", in: c, 0, 120, 50, 20), h = probe.view("h", in: c, 100, 120, 50, 20)
        probe.focusable = [b, d, g, h].map { ($0, .none) }
        tree.isVisible = true
        func focused(_ label: String) {
            let name = probe.name(tree.focus?.view)
            probe.print("\(label) focus err 0 \(name) part \(tree.focus?.part.rawValue ?? 0) keyboard err 0 \(name)")
        }
        func advance(_ label: String = "advance", in view: View? = nil, backward: Bool = false, wraps: Bool = true) {
            probe.call(label) { try tree.advanceFocus(in: view ?? root, backward: backward, wraps: wraps) }
            focused(" then")
        }
        let part = ViewPart(rawValue: 3)
        focused("start")
        for _ in 0 ..< 6 { advance() }
        for _ in 0 ..< 6 { advance("back", backward: true) }
        probe.call("set focus b") { try tree.setFocus(b, part: part) }
        focused(" then")
        probe.print("shows b \(flag(tree.showsFocus(b, part: part))) part 5 \(flag(tree.showsFocus(b, part: ViewPart(rawValue: 5)))) "
            + "d \(flag(tree.showsFocus(d, part: part))) in a \(flag(tree.containsFocus(a))) in c \(flag(tree.containsFocus(c))) in g \(flag(tree.containsFocus(g)))")
        probe.print("focus part err 0 \(tree.focusPart(of: b).rawValue) a err 0 \(tree.focusPart(of: a).rawValue)")
        probe.call("set focus a") { try tree.setFocus(a, part: part) }
        focused(" then")
        probe.call("set focus none") { try tree.setFocus(b, part: .none) }
        focused(" then")
        for options in [0, 1, 2, 4, 5, 6] {
            try tree.setFocus(h, part: part)
            advance("advance options \(options)", wraps: options & 4 == 0)
        }
        try tree.setFocus(b, part: part)
        probe.call("next of b is h") { try b.setNextFocus(h) }
        advance()
        advance("back", backward: true)
        probe.call("next of b is nil") { try b.setNextFocus(nil) }
        probe.call("next across parents") { try b.setNextFocus(g) }
        probe.call("first in a is d") { try a.setFirstFocus(d) }
        try tree.setFocus(h, part: part)
        for _ in 0 ..< 4 { advance() }
        probe.call("first not a subview") { try a.setFirstFocus(h) }
        probe.call("first nil") { try a.setFirstFocus(nil) }
        try tree.setFocus(b, part: part)
        d.setEnabled(false)
        g.setVisible(false)
        advance("advance past disabled and hidden")
        try tree.setFocus(h, part: part)
        h.setVisible(false)
        focused("hidden focus")
        h.setVisible(true)
        try tree.setFocus(b, part: part)
        b.removeFromSuperview()
        focused("removed focus")
        advance("advance in a", in: a)
        // Options 3 and 7 exclude each other, for the host to refuse.
        try compare(probe, "Focus", without: ["set focus nil", "advance nil"], pairs: ["advance options 3", "advance options 7"])
        // A view with one to follow it.
        d.setEnabled(true)
        g.setVisible(true)
        try g.setNextFocus(a)
        try tree.setFocus(g, part: part)
        try tree.advanceFocus(in: root)
        #expect(tree.focus?.view === d)
    }

    @Test func withoutCompositing() throws {
        let probe = Probe(), tree = window(probe, isCompositing: false), root = tree.root
        let a = probe.view("a"), b = probe.view("b")
        a.setFrame(ViewRect(x: 10, y: 20, width: 50, height: 40))
        probe.call("add a") { try root.addSubview(a) }
        probe.call("add b") { try a.addSubview(b) }
        probe.call("frame of b") { b.setFrame(ViewRect(x: 5, y: 5, width: 20, height: 10)) }
        probe.places("a", a)
        probe.places("b", b)
        probe.call("move a") { a.move(by: ViewPoint(x: 3, y: 3)) }
        probe.places("a", a)
        probe.places("b", b)
        probe.call("needs display") { a.setNeedsDisplay(true) }
        probe.print("needs \(flag(a.needsDisplay))")
        probe.call("render") { tree.render(a) }
        #expect(try View.offset(from: b, to: nil) == ViewPoint(x: 0, y: 22))
        #expect(try View.offset(from: b, to: a) == .zero)
        probe.call("bounds origin") { a.setBoundsOrigin(ViewPoint(x: 2, y: 3)) }
        probe.places("a", a)
        try compare(probe, "Without compositing", without: ["root", "convert", "remove b"])
        #expect(probe.log { b.removeFromSuperview() }.hasSuffix("removing:a<b control157:b window:b(1>0)"))
    }
}

@Suite struct ViewTests {

    /// HIViewControls-macos-10.5.8-ppc.txt's button, as it is turned off and on.
    @Test func hilite() {
        let view = View()
        view.setActivated(false)
        #expect(view.hilite == .inactive && view.isEnabled)
        view.setEnabled(false)
        #expect(view.hilite == .inactive)
        view.setActivated(true)
        #expect(view.hilite == .disabled && view.isActive)
        view.setEnabled(true)
        #expect(view.hilite == .none)
        view.setHilite(.inactive)
        #expect(view.hilite == .inactive && !view.isActive && view.isEnabled)
        view.setHilite(.none)
        #expect(view.hilite == .none && view.isActive)
    }

    @Test func resizingAWindowLaysOutItsViews() throws {
        let tree = ViewTree(structure: ViewRect(x: 100, y: 78, width: 400, height: 322), content: ViewRect(x: 100, y: 100, width: 400, height: 300))
        let view = View()
        view.setFrame(ViewRect(x: 300, y: 260, width: 80, height: 20))
        var layout = ViewLayout()
        layout.left = SideBinding(.max)
        layout.right = SideBinding(.max)
        layout.top = SideBinding(.max)
        layout.bottom = SideBinding(.max)
        view.setLayout(layout)
        try #require(tree.content).addSubview(view)
        tree.place(structure: ViewRect(x: 50, y: 28, width: 500, height: 372), content: ViewRect(x: 50, y: 50, width: 500, height: 350))
        #expect(view.frame == ViewRect(x: 400, y: 310, width: 80, height: 20))
        #expect(ViewSpace.offset(from: .window(tree), to: .screen) == ViewPoint(x: 50, y: 28))
    }
}

@Suite struct ObjectClassTests {

    @Test func registering() throws {
        var classes = ObjectClasses<Int>()
        try classes.register("com.apple.hiview", base: nil, handler: nil, constructs: false)
        let view = try classes.register("probe.view", base: "com.apple.hiview", handler: 1, constructs: true)
        #expect(throws: ViewError.classExists) { try classes.register("probe.view", base: "com.apple.hiview", handler: 1, constructs: true) }
        let sub = try classes.register("probe.sub", base: "probe.view", handler: 2, constructs: true)
        #expect(throws: ViewError.parameter) { try classes.register("probe.x", base: "no.such", handler: 1, constructs: true) }
        #expect(throws: ViewError.parameter) { try classes.register("probe.c", base: "com.apple.hiview", handler: 1, constructs: false) }
        #expect(sub.lineage.map(\.identifier) == ["com.apple.hiview", "probe.view", "probe.sub"])
        #expect(sub.isKind(of: "probe.view") && !view.isKind(of: "probe.sub"))
        sub.addInstance()
        #expect(throws: ViewError.classHasInstances) { try classes.unregister(view) }
        sub.removeInstance()
        #expect(throws: ViewError.classHasSubclasses) { try classes.unregister(view) }
        try classes.unregister(sub)
        try classes.unregister(view)
        #expect(classes["probe.view"] == nil)
        #expect(throws: ViewError.parameter) { try classes.unregister(view) }
    }

    @Test func delegates() throws {
        var delegates = ObjectDelegates<String>()
        delegates.add("o", at: .before)
        delegates.add("o", at: .after)
        delegates.add("s", at: .before)
        #expect(delegates[.before] == ["s", "o"] && delegates[.after] == ["o"])
        try delegates.remove("o", at: .after)
        #expect(throws: ViewError.delegateNotFound) { try delegates.remove("o", at: .after) }
    }
}
