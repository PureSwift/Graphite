// A control: the rectangle it occupies in its window, its value and its
// range, its title and its reference value, its visibility, enabling and
// activity, and the action procedure the classic's TrackControl called as
// the user worked the control. The host draws it and tracks it; the
// definition gives its parts' shapes, and the Control Manager keeps the
// rest.

import GraphiteCore
import GraphiteAppearance
import Graphite2D
import GraphiteText
import GraphiteViews

#if canImport(Glibc)
import Glibc
#elseif canImport(Musl)
import Musl
#elseif canImport(Darwin)
import Darwin
#endif

public final class Control {

    /// The kind of control the standard definition functions draw; a
    /// control a host defines of its own keeps nil here.
    public let kind: ControlKind?

    /// The shape of the control's parts. The standard kinds share one.
    public let definition: any ControlDefinition

    /// The control's rectangle, in its owner's local coordinates
    /// (GetControlBounds, SetControlBounds, MoveControl, SizeControl).
    public internal(set) var bounds: Rect

    /// GetControlValue, SetControlValue: the control's setting — a button's
    /// 0, a checkbox's or radio button's 0 or 1, a scroll bar's place in
    /// its range, a pop-up menu's chosen item from 1.
    public var value: Int32 {
        get { kind == .segmented ? Int32(segments.selection) : pinnedValue }
        set {
            let old = value
            defer { if newValue != old { tell(.value) } }
            if kind == .segmented {
                segments.selection = Int(newValue)
                return
            }
            pinnedValue = min(max(newValue, minimum), max(minimum, maximum))
            if kind == .radioGroup { turnOnChosenButton() }
        }
    }

    private var pinnedValue: Int32 = 0

    /// GetControlMinimum, SetControlMinimum. A scroll bar's value moves into
    /// the new range, as Mac OS 9.2.2 moved it.
    public var minimum: Int32 = 0 {
        didSet {
            pinScrollBar()
            if minimum != oldValue { tell(.value) }
        }
    }

    /// GetControlMaximum, SetControlMaximum. A scroll bar whose maximum
    /// meets its minimum is inactive, as the classic's definition made it,
    /// and active again when the range opens. A pop-up menu keeps its
    /// menu's resource ID in its minimum and its title's width in its
    /// maximum, so a maximum below a minimum is allowed: the classic's own
    /// fields were the program's to read.
    ///
    /// A scroll bar's value moves into the new range, and to a maximum that
    /// is below the minimum.
    public var maximum: Int32 = 0 {
        didSet {
            pinScrollBar()
            if maximum != oldValue { tell(.value) }
        }
    }

    private func pinScrollBar() {
        if kind == .scrollBar { pinnedValue = min(max(pinnedValue, minimum), maximum) }
    }

    /// A static text control's text, MacRoman bytes, apart from its
    /// title (kControlStaticTextTextTag); for a pop-up menu, its chosen
    /// item's text, shown in the button in place of the title. Setting an
    /// edit text control's text puts the insertion point at its end.
    public var text: [UInt8] {
        get { editing.text }
        set { editing.setText(newValue) }
    }

    /// The text, with an edit text control's selection.
    var editing = TextEditBuffer()

    /// SetControlFontStyle's style; the system font at first.
    public var fontStyle = ControlFontStyle()

    /// kControlUsesOwningWindowsFontVariant: whether the text is in the
    /// owner's port's font while the font style has no flags.
    public var usesOwnersFont = false

    /// The text settings the control's text is drawn with in a port.
    func textSettings(in port: Port) -> TextSettings {
        guard usesOwnersFont, fontStyle.flags.isEmpty else { return fontStyle.textSettings }
        return port.text
    }

    /// How far a scrolling text box has scrolled.
    var scrolling = ScrollingTextState()

    /// A clock's moment and flags.
    var clock = ClockState()

    /// The part with the keyboard focus, none without it; the control's
    /// list sets it, one control at a time.
    public internal(set) var focusedPart: ControlPart = .none

