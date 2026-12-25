import Testing
import GraphiteCore
import Graphite2D
import GraphiteControls

// The controls that show something more than they are worked: their
// definition IDs (ControlDefinitions.h), what value each keeps, where each
// is hit, and that each draws inside its rectangle.

@Suite struct DisplayControlTests {

    private let definition = StandardControlDefinition()

    @Test func definitionIDsNameTheKinds() {
        let kinds: [(Int16, ControlKind)] = [
            (144, .separator), (80, .progressBar), (81, .relevanceBar), (112, .chasingArrows), (224, .placard),
            (336, .windowHeader), (337, .windowListViewHeader), (96, .littleArrows),
            (64, .disclosureTriangle(isLeftFacing: false)), (65, .disclosureTriangle(isLeftFacing: true)),
        ]
        for (identifier, kind) in kinds {
            #expect(ControlKind(definitionID: identifier) == kind)
            #expect(kind.definitionID == identifier)
        }
        // The variants that toggle themselves are the same kinds.
        #expect(ControlKind(definitionID: 66) == .disclosureTriangle(isLeftFacing: false))
        #expect(ControlKind(definitionID: 67) == .disclosureTriangle(isLeftFacing: true))
    }

    @Test func valueKinds() {
        #expect(definition.valueKind(of: .separator) == .none)
        #expect(definition.valueKind(of: .chasingArrows) == .none)
        #expect(definition.valueKind(of: .placard) == .none)
        #expect(definition.valueKind(of: .progressBar) == .range)
        #expect(definition.valueKind(of: .littleArrows) == .range)
        #expect(definition.valueKind(of: .disclosureTriangle(isLeftFacing: false)) == .onOff)
    }

    @Test func hitTesting() {
        let bounds = Rect(top: 10, left: 10, bottom: 32, right: 23)
        func hit(_ kind: ControlKind, _ v: Int16, enabled: Bool = true) -> ControlPart {
            definition.hitTest(Point(v: v, h: 15), bounds: bounds, kind: kind, value: 0, minimum: 0, maximum: 10, isEnabled: enabled)
        }
        #expect(hit(.littleArrows, 12) == .upButton)
        #expect(hit(.littleArrows, 20) == .upButton)
        #expect(hit(.littleArrows, 21) == .downButton)
        #expect(hit(.littleArrows, 31) == .downButton)
        #expect(hit(.littleArrows, 40) == .none)
        #expect(hit(.littleArrows, 12, enabled: false) == .disabled)
        #expect(hit(.disclosureTriangle(isLeftFacing: false), 15) == .disclosureTriangle)
        #expect(ControlPart.disclosureTriangle.rawValue == 4)
        for kind in [ControlKind.separator, .progressBar, .relevanceBar, .chasingArrows, .placard, .windowHeader] {
            #expect(hit(kind, 15) == .none)
        }
    }

    @Test func eachDrawsInsideItsRectangle() {
        let area = Rect(top: 0, left: 0, bottom: 100, right: 200)
        let bounds = Rect(top: 20, left: 20, bottom: 40, right: 160)
        let kinds: [ControlKind] = [.separator, .progressBar, .relevanceBar, .chasingArrows, .placard, .windowHeader,
                                    .windowListViewHeader, .littleArrows, .disclosureTriangle(isLeftFacing: false),
                                    .disclosureTriangle(isLeftFacing: true)]
        for kind in kinds {
            let pixels = PixelBuffer(bounds: area, format: .argb32)
            pixels.fill(area, with: pixels.value(for: .white))
            let port = Port(pixels: pixels)
            let control = Control(kind: kind, bounds: bounds)
            control.maximum = 100
            control.value = 40
            control.draw(in: port)
            var inside = 0, outside = 0
            for v in area.top ..< area.bottom {
                for h in area.left ..< area.right where pixels.color(at: Point(v: v, h: h)) != .white {
                    if bounds.insetBy(dh: -4, dv: -4).contains(Point(v: v, h: h)) { inside += 1 } else { outside += 1 }
                }
            }
            #expect(inside > 0, "\(kind) drew nothing")
            #expect(outside == 0, "\(kind) drew outside its rectangle")
        }
    }

