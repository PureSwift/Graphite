import GraphiteControls
import Testing

@Test func userPaneFeaturesAndCallbacks() {
    var pane = UserPane(initialValue: Int16(bitPattern: 0x85BE))
    #expect(pane.features == 0x85BE)
    let draw: UInt32 = 0x6472_6177
    #expect(pane.callback(for: draw) == 0)
    let installed = pane.setCallback(0x1234, for: draw)
    #expect(installed)
    #expect(pane.callback(for: draw) == 0x1234)
    #expect(pane.callback(for: 0x7472_616B) == 0)
    #expect(pane.callback(for: 0) == nil)
    let unsupported = pane.setCallback(1, for: 0)
    #expect(!unsupported)
    let cleared = pane.setCallback(0, for: draw)
    #expect(cleared)
    #expect(pane.callback(for: draw) == 0)
}