    /// Whether a control that isn't edit text takes the keyboard focus, as
    /// a program's own control can say it does.
    public var takesFocus = false

    /// The host's answer, for a control that isn't edit text, when the
    /// focus comes or goes. It is given the part asked for, `.nextPart`,
    /// `.previousPart`, or none when the focus is taken away, and answers
    /// the part that now has it, or none. Without it the control takes
    /// the part asked for, or its part 1 for the next or previous one.
    public var focusHandler: ((ControlPart) -> ControlPart)?

    /// What a click does to a bevel button.
    public enum BevelBehavior: Sendable {
        /// kControlBehaviorPushbutton: nothing to its value.
        case pushes
        /// kControlBehaviorToggles: turns it on, or off again.
        case toggles
        /// kControlBehaviorSticky: turns it on, to stay on until its value
        /// is set to 0.
        case sticks
    }

    public var bevelBehavior = BevelBehavior.pushes

    /// A click on a bevel button came up inside it: its value changes as
    /// its behavior says. Whether it changed.
    @discardableResult
    public func clickBevelButton() -> Bool {
        guard case .bevelButton = kind else { return false }
        let old = value
        switch bevelBehavior {
        case .pushes: break
        case .toggles: value = value == 0 ? 1 : 0
        case .sticks: value = 1
        }
        return value != old
    }

    /// A segmented control's segments. Its maximum is their number.
    public var segments = Segments() {
        didSet {
            guard kind == .segmented else { return }
            maximum = Int32(clamping: segments.count)
            segmentPictures = segmentPictures.filter { $0.key <= segments.count }
            partGraphics = partGraphics.filter { $0.key <= segments.count }
        }
    }

    /// The list a combo box shows.
    public var comboBoxList = ComboBoxList()

    /// How an image view shows its image.
    public var imageView = ImageView()

    /// A search field's icons and descriptive text.
    public var searchField = SearchField()

    /// The pictures segments show before their labels, by their numbers.
    public var segmentPictures: [Int: Picture] = [:]

    /// The picture an image well or a picture control shows, if any.
    public var picture: Picture?

    /// What the host draws in an image well, a button or an icon control,
    /// in the place of a picture.
    public var graphic: ControlGraphic?

    /// What the host draws before the titles of a segmented view's segments
    /// or of a tabs control's tabs, by their numbers. A segment's picture
    /// comes first.
    public var partGraphics: [Int: ControlGraphic] = [:]

    /// How a button puts its graphic and its title together.
    public var graphicLayout = ControlGraphicLayout()

    /// Where an image well's or a picture control's picture is drawn. A
    /// picture control stretches it over the control. A well shows it at
    /// its own size in the middle, or shrunk to the well's inside when it
    /// is larger; that choice is ours, no capture showing the Mac's.
    public var pictureDestination: Rect? {
        guard let picture else { return nil }
        let inside: Rect
        switch kind {
        case .imageWell: inside = bounds.insetBy(dh: 3, dv: 3)
        case .bevelButton: inside = themeButton?.contentBounds ?? bounds
        default: return bounds
        }
        guard !inside.isEmpty else { return nil }
        let width = min(Int(picture.frame.width), Int(inside.width)), height = min(Int(picture.frame.height), Int(inside.height))
        let left = Int(inside.left) + (Int(inside.width) - width) / 2, top = Int(inside.top) + (Int(inside.height) - height) / 2
        return Rect(top: Int16(clamping: top), left: Int16(clamping: left), bottom: Int16(clamping: top + height),
                    right: Int16(clamping: left + width))
    }

    /// Which way a slider's thumb points: down or right, up or left, or
    /// neither.
    public var thumbDirection: ThemeThumbDirection = .downward

    /// The number of tick marks along a slider, none below two.
    public var tickMarkCount = 0

    /// Whether a slider's values run the other way along it.
    public var isReversed = false

    /// GetControlReference, SetControlReference: whatever the program
    /// keeps with the control. A pop-up menu keeps its menu's resource ID.
    public var reference: Int32 = 0