    @Test func aProgressBarLiesAlongItsLongerSide() {
        let wide = Control(kind: .progressBar, bounds: Rect(top: 0, left: 0, bottom: 12, right: 100))
        let tall = Control(kind: .progressBar, bounds: Rect(top: 0, left: 0, bottom: 100, right: 12))
        #expect(wide.progressTrack.isHorizontal)
        #expect(!tall.progressTrack.isHorizontal)
        #expect(Control(kind: .relevanceBar, bounds: wide.bounds).progressTrack.kind == .relevanceBar)
    }
}

// A slider: any variation of its definition ID is a slider; its thumb is
// the theme's, hit as the theme's track says; a point dragged to names the
// value under it, pinned to the range. A pop-up arrow's ID carries its
// direction and size.

@Suite struct SliderAndPopupArrowTests {

    @Test func definitionIDs() {
        for identifier in Int16(48) ... 63 { #expect(ControlKind(definitionID: identifier) == .slider) }
        #expect(ControlKind.slider.definitionID == 48)
        #expect(ControlKind(definitionID: 192) == .popupArrow(orientation: 0, isSmall: false))
        #expect(ControlKind(definitionID: 195) == .popupArrow(orientation: 3, isSmall: false))
        #expect(ControlKind(definitionID: 198) == .popupArrow(orientation: 2, isSmall: true))
        #expect(ControlKind.popupArrow(orientation: 1, isSmall: true).definitionID == 197)
        #expect(StandardControlDefinition().valueKind(of: .slider) == .range)
        #expect(StandardControlDefinition().valueKind(of: .popupArrow(orientation: 0, isSmall: false)) == .none)
    }

    private func slider(_ bounds: Rect, value: Int32) -> Control {
        let control = Control(kind: .slider, bounds: bounds)
        control.maximum = 100
        control.value = value
        return control
    }

    @Test func aSliderIsHitOnItsThumbAndItsTrack() {
        let control = slider(Rect(top: 20, left: 20, bottom: 46, right: 220), value: 50)
        #expect(control.sliderTrack.isHorizontal)
        let thumb = control.sliderTrack.thumbRegion.bounds
        let middle = Point(v: (thumb.top + thumb.bottom) / 2, h: (thumb.left + thumb.right) / 2)
        #expect(control.hitTest(middle) == .thumb)
        // The track is a lane narrower than the control.
        let lane = control.sliderTrack.dragRect
        let along = (lane.top + lane.bottom) / 2
        #expect(control.hitTest(Point(v: along, h: 30)) == .pageUp)
        #expect(control.hitTest(Point(v: along, h: 210)) == .pageDown)
        #expect(control.hitTest(Point(v: 10, h: 30)) == .none)
        control.disable()
        #expect(control.hitTest(middle) == .disabled)
        #expect(!slider(Rect(top: 0, left: 0, bottom: 200, right: 26), value: 0).sliderTrack.isHorizontal)
    }

    @Test func draggingNamesTheValueUnderThePoint() {
        let control = slider(Rect(top: 20, left: 20, bottom: 46, right: 220), value: 0)
        let low = control.value(at: Point(v: 30, h: 0)), high = control.value(at: Point(v: 30, h: 400))
        let middle = control.value(at: Point(v: 30, h: 120))
        #expect(low == 0 && high == 100)
        #expect(middle.map { (45 ... 55).contains($0) } == true)
        // The thumb put where a value says is found again under its middle.
        control.value = 30
        let thumb = control.sliderTrack.thumbRegion.bounds
        let found = control.value(at: Point(v: 30, h: (thumb.left + thumb.right) / 2))
        #expect(found.map { abs($0 - 30) <= 1 } == true)
        control.isReversed = true
        #expect(control.value(at: Point(v: 30, h: 0)) == 100)
        control.maximum = 0
        #expect(control.value(at: Point(v: 30, h: 100)) == nil)
    }

    @Test func theyDrawInsideTheirRectangles() {
        let area = Rect(top: 0, left: 0, bottom: 100, right: 260)
        let bounds = Rect(top: 20, left: 20, bottom: 46, right: 220)
        for kind in [ControlKind.slider, .popupArrow(orientation: 0, isSmall: false), .popupArrow(orientation: 3, isSmall: true)] {
            let pixels = PixelBuffer(bounds: area, format: .argb32)
            pixels.fill(area, with: pixels.value(for: .white))
            let control = Control(kind: kind, bounds: bounds)
            control.maximum = 100
            control.value = 40
            control.tickMarkCount = 5
            control.draw(in: Port(pixels: pixels))
            var inside = 0, outside = 0
            for v in area.top ..< area.bottom {
                for h in area.left ..< area.right where pixels.color(at: Point(v: v, h: h)) != .white {
                    if bounds.insetBy(dh: -4, dv: -12).contains(Point(v: v, h: h)) { inside += 1 } else { outside += 1 }
                }
            }
            #expect(inside > 0, "\(kind) drew nothing")
            #expect(outside == 0, "\(kind) drew outside its rectangle")
        }
    }
}

// A radio group counts the controls embedded in it and keeps one on: its
// value is that one's place, from 1. A checkbox group box is a group box
// whose title row is a checkbox.

@Suite struct RadioGroupAndCheckGroupBoxTests {

