import GraphiteViews
import Testing

// Layouts worked out for something other than a view of a tree, as the
// Control Manager's controls are. The frames are Mac OS X 10.5.8's
// (ReferenceTests/Carbon, HIView-macos-10.5.8-ppc.txt, "Layout").

@Suite struct ViewLayoutTests {

    private let superview = View()
    private let frame = ViewRect(x: 20, y: 10, width: 60, height: 30)

    private func grown(_ layout: ViewLayout) -> ViewRect {
        layout.frame(after: LayoutChange(view: superview, isSuperview: true, old: ViewRect(x: 0, y: 0, width: 200, height: 100),
                                         new: ViewRect(x: 0, y: 0, width: 300, height: 160)), from: frame)
    }

    @Test func sidesFollowTheSuperview() {
        var layout = ViewLayout()
        layout.right = SideBinding(.max)
        #expect(grown(layout) == ViewRect(x: 120, y: 10, width: 60, height: 30))
        layout.left = SideBinding(.min)
        #expect(grown(layout) == ViewRect(x: 20, y: 10, width: 160, height: 30))
    }

    @Test func scaleComesBeforePosition() {
        var layout = ViewLayout()
        layout.left = SideBinding(.min)
        layout.scaleX = AxisScale(ratio: 0.5)
        layout.scaleY = AxisScale(ratio: 0.5)
        layout.positionX = AxisPosition(.center)
        layout.positionY = AxisPosition(.center)
        #expect(grown(layout) == ViewRect(x: 75, y: 40, width: 150, height: 80))
    }

    @Test func onlyWhatIsNamedMatters() {
        let other = View()
        var layout = ViewLayout()
        layout.left = SideBinding(.min, to: other)
        let own = LayoutChange(view: other, isSuperview: false, old: frame, new: frame.offsetBy(ViewPoint(x: 10, y: 5)))
        #expect(layout.depends(on: own) && layout.frame(after: own, from: frame).origin.x == 30)
        #expect(!layout.depends(on: LayoutChange(view: superview, isSuperview: true, old: frame, new: frame)))
        #expect(!ViewLayout().depends(on: own))
    }
}