    /// GetControlTitle, SetControlTitle.
    public var title: PascalString {
        didSet { tell(.title) }
    }

    /// Told after each change of the control (`ControlChange`).
    public var changeHandler: ((Control, ControlChange) -> Void)?

    /// ShowControl and HideControl.
    public internal(set) var isVisible = true

    /// EnableControl and DisableControl. A disabled control draws dimmed
    /// and is hit nowhere.
    public internal(set) var isEnabled = true

    /// ActivateControl and DeactivateControl: an active control is the
    /// one its window's user can work. An inactive one draws as the
    /// classic's inactive controls did, but is hit as ever.
    public internal(set) var isActive = true

    /// GetSuperControl: the control this one is embedded in, nil for a
    /// root control or one in the classic's plain list.
    public internal(set) weak var superControl: Control?
    /// The one HIViewSetNextFocus has the focus go to after it.
    weak var nextFocus: Control?

    /// The controls embedded in this one, the first embedded first
    /// (CountSubControls, GetIndexedSubControl from 1). The last is drawn
    /// in front and hit first.
    public internal(set) var subControls: [Control] = []

    /// Whether other controls can be embedded in this one: a root control,
    /// and those whose definition says so (kControlSupportsEmbedding).
    public var supportsEmbedding = false

    /// Whether the control and every control it is embedded in are shown:
    /// a hidden embedder hides what is in it.
    public var isVisibleInHierarchy: Bool {
        isVisible && (superControl?.isVisibleInHierarchy ?? true)
    }

    /// Whether the control and every control it is embedded in are
    /// active. A control whose container is inactive is latent: it is
    /// active again when the container is, unless it was deactivated
    /// itself.
    public var isActiveInHierarchy: Bool {
        isActive && (superControl?.isActiveInHierarchy ?? true)
    }

    /// Whether `other` is this control or embedded in it, at any depth.
    public func contains(_ other: Control) -> Bool {
        var each: Control? = other
        while let current = each {
            if current === self { return true }
            each = current.superControl
        }
        return false
    }

    /// HiliteControl: the part drawn pressed, as TrackControl pressed a
    /// button while the mouse was down in it; none while it isn't.
    public internal(set) var hilitedPart: ControlPart = .none

    /// SetControlCommandID; 0 is none.
    public var commandID: GraphiteCore.FourCharCode = GraphiteCore.FourCharCode(rawValue: 0)

    /// SetControlID: the signature and the ID the Control Manager finds a
    /// control by (GetControlByID).
    public var identifier: (signature: GraphiteCore.FourCharCode, id: Int32)?

    /// SetControlAction, GetControlAction: the procedure the classic's
    /// TrackControl called over and over as the user held the control —
    /// the part and the reference constant its work took. The host calls
    /// it as it tracks.
    public var action: (@Sendable (_ part: ControlPart, _ reference: Int32) -> Void)?

    /// The control's part a point of its owner is on — FindControl's
    /// answer for this control alone — or none.
    public func hitTest(_ point: Point) -> ControlPart {
        if case .tabs = kind {
            guard bounds.contains(point) else { return .none }
            guard isEnabled else { return .disabled }
            for (index, rect) in tabRects.enumerated() where rect.contains(point) && tabs[index].isEnabled {
                return ControlPart(rawValue: Int16(index + 1))
            }
            return .none
        }
        if kind == .slider {
            guard bounds.contains(point) else { return .none }
            guard isEnabled else { return .disabled }
            switch sliderTrack.part(at: point) {
            case .thumb: return .thumb
            case .pageUp: return .pageUp
            case .pageDown: return .pageDown
            default: return .none
            }
        }
        if isScrollingText {
            guard bounds.contains(point) else { return .none }
            guard isEnabled else { return .disabled }
            return textScrollBar?.hitTest(point) ?? .none
        }
        if clockType != nil { return clockPart(at: point) }
        if kind == .segmented { return segmentPart(at: point) }
        if kind == .comboBox { return comboBoxPart(at: point) }
        if kind == .searchField { return searchFieldPart(at: point) }
        guard let kind else { return .none }
        return definition.hitTest(point, bounds: bounds, kind: kind, value: value,
                                  minimum: minimum, maximum: maximum, isEnabled: isEnabled)
    }