    @Test func definitionIDs() {
        #expect(ControlKind(definitionID: 416) == .radioGroup)
        #expect(ControlKind.radioGroup.definitionID == 416)
        #expect(ControlKind(definitionID: 161) == .checkGroupBox(isSecondary: false))
        #expect(ControlKind(definitionID: 165) == .checkGroupBox(isSecondary: true))
        #expect(ControlKind.checkGroupBox(isSecondary: true).definitionID == 165)
        #expect(StandardControlDefinition().valueKind(of: .radioGroup) == .range)
        #expect(StandardControlDefinition().valueKind(of: .checkGroupBox(isSecondary: false)) == .onOff)
    }

    private func group() throws -> (ControlList, Control, [Control]) {
        let list = ControlList()
        _ = try list.createRoot()
        let group = Control(kind: .radioGroup, bounds: Rect(top: 10, left: 10, bottom: 100, right: 200))
        list.add(group)
        let buttons = (0 ..< 3).map { index in
            Control(kind: .radioButton, bounds: Rect(top: 10 + Int16(index) * 20, left: 10, bottom: 28 + Int16(index) * 20, right: 200))
        }
        for button in buttons {
            list.add(button)
            try list.embed(button, in: group)
        }
        return (list, group, buttons)
    }

    @Test func aGroupCountsItsButtonsAndKeepsOneOn() throws {
        let (_, group, buttons) = try group()
        #expect(group.supportsEmbedding && group.maximum == 3 && group.value == 0)
        group.value = 2
        #expect(buttons.map(\.value) == [0, 1, 0])
        #expect(buttons[2].chooseInRadioGroup())
        #expect(group.value == 3 && buttons.map(\.value) == [0, 0, 1])
        group.value = 9
        #expect(group.value == 3)
        group.value = 0
        #expect(buttons.map(\.value) == [0, 0, 0])
        #expect(!group.chooseInRadioGroup())
    }

    @Test func removingAButtonKeepsTheChosenOne() throws {
        let (list, group, buttons) = try group()
        group.value = 3
        list.remove(buttons[0])
        #expect(group.maximum == 2 && group.value == 2 && buttons[2].value == 1)
        list.remove(buttons[2])
        #expect(group.maximum == 1 && group.value == 0 && buttons[1].value == 0)
    }

    @Test func aClickInAGroupFindsItsButton() throws {
        let (list, group, buttons) = try group()
        #expect(group.hitTest(Point(v: 20, h: 50)) == .none)
        let found = list.findControl(at: Point(v: 35, h: 50))
        #expect(found?.control === buttons[1])
    }

