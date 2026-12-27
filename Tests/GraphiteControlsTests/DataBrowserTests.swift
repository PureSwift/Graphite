// The data browser as a control.

import GraphiteControls
import GraphiteCore
import Testing

@Suite struct DataBrowserControlTests {

    @Test func itsDefinition() {
        #expect(ControlKind.dataBrowser.definitionID == 464)
        #expect(ControlKind(definitionID: 464) == .dataBrowser)
        #expect(ControlKind(definitionID: 472) == .dataBrowser)
    }

    @Test func itHoldsItsScrollBars() {
        let browser = Control(kind: .dataBrowser, bounds: Rect(left: 0, top: 0, right: 100, bottom: 100))
        #expect(browser.supportsEmbedding)
    }
}