    public init(kind: ControlKind, bounds: Rect, title: PascalString = "",
                definition: (any ControlDefinition)? = nil) {
        self.kind = kind
        self.definition = definition ?? StandardControlDefinition()
        self.bounds = bounds
        self.title = title
        // A button's maximum is 1 and a checkbox's or radio button's 1
        // too, as the classic's resources kept them: on.
        var isBevel = false
        if case .bevelButton = kind { isBevel = true }
        self.maximum = isBevel || [.button, .checkBox, .radioButton, .checkGroupBox(isSecondary: false),
                                   .checkGroupBox(isSecondary: true)].contains(kind) ? 1 : 0
        // Panes, group boxes, radio groups, scroll views and data browsers
        // hold other controls.
        var isTabs = false
        if case .tabs = kind { isTabs = true }
        supportsEmbedding = isTabs || [.userPane, .groupBox, .secondaryGroupBox, .radioGroup, .scrollView, .dataBrowser,
                                       .checkGroupBox(isSecondary: false), .checkGroupBox(isSecondary: true),
                                       .popUpGroupBox(isSecondary: false), .popUpGroupBox(isSecondary: true)].contains(kind)
    }

    /// A control of the host's own definition: no standard kind, whatever
    /// shape the definition gives it.
    public init(bounds: Rect, definition: any ControlDefinition) {
        self.kind = nil
        self.definition = definition
        self.bounds = bounds
        title = PascalString()
        maximum = 0
    }

    // MARK: Tabs

    /// One tab of a tabs control.
    public struct Tab: Sendable, Equatable {
        /// The tab's title, MacRoman bytes.
        public var title: [UInt8]
        /// Whether the tab answers a click.
        public var isEnabled: Bool

        public init(title: [UInt8], isEnabled: Bool = true) {
            self.title = title
            self.isEnabled = isEnabled
        }
    }

    /// A tabs control's tabs. Its maximum is their number, and its value,
    /// the tab in front, stays among them: 1 once there is a tab.
    public var tabs: [Tab] = [] {
        didSet {
            guard case .tabs = kind else { return }
            maximum = Int32(tabs.count)
            partGraphics = partGraphics.filter { $0.key <= tabs.count }
            pinnedValue = tabs.isEmpty ? 0 : min(max(pinnedValue, 1), maximum)
        }
    }

    /// A click on a tab's part brings that tab to the front. Whether the
    /// part was a tab's.
    @discardableResult
    public func selectTab(part: ControlPart) -> Bool {
        guard case .tabs = kind, part.rawValue >= 1, Int(part.rawValue) <= tabs.count else { return false }
        value = Int32(part.rawValue)
        return true
    }

    /// The layout of a tabs control. The sizes are ours, no capture giving
    /// the Mac's: the strip of tabs is 22 points deep (18 for small tabs,
    /// 27 on a side, where the theme's tabs are that wide); the tabs are
    /// equal, at most 90 points long, and start 8 points in.
    private var tabStrip: (depth: Int16, length: Int16, isSideways: Bool, direction: UInt8) {
        guard case .tabs(let direction, let isSmall) = kind else { return (0, 0, false, 0) }
        let isSideways = direction >= 2
        let room = max(0, (isSideways ? Int(bounds.height) : Int(bounds.width)) - 16)
        let length = tabs.isEmpty ? 0 : min(90, room / tabs.count)
        return (isSideways ? 27 : (isSmall ? 18 : 22), Int16(length), isSideways, direction)
    }