    @Test func aCheckGroupBoxIsHitOnItsTitleRow() {
        let box = Control(kind: .checkGroupBox(isSecondary: false), bounds: Rect(top: 20, left: 20, bottom: 120, right: 220),
                          title: "Options")
        #expect(box.supportsEmbedding && box.maximum == 1)
        #expect(box.hitTest(Point(v: 26, h: 40)) == .checkBox)
        #expect(box.hitTest(Point(v: 60, h: 40)) == .none)
        box.value = 1
        #expect(box.isOn)
        let area = Rect(top: 0, left: 0, bottom: 140, right: 260)
        let pixels = PixelBuffer(bounds: area, format: .argb32)
        pixels.fill(area, with: pixels.value(for: .white))
        box.draw(in: Port(pixels: pixels))
        var inside = 0, outside = 0
        for v in area.top ..< area.bottom {
            for h in area.left ..< area.right where pixels.color(at: Point(v: v, h: h)) != .white {
                if box.bounds.contains(Point(v: v, h: h)) { inside += 1 } else { outside += 1 }
            }
        }
        #expect(inside > 0 && outside == 0)
    }
}

// Mac OS X's disclosure and round buttons: no classic definition, a click
// anywhere in them is the button part, and a disclosure button's arrow
// turns over with its value. The arrow's directions are the documented
// look of the control; its exact pixels are the theme's.

@Suite struct DisclosureAndRoundButtonTests {

    private let area = Rect(top: 0, left: 0, bottom: 60, right: 60)
    private let bounds = Rect(top: 10, left: 10, bottom: 50, right: 50)

    private func drawn(_ control: Control) -> PixelBuffer {
        let pixels = PixelBuffer(bounds: area, format: .argb32)
        pixels.fill(area, with: pixels.value(for: .white))
        control.draw(in: Port(pixels: pixels))
        return pixels
    }

    private func values(_ pixels: PixelBuffer, rows: Range<Int16>) -> [UInt32] {
        var found: [UInt32] = []
        for v in rows {
            for h in area.left ..< area.right { found.append(pixels.value(at: Point(v: v, h: h)) ?? 0) }
        }
        return found
    }

    @Test func theyHaveNoClassicDefinition() {
        #expect(ControlKind.disclosureButton.definitionID == nil)
        #expect(ControlKind.roundButton(isLarge: false).definitionID == nil)
        #expect(ControlKind.button.definitionID == 0)
        let definition = StandardControlDefinition()
        #expect(definition.valueKind(of: .disclosureButton) == .onOff)
        #expect(definition.valueKind(of: .roundButton(isLarge: true)) == .none)
    }

    @Test func aClickIsTheButtonPart() {
        for kind in [ControlKind.disclosureButton, .roundButton(isLarge: false), .roundButton(isLarge: true)] {
            let control = Control(kind: kind, bounds: bounds)
            #expect(control.hitTest(Point(v: 30, h: 30)) == .button)
            #expect(control.hitTest(Point(v: 5, h: 5)) == .none)
            control.disable()
            #expect(control.hitTest(Point(v: 30, h: 30)) == .disabled)
        }
    }

    @Test func theDisclosureArrowTurnsOver() {
        let control = Control(kind: .disclosureButton, bounds: bounds)
        control.maximum = 1
        let closed = drawn(control)
        control.value = 1
        let disclosed = drawn(control)
        #expect(values(closed, rows: 0 ..< 60) != values(disclosed, rows: 0 ..< 60))
        // The same pixels are touched either way but for the arrow, whose
        // rows, upside down, are the other's.
        var rows: [Int16] = []
        for v in area.top ..< area.bottom where values(closed, rows: v ..< v + 1) != values(disclosed, rows: v ..< v + 1) {
            rows.append(v)
        }
        #expect(rows.count == 4 && rows.last == rows[0] + 4)
        guard let first = rows.first else { return }
        func arrow(_ pixels: PixelBuffer) -> [Int] {
            (first ..< first + 5).map { v in
                (area.left ..< area.right).filter { pixels.color(at: Point(v: v, h: $0)) == .black }.count
            }
        }
        // Seven pixels across, narrowing to its point: down, then up.
        #expect(arrow(closed) == [7, 5, 3, 1, 1] && arrow(disclosed) == [1, 1, 3, 5, 7])
        // The button sits halfway down a taller rectangle.
        var drawnRows: [Int16] = []
        for v in area.top ..< area.bottom where values(closed, rows: v ..< v + 1).contains(where: { $0 != closed.value(for: .white) }) {
            drawnRows.append(v)
        }
        #expect(abs(Int(drawnRows[0] - bounds.top) - Int(bounds.bottom - 1 - drawnRows[drawnRows.count - 1])) <= 1)
    }

