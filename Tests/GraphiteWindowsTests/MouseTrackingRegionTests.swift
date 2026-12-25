import Testing
import GraphiteCore
import Graphite2D
@testable import GraphiteWindows

// A mouse tracking region tells when the mouse enters and leaves it. A
// local region is in the window's coordinates and clipped to its content;
// a global one is in the screen's and clipped to its structure. A region
// may have a further clip, may be disabled, and is disposed of when its
// last owner releases it.
@Suite struct MouseTrackingRegionTests {
    private let origin = Point(v: 100, h: 200)
    private let content = Region(rect: Rect(top: 100, left: 200, bottom: 300, right: 500))
    private let structure = Region(rect: Rect(top: 78, left: 199, bottom: 301, right: 501))

    private func name(_ id: Int32, _ signature: FourCharCode = "test") -> MouseTrackingRegionID {
        MouseTrackingRegionID(signature: signature, id: id)
    }

    private func moved(_ list: MouseTrackingRegionList, _ v: Int16, _ h: Int16, over: Bool = true) -> [String] {
        list.mouseMoved(to: Point(v: v, h: h), isOverWindow: over, contentOrigin: origin, content: content, structure: structure)
            .map { "\($0.entered ? "in" : "out") \($0.region.id.id)" }
    }

    @Test func theMouseEntersAndLeaves() {
        var list = MouseTrackingRegionList()
        let first = MouseTrackingRegion(id: name(1), region: Region(rect: Rect(top: 10, left: 10, bottom: 50, right: 50)))
        let second = MouseTrackingRegion(id: name(2), region: Region(rect: Rect(top: 40, left: 40, bottom: 90, right: 90)))
        list.add(first)
        list.add(second)
        // A region is in the window once; another of its name is another region.
        list.add(first)
        #expect(list.regions.count == 2 && list.regions(named: name(1)).count == 1)
        var twins = list
        twins.add(MouseTrackingRegion(id: name(1), region: Region()))
        #expect(twins.regions(named: name(1)).count == 2 && list.regions(named: name(3)).isEmpty)
        #expect(moved(list, 0, 0).isEmpty)
        // Local (20, 20) is the screen's (120, 220).
        #expect(moved(list, 120, 220) == ["in 1"] && first.containsMouse)
        // Moving within tells nothing.
        #expect(moved(list, 125, 225).isEmpty)
        // Where they overlap: into the second, still in the first.
        #expect(moved(list, 145, 245) == ["in 2"])
        // Out of the first, on in the second; then out of both.
        #expect(moved(list, 160, 260) == ["out 1"])
        #expect(moved(list, 250, 450) == ["out 2"])
        // Leaving one for the other: the exit comes first.
        #expect(moved(list, 160, 260) == ["in 2"])
        #expect(moved(list, 120, 220) == ["out 2", "in 1"])
        // Over another window the mouse is in none.
        #expect(moved(list, 120, 220, over: false) == ["out 1"])
    }

    @Test func regionsAreClipped() {
        var list = MouseTrackingRegionList()
        // A local region that runs past the content is cut there.
        let wide = MouseTrackingRegion(id: name(1), region: Region(rect: Rect(top: -50, left: 0, bottom: 20, right: 400)))
        list.add(wide)
        #expect(moved(list, 90, 250).isEmpty)
        #expect(moved(list, 110, 250) == ["in 1"])
        // Its own clip cuts it further; none again is the standard clipping.
        wide.clip = Region(rect: Rect(top: 0, left: 100, bottom: 20, right: 400))
        #expect(moved(list, 110, 250) == ["out 1"])
        #expect(moved(list, 110, 350) == ["in 1"])
        wide.clip = nil
        #expect(moved(list, 110, 250).isEmpty && wide.containsMouse)
        // A global region is in the screen's coordinates, cut to the structure.
        var frame = MouseTrackingRegionList()
        frame.add(MouseTrackingRegion(id: name(2), region: Region(rect: Rect(top: 0, left: 0, bottom: 100, right: 600)),
                                      coordinates: .global))
        #expect(moved(frame, 50, 250).isEmpty)
        #expect(moved(frame, 80, 250) == ["in 2"])
    }

    @Test func aDisabledRegionTellsNothing() {
        var list = MouseTrackingRegionList()
        let region = MouseTrackingRegion(id: name(1), region: Region(rect: Rect(top: 10, left: 10, bottom: 50, right: 50)))
        list.add(region)
        #expect(moved(list, 120, 220) == ["in 1"])
        region.isEnabled = false
        #expect(!region.containsMouse && moved(list, 250, 450).isEmpty && moved(list, 120, 220).isEmpty)
        // Enabled with the mouse inside: an entry at the next move.
        region.isEnabled = true
        #expect(moved(list, 121, 221) == ["in 1"])
    }

    @Test func regionsOfASignatureChangeTogether() {
        var list = MouseTrackingRegionList()
        let rect = Region(rect: Rect(top: 10, left: 10, bottom: 50, right: 50))
        let mine = MouseTrackingRegion(id: name(1), region: rect), also = MouseTrackingRegion(id: name(2), region: rect)
        let other = MouseTrackingRegion(id: name(1, "othr"), region: rect)
        list.add(mine)
        list.add(also)
        list.add(other)
        list.move(signature: "test", dh: 100, dv: 0, clip: nil)
        #expect(mine.region.bounds == Rect(top: 10, left: 110, bottom: 50, right: 150) && also.region == mine.region)
        #expect(other.region == rect)
        list.clip(signature: "test", to: Region(rect: Rect(top: 0, left: 0, bottom: 20, right: 300)))
        #expect(mine.clip != nil && also.clip != nil && other.clip == nil)
        list.setEnabled(false, signature: "test")
        #expect(!mine.isEnabled && !also.isEnabled && other.isEnabled)
        // One kept by another owner stays when its signature is released.
        list.retain(also)
        let gone = list.release(signature: "test")
        #expect(gone.count == 1 && gone.first === mine)
        #expect(!list.contains(mine) && list.contains(also) && list.contains(other))
        let left = list.release(also)
        #expect(left && !list.contains(also) && list.regions.count == 1)
    }
}