    /// Each tab's rectangle, in the order of the tabs.
    public var tabRects: [Rect] {
        let strip = tabStrip
        return tabs.indices.map { index in
            let start = 8 + Int16(index) * strip.length
            switch strip.direction {
            case 0: return Rect(top: bounds.top, left: bounds.left + start, bottom: bounds.top + strip.depth,
                                right: bounds.left + start + strip.length)
            case 1: return Rect(top: bounds.bottom - strip.depth, left: bounds.left + start, bottom: bounds.bottom,
                                right: bounds.left + start + strip.length)
            case 2: return Rect(top: bounds.top + start, left: bounds.right - strip.depth,
                                bottom: bounds.top + start + strip.length, right: bounds.right)
            default: return Rect(top: bounds.top + start, left: bounds.left, bottom: bounds.top + start + strip.length,
                                 right: bounds.left + strip.depth)
            }
        }
    }

    /// The pane the tabs belong to: the control less its strip of tabs.
    public var tabPane: Rect {
        let strip = tabStrip
        var pane = bounds
        switch strip.direction {
        case 0: pane.top = min(pane.bottom, pane.top + strip.depth)
        case 1: pane.bottom = max(pane.top, pane.bottom - strip.depth)
        case 2: pane.right = max(pane.left, pane.right - strip.depth)
        default: pane.left = min(pane.right, pane.left + strip.depth)
        }
        return pane
    }

    /// Where a tab's contents go: the pane inside its frame, two points in.
    public var tabContent: Rect {
        let pane = tabPane
        guard pane.width > 4, pane.height > 4 else { return pane }
        return pane.insetBy(dh: 2, dv: 2)
    }

    // MARK: Radio groups

    /// Turns on the button a radio group's value names and the others off.
    private func turnOnChosenButton() {
        for (index, button) in subControls.enumerated() {
            button.value = Int32(index + 1) == pinnedValue ? 1 : 0
        }
    }

    /// A radio group's buttons are about to change: the one that is on.
    func chosenButton() -> Control? {
        guard kind == .radioGroup, pinnedValue >= 1, Int(pinnedValue) <= subControls.count else { return nil }
        return subControls[Int(pinnedValue) - 1]
    }

    /// A radio group's buttons changed: its maximum is their number, and
    /// its value the place of the one that was on, or 0 if it left.
    func buttonsChanged(chosen: Control?) {
        guard kind == .radioGroup else { return }
        maximum = Int32(subControls.count)
        pinnedValue = chosen.flatMap { button in subControls.firstIndex { $0 === button } }.map { Int32($0 + 1) } ?? 0
        turnOnChosenButton()
    }

    /// A click on a control in a radio group chooses it: the group's
    /// value becomes its place. False for a control in no radio group.
    @discardableResult
    public func chooseInRadioGroup() -> Bool {
        guard let group = superControl, group.kind == .radioGroup,
              let index = group.subControls.firstIndex(where: { $0 === self }) else { return false }
        group.value = Int32(index + 1)
        return true
    }

    // MARK: Checkbox group boxes

    /// The row at the top of a checkbox group box its checkbox and title
    /// are in. The whole row answers a click, to its ends.
    public static func checkGroupTitle(in bounds: Rect) -> Rect {
        Rect(top: bounds.top, left: min(bounds.right, bounds.left &+ 8), bottom: min(bounds.bottom, bounds.top &+ 16),
             right: max(bounds.left, bounds.right &- 8))
    }

    /// The button at the top of a pop-up group box. Its height is the
    /// theme's pop-up button's, which draws two points above itself; its
    /// width, at most 160 points, is ours.
    public static func popUpGroupButton(in bounds: Rect) -> Rect {
        let row = checkGroupTitle(in: bounds)
        return Rect(top: min(bounds.bottom, bounds.top &+ 2), left: row.left, bottom: min(bounds.bottom, bounds.top &+ 22),
                    right: min(row.right, row.left &+ 160))
    }

    // MARK: Sliders