    @Test func roundButtonsAreDrawnInTheirBounds() {
        var sizes: [[UInt32]] = []
        for isLarge in [false, true] {
            let pixels = drawn(Control(kind: .roundButton(isLarge: isLarge), bounds: bounds))
            var inside = 0, outside = 0
            for v in area.top ..< area.bottom {
                for h in area.left ..< area.right where pixels.color(at: Point(v: v, h: h)) != .white {
                    if bounds.insetBy(dh: -4, dv: -4).contains(Point(v: v, h: h)) { inside += 1 } else { outside += 1 }
                }
            }
            #expect(inside > 0 && outside == 0)
            sizes.append(values(pixels, rows: 0 ..< 60))
        }
        #expect(sizes[0] != sizes[1])
    }
}

// A pop-up menu's button shows its chosen item's text in place of its
// title, once it has one.

@Suite struct PopUpMenuTextTests {

    private func drawn(_ configure: (Control) -> Void) -> [UInt32] {
        let area = Rect(top: 0, left: 0, bottom: 40, right: 200)
        let pixels = PixelBuffer(bounds: area, format: .argb32)
        pixels.fill(area, with: pixels.value(for: .white))
        let control = Control(kind: .popUpMenu, bounds: Rect(top: 10, left: 10, bottom: 30, right: 190))
        configure(control)
        control.draw(in: Port(pixels: pixels))
        var values: [UInt32] = []
        for v in area.top ..< area.bottom {
            for h in area.left ..< area.right { values.append(pixels.value(at: Point(v: v, h: h)) ?? 0) }
        }
        return values
    }

    @Test func theChosenItemsTextIsShown() {
        let bare = drawn { _ in }
        let titled = drawn { $0.title = "Size" }
        let chosen = drawn { $0.text = Array("Large".utf8) }
        #expect(titled != bare && chosen != bare && chosen != titled)
        // The item's text takes the title's place.
        let both = drawn {
            $0.title = "Size"
            $0.text = Array("Large".utf8)
        }
        #expect(both == chosen)
    }
}

// An image well frames a picture and answers a click; a picture control
// stretches its picture over itself; a picture or icon control made not to
// track is hit nowhere.

@Suite struct ImageControlTests {

    /// A version 2 picture that paints its whole frame black.
    private func picture(_ frame: Rect) throws -> Picture {
        func word(_ value: Int16) -> [UInt8] { [UInt8(truncatingIfNeeded: value >> 8), UInt8(truncatingIfNeeded: value)] }
        let rect = word(frame.top) + word(frame.left) + word(frame.bottom) + word(frame.right)
        let bytes = [0, 0] + rect + [0x00, 0x11, 0x02, 0xFF, 0x0C, 0x00] + [UInt8](repeating: 0, count: 24)
            + [0x00, 0x31] + rect + [0x00, 0xFF]
        return try Picture(bytes: bytes)
    }

    @Test func definitionIDsAndParts() {
        #expect(ControlKind(definitionID: 176) == .imageWell)
        #expect(ControlKind(definitionID: 304) == .picture(tracks: true))
        #expect(ControlKind(definitionID: 305) == .picture(tracks: false))
        #expect(ControlKind(definitionID: 322) == .icon(tracks: true))
        #expect(ControlKind(definitionID: 325) == .icon(tracks: false))
        #expect(ControlKind.icon(tracks: false).definitionID == 321)
        let bounds = Rect(top: 10, left: 10, bottom: 60, right: 60), inside = Point(v: 30, h: 30)
        #expect(Control(kind: .imageWell, bounds: bounds).hitTest(inside) == .imageWell)
        #expect(Control(kind: .picture(tracks: true), bounds: bounds).hitTest(inside) == .picture)
        #expect(Control(kind: .picture(tracks: false), bounds: bounds).hitTest(inside) == .none)
        #expect(Control(kind: .icon(tracks: true), bounds: bounds).hitTest(inside) == .icon)
        #expect(Control(kind: .icon(tracks: false), bounds: bounds).hitTest(inside) == .none)
        #expect(ControlPart.picture.rawValue == 6 && ControlPart.icon.rawValue == 7 && ControlPart.imageWell.rawValue == 26)
    }

