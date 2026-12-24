import Testing
import GraphiteCore
@testable import GraphiteControls

// Carbon's embedding hierarchy: a root control, containers, and finding
// the deepest control a point is on.
@Suite struct ControlEmbeddingTests {

    private func box(_ rect: Rect) -> Control {
        let control = Control(kind: .button, bounds: rect)
        control.supportsEmbedding = true
        return control
    }

    @Test func controlsMadeAfterTheRootAreEmbeddedInIt() throws {
        let list = ControlList()
        let root = try list.createRoot()
        let first = Control(kind: .button, bounds: Rect(top: 0, left: 0, bottom: 20, right: 60))
        let second = Control(kind: .checkBox, bounds: Rect(top: 30, left: 0, bottom: 50, right: 60))
        list.add(first)
        list.add(second)
        #expect(first.superControl === root && second.superControl === root)
        #expect(root.subControls.map(ObjectIdentifier.init) == [first, second].map(ObjectIdentifier.init))
        #expect(list.count == 2)
        #expect(throws: MacError.rootAlreadyExists) { try list.createRoot() }
    }

    @Test func aRootCantBeMadeOverControlsAlreadyThere() {
        let list = ControlList()
        list.add(Control(kind: .button, bounds: Rect(top: 0, left: 0, bottom: 20, right: 60)))
        #expect(throws: MacError.controlsAlreadyExist) { try list.createRoot() }
        #expect(list.root == nil)
    }

    @Test func anInactiveContainerMakesWhatIsInItLatent() throws {
        let list = ControlList()
        _ = try list.createRoot()
        let group = box(Rect(top: 0, left: 0, bottom: 100, right: 100))
        let button = Control(kind: .button, bounds: Rect(top: 10, left: 10, bottom: 30, right: 60))
        list.add(group)
        list.add(button)
        try list.embed(button, in: group)
        group.deactivate()
        #expect(button.isActive && !button.isActiveInHierarchy)
        button.deactivate()
        group.activate()
        #expect(!button.isActiveInHierarchy)
        button.activate()
        #expect(button.isActiveInHierarchy)
    }

    @Test func embeddingsRules() throws {
        let list = ControlList()
        let root = try list.createRoot()
        let group = box(Rect(top: 0, left: 0, bottom: 100, right: 100))
        let button = Control(kind: .button, bounds: Rect(top: 10, left: 10, bottom: 30, right: 60))
        list.add(group)
        list.add(button)
        try list.embed(button, in: group)
        #expect(button.superControl === group && !root.subControls.contains { $0 === button })
        #expect(throws: MacError.cantEmbedRoot) { try list.embed(root, in: group) }
        #expect(throws: MacError.controlIsNotEmbedder) { try list.embed(group, in: button) }
        #expect(throws: MacError.cantEmbedIntoSelf) { try list.embed(group, in: group) }
        let inner = box(Rect(top: 5, left: 5, bottom: 50, right: 80))
        list.add(inner)
        try list.embed(inner, in: group)
        #expect(throws: MacError.cantEmbedIntoSelf) { try list.embed(group, in: inner) }
    }

    @Test func autoEmbeddingPicksTheSmallestContainer() throws {
        let list = ControlList()
        #expect(throws: MacError.noRootControl) {
            try list.autoEmbed(Control(kind: .button, bounds: Rect(top: 0, left: 0, bottom: 1, right: 1)))
        }
        let root = try list.createRoot()
        let outer = box(Rect(top: 0, left: 0, bottom: 200, right: 200))
        let inner = box(Rect(top: 10, left: 10, bottom: 100, right: 100))
        list.add(outer)
        list.add(inner)
        let button = Control(kind: .button, bounds: Rect(top: 20, left: 20, bottom: 40, right: 80))
        list.add(button)
        try list.autoEmbed(button)
        #expect(button.superControl === inner)
        let wide = Control(kind: .button, bounds: Rect(top: 150, left: 150, bottom: 300, right: 300))
        list.add(wide)
        try list.autoEmbed(wide)
        #expect(wide.superControl === root)
    }

    @Test func theDeepestControlIsFoundAndHiddenContainersHideTheirs() throws {
        let list = ControlList()
        _ = try list.createRoot()
        let group = box(Rect(top: 0, left: 0, bottom: 100, right: 100))
        let button = Control(kind: .button, bounds: Rect(top: 10, left: 10, bottom: 30, right: 60))
        list.add(group)
        list.add(button)
        try list.embed(button, in: group)
        #expect(list.findControl(at: Point(v: 20, h: 20))?.control === button)
        group.hide()
        #expect(list.findControl(at: Point(v: 20, h: 20)) == nil)
        #expect(!button.isVisibleInHierarchy)
        #expect(list.visibleControls().isEmpty)
    }

    @Test func disposingAContainerDisposesWhatIsInIt() throws {
        let list = ControlList()
        let root = try list.createRoot()
        let group = box(Rect(top: 0, left: 0, bottom: 100, right: 100))
        let button = Control(kind: .button, bounds: Rect(top: 10, left: 10, bottom: 30, right: 60))
        list.add(group)
        list.add(button)
        try list.embed(button, in: group)
        list.remove(group)
        #expect(list.count == 0 && root.subControls.isEmpty && button.superControl == nil)
    }
}
