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