    @Test func whereThePictureGoes() throws {
        let small = try picture(Rect(top: 0, left: 0, bottom: 10, right: 20))
        let well = Control(kind: .imageWell, bounds: Rect(top: 10, left: 10, bottom: 60, right: 60))
        #expect(well.pictureDestination == nil)
        well.picture = small
        #expect(well.pictureDestination == Rect(top: 30, left: 25, bottom: 40, right: 45))
        well.picture = try picture(Rect(top: 0, left: 0, bottom: 100, right: 200))
        #expect(well.pictureDestination == Rect(top: 13, left: 13, bottom: 57, right: 57))
        let stretched = Control(kind: .picture(tracks: false), bounds: Rect(top: 10, left: 10, bottom: 60, right: 60))
        stretched.picture = small
        #expect(stretched.pictureDestination == stretched.bounds)
    }

    @Test func theyDrawTheirPictures() throws {
        let area = Rect(top: 0, left: 0, bottom: 80, right: 80)
        let bounds = Rect(top: 10, left: 10, bottom: 60, right: 60)
        for kind in [ControlKind.imageWell, .picture(tracks: true)] {
            let pixels = PixelBuffer(bounds: area, format: .argb32)
            pixels.fill(area, with: pixels.value(for: .white))
            let control = Control(kind: kind, bounds: bounds)
            control.picture = try picture(Rect(top: 0, left: 0, bottom: 10, right: 20))
            control.draw(in: Port(pixels: pixels))
            #expect(pixels.color(at: Point(v: 35, h: 35)) == .black, "\(kind) drew no picture")
            #expect(pixels.color(at: Point(v: 5, h: 5)) == .white && pixels.color(at: Point(v: 70, h: 70)) == .white)
        }
    }
}

// A bevel button's definition ID carries its bevel. A click does nothing
// to a push button's value, flips a toggling one's, and turns a sticky
// one on to stay.

@Suite struct BevelButtonTests {

    private let bounds = Rect(top: 10, left: 10, bottom: 50, right: 90)

    @Test func definitionIDs() {
        #expect(ControlKind(definitionID: 32) == .bevelButton(bevel: 0))
        #expect(ControlKind(definitionID: 33) == .bevelButton(bevel: 1))
        #expect(ControlKind(definitionID: 38) == .bevelButton(bevel: 2))
        #expect(ControlKind(definitionID: 35) == nil && ControlKind(definitionID: 39) == nil)
        #expect(ControlKind.bevelButton(bevel: 2).definitionID == 34)
        #expect(StandardControlDefinition().valueKind(of: .bevelButton(bevel: 1)) == .onOff)
        let button = Control(kind: .bevelButton(bevel: 1), bounds: bounds)
        #expect(button.maximum == 1 && button.hitTest(Point(v: 30, h: 40)) == .button)
        #expect(button.hitTest(Point(v: 60, h: 40)) == .none)
    }

    @Test func aClickFollowsTheBehavior() {
        let button = Control(kind: .bevelButton(bevel: 1), bounds: bounds)
        #expect(!button.clickBevelButton() && button.value == 0)
        button.bevelBehavior = .toggles
        #expect(button.clickBevelButton() && button.value == 1)
        #expect(button.clickBevelButton() && button.value == 0)
        button.bevelBehavior = .sticks
        #expect(button.clickBevelButton() && button.value == 1)
        #expect(!button.clickBevelButton() && button.value == 1)
        button.value = 0
        #expect(button.clickBevelButton() && button.value == 1)
        #expect(!Control(kind: .button, bounds: bounds).clickBevelButton())
    }

    @Test func itDrawsInsideItsRectangle() {
        let area = Rect(top: 0, left: 0, bottom: 70, right: 110)
        for bevel in UInt8(0) ... 2 {
            let pixels = PixelBuffer(bounds: area, format: .argb32)
            pixels.fill(area, with: pixels.value(for: .white))
            let button = Control(kind: .bevelButton(bevel: bevel), bounds: bounds, title: "Tool")
            button.draw(in: Port(pixels: pixels))
            var inside = 0, outside = 0
            for v in area.top ..< area.bottom {
                for h in area.left ..< area.right where pixels.color(at: Point(v: v, h: h)) != .white {
                    if bounds.contains(Point(v: v, h: h)) { inside += 1 } else { outside += 1 }
                }
            }
            #expect(inside > 0 && outside == 0, "bevel \(bevel)")
        }
    }
}

// A tabs control's definition ID carries the side its tabs are on and
// their size. Its value is the tab in front, from 1; a click on a tab
// answers the tab's number as its part; a disabled tab answers nothing.

@Suite struct TabsControlTests {

