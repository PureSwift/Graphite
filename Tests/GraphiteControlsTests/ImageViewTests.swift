import GraphiteCore
import Testing
import GraphiteControls

// HIImageViews.h: an image view is transparent, unscaled and never dimmed
// until it is told otherwise.

@Suite struct ImageViewTests {

    private let bounds = Rect(top: 10, left: 20, bottom: 30, right: 60)

    @Test func whereTheImageGoes() {
        var view = ImageView()
        #expect(view.destination(width: 100, height: 8, in: bounds) == Rect(top: 10, left: 20, bottom: 18, right: 120))
        view.scalesToFit = true
        #expect(view.destination(width: 100, height: 8, in: bounds) == bounds)
    }

    @Test func anOpaqueImageHasNoAlpha() {
        var view = ImageView()
        #expect(view.shownAlpha == 1 && !view.isOpaque)
        view.alpha = 0.25
        #expect(view.shownAlpha == 0.25)
        view.isOpaque = true
        #expect(view.shownAlpha == 1 && view.alpha == 0.25)
    }

    @Test func dimming() {
        var view = ImageView()
        #expect(!view.isDimmed(isEnabled: false, isActive: false))
        view.transforms = .onDisable
        #expect(view.isDimmed(isEnabled: false, isActive: true) && !view.isDimmed(isEnabled: true, isActive: false))
        view.transforms = .onDeactivate
        #expect(!view.isDimmed(isEnabled: false, isActive: true) && view.isDimmed(isEnabled: true, isActive: false))
    }

    @Test func theViewsAsControls() {
        let image = Control(kind: .imageView, bounds: bounds), scroll = Control(kind: .scrollView, bounds: bounds)
        #expect(!image.supportsEmbedding && scroll.supportsEmbedding)
        for view in [image, scroll] {
            #expect(view.kind?.definitionID == nil && view.hitTest(Point(v: 15, h: 25)) == .none && !view.supportsFocus)
        }
    }
}
