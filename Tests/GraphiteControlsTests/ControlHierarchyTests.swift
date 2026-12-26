import GraphiteCore
import GraphiteControls
import Testing

// Moving controls with what is embedded in them. The orders are those
// Mac OS X 10.5.8 gave for the same calls (ReferenceTests/Carbon,
// HIView-macos-10.5.8-ppc.txt), which lists views from the back by index.

@Suite struct ControlHierarchyTests {

    private let list = ControlList()
    private let root: Control, a: Control, b: Control, d: Control

    init() throws {
        func make() -> Control {
            let made = Control(bounds: Rect(top: 0, left: 0, bottom: 20, right: 20), definition: StandardControlDefinition())
            made.supportsEmbedding = true
            return made
        }
        root = try list.createRoot()
        (a, b, d) = (make(), make(), make())
        for each in [a, b, d] { list.add(each) }
    }

    private var order: String {
        root.subControls.map { $0 === a ? "a" : $0 === b ? "b" : "d" }.joined()
    }

    @Test func orders() throws {
        #expect(order == "abd")
        try a.order(.above)
        #expect(order == "bda")
        try a.order(.below)
        #expect(order == "abd")
        try a.order(.above, b)
        #expect(order == "bad")
        try d.order(.below, b)
        #expect(order == "dba")
        try b.order(.below, a)
        #expect(order == "dba")
        #expect(throws: MacError.parameter) { try a.order(.above, a) }
        try list.embed(b, in: a)
        #expect(throws: MacError.parameter) { try a.order(.above, b) }
        #expect(throws: MacError.parameter) { try root.order(.above) }
    }

    @Test func aWithdrawnControlKeepsWhatIsInIt() throws {
        try list.embed(b, in: a)
        try list.withdraw(a)
        #expect(a.superControl == nil && b.superControl === a && list.controls.map(ObjectIdentifier.init) == [ObjectIdentifier(d)])
        try list.insert(a, into: d)
        #expect(a.superControl === d && b.superControl === a && list.count == 3)
        #expect(throws: MacError.cantEmbedRoot) { try list.withdraw(root) }
        #expect(throws: MacError.cantEmbedIntoSelf) { try list.insert(a, into: b) }
        d.supportsEmbedding = false
        #expect(throws: MacError.controlIsNotEmbedder) { try list.insert(b, into: d) }
    }

    @Test func theRootCanBeInAFrame() throws {
        let frame = Control(bounds: Rect(top: -20, left: 0, bottom: 100, right: 100), definition: StandardControlDefinition())
        try list.enclose(rootIn: frame)
        #expect(root.superControl === frame && frame.contains(a) && list.root === root && list.count == 3)
        frame.hide()
        #expect(!a.isVisibleInHierarchy)
        #expect(throws: MacError.noRootControl) { try ControlList().enclose(rootIn: frame) }
    }

    @Test func aRectangleIsKeptAsGiven() {
        let wide = Rect(top: 0, left: -30000, bottom: 10, right: 30000)
        a.place(wide)
        #expect(a.bounds == wide)
    }

    @Test func controlsMoveBetweenWindows() throws {
        let other = ControlList()
        let content = try other.createRoot()
        try list.embed(b, in: a)
        try list.withdraw(a)
        try other.insert(a, into: content)
        #expect(content.contains(b) && other.count == 2 && list.count == 1)
    }
}