    private func tabs(_ direction: UInt8 = 0, isSmall: Bool = false) -> Control {
        let control = Control(kind: .tabs(direction: direction, isSmall: isSmall),
                              bounds: Rect(top: 10, left: 10, bottom: 210, right: 310))
        control.tabs = ["One", "Two", "Three"].map { Control.Tab(title: Array($0.utf8)) }
        return control
    }

    @Test func definitionIDs() {
        #expect(ControlKind(definitionID: 128) == .tabs(direction: 0, isSmall: false))
        #expect(ControlKind(definitionID: 131) == .tabs(direction: 1, isSmall: true))
        #expect(ControlKind(definitionID: 134) == .tabs(direction: 3, isSmall: false))
        #expect(ControlKind.tabs(direction: 2, isSmall: true).definitionID == 133)
        #expect(StandardControlDefinition().valueKind(of: .tabs(direction: 0, isSmall: false)) == .range)
    }

    @Test func theValueIsTheTabInFront() {
        let control = tabs()
        #expect(control.supportsEmbedding && control.maximum == 3 && control.value == 1)
        control.value = 3
        control.tabs.removeLast()
        #expect(control.maximum == 2 && control.value == 2)
        control.tabs = []
        #expect(control.maximum == 0 && control.value == 0)
        #expect(Control(kind: .tabs(direction: 0, isSmall: false), bounds: .zero).value == 0)
    }

    @Test func aClickOnATabAnswersItsNumber() {
        let control = tabs()
        let rects = control.tabRects
        #expect(rects.count == 3 && rects[0].left == 18 && rects[0].width == 90 && rects[0].height == 22)
        let second = Point(v: rects[1].top + 5, h: rects[1].left + 5)
        #expect(control.hitTest(second) == ControlPart(rawValue: 2))
        #expect(control.selectTab(part: ControlPart(rawValue: 2)) && control.value == 2)
        #expect(!control.selectTab(part: ControlPart(rawValue: 4)) && !control.selectTab(part: .none))
        #expect(control.hitTest(Point(v: 100, h: 100)) == .none)
        control.tabs[1].isEnabled = false
        #expect(control.hitTest(second) == .none)
        control.disable()
        #expect(control.hitTest(Point(v: rects[0].top + 5, h: rects[0].left + 5)) == .disabled)
    }

    @Test func thePaneLiesBesideTheTabs() {
        let bounds = Rect(top: 10, left: 10, bottom: 210, right: 310)
        #expect(tabs(0).tabPane == Rect(top: 32, left: 10, bottom: 210, right: 310))
        #expect(tabs(0, isSmall: true).tabPane.top == 28)
        #expect(tabs(1).tabPane == Rect(top: 10, left: 10, bottom: 188, right: 310))
        #expect(tabs(2).tabPane == Rect(top: 10, left: 10, bottom: 210, right: 283))
        #expect(tabs(3).tabPane == Rect(top: 10, left: 37, bottom: 210, right: 310))
        #expect(tabs(0).tabContent == Rect(top: 34, left: 12, bottom: 208, right: 308))
        for direction in UInt8(0) ... 3 {
            let control = tabs(direction)
            for rect in control.tabRects {
                #expect(bounds.union(rect) == bounds && rect.intersection(control.tabPane).isEmpty)
            }
        }
    }

    @Test func itDraws() {
        let area = Rect(top: 0, left: 0, bottom: 230, right: 330)
        for direction in UInt8(0) ... 3 {
            let pixels = PixelBuffer(bounds: area, format: .argb32)
            pixels.fill(area, with: pixels.value(for: .white))
            let control = tabs(direction)
            control.draw(in: Port(pixels: pixels))
            var drawn = 0, far = 0
            for v in area.top ..< area.bottom {
                for h in area.left ..< area.right where pixels.color(at: Point(v: v, h: h)) != .white {
                    if control.bounds.insetBy(dh: -10, dv: -10).contains(Point(v: v, h: h)) { drawn += 1 } else { far += 1 }
                }
            }
            #expect(drawn > 0 && far == 0, "direction \(direction)")
        }
    }
}