    /// The theme's track a slider is: along the longer side of its
    /// rectangle, with its thumb, pointing as `thumbDirection` says.
    public var sliderTrack: ThemeTrack {
        var attributes: ThemeTrackAttributes = [.showThumb]
        if bounds.width >= bounds.height { attributes.insert(.horizontal) }
        if isReversed { attributes.insert(.rightToLeft) }
        return ThemeTrack(kind: .slider, bounds: bounds, minimum: minimum, maximum: maximum, value: value,
                          attributes: attributes, thumbDirection: thumbDirection)
    }

    // MARK: Value

    /// GetControlValue's kind: what the control keeps.
    public var valueKind: ControlValueKind {
        kind.map { definition.valueKind(of: $0) } ?? .none
    }

    /// SetControlValue, as the classic pinned it: a value below the
    /// minimum or above the maximum stops at its edge. Kept for the
    /// layer that exports Carbon, which sets the property directly.
    public func setValue(_ newValue: Int32) {
        value = min(max(newValue, minimum), max(minimum, maximum))
    }

    /// The value a scroll bar's thumb is dragged to, at a point of the
    /// bar: the place in its range the point names, the thumb centered
    /// under the point as it is dragged. Not for a control without a
    /// thumb.
    public func value(at point: Point) -> Int32? {
        if kind == .slider {
            guard maximum > minimum else { return nil }
            let track = sliderTrack
            let lane = track.dragRect, thumb = track.thumbRegion.bounds
            let position = track.isHorizontal
                ? Int32(point.h) - Int32(lane.left) - Int32(thumb.width) / 2
                : Int32(point.v) - Int32(lane.top) - Int32(thumb.height) / 2
            return min(max(track.liveValue(at: position), minimum), maximum)
        }
        guard kind == .scrollBar, maximum > minimum else { return nil }
        let vertical = bounds.height >= bounds.width
        let travel = (vertical ? bounds.height : bounds.width) - 2 * 16
        guard travel > 0 else { return value }
        let thumbLength = 16
        let offset = vertical ? Int(point.v) - Int(bounds.top) - 16
                             : Int(point.h) - Int(bounds.left) - 16
        let centered = min(max(offset - thumbLength / 2, 0), Int(travel - thumbLength))
        let place = Int32(Double(centered) * Double(maximum - minimum) / Double(travel - thumbLength))
        return min(max(minimum + place, minimum), maximum)
    }

    /// A checkbox's or radio button's on-or-off answer.
    public var isOn: Bool {
        value != 0
    }

    /// Whether the control can be worked: visible, enabled and active.
    public var isLive: Bool {
        isVisible && isEnabled && isActive
    }

    // MARK: Changes

    /// MoveControl: the control's top left moves to (h, v), its size kept.
    public func move(h: Int16, v: Int16) {
        bounds.offset(dh: h &- bounds.left, dv: v &- bounds.top)
    }

    /// SizeControl: the control takes a new size, its top left kept.
    public func size(width: Int16, height: Int16) {
        bounds = Rect(top: bounds.top, left: bounds.left,
                      bottom: bounds.top + height, right: bounds.left + width)
    }

    /// ShowControl.
    public func show() { tracking(\.isVisibleInHierarchy, .visibility) { isVisible = true } }

    /// HideControl.
    public func hide() { tracking(\.isVisibleInHierarchy, .visibility, inwards: false) { isVisible = false } }

    /// EnableControl.
    public func enable() { tracking(\.isEnabledInHierarchy, .enabled) { isEnabled = true } }

    /// DisableControl.
    public func disable() { tracking(\.isEnabledInHierarchy, .enabled) { isEnabled = false } }

    /// ActivateControl.
    public func activate() { tracking(\.isActiveInHierarchy, .activity) { isActive = true } }

    /// DeactivateControl.
    public func deactivate() { tracking(\.isActiveInHierarchy, .activity) { isActive = false } }

    /// HiliteControl: the part drawn pressed.
    public func hilite(_ part: ControlPart) {
        let old = hilitedPart
        hilitedPart = part
        if part != old { tell(.hilite(from: old)) }
    }
}
