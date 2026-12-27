// A control's parts, as FindControl answers them and a control definition
// reports them: the whole of a button, a checkbox or a radio button; the
// arrows, the pages and the thumb of a scroll bar; the pop-up menu's menu
// part. The classic's part codes are the Carbon appearance's: inButton 10,
// inCheckBox 11, inUpButton 20, inDownButton 21, inPageUp 22, inPageDown
// 23, inThumb — the indicator — 129.

import GraphiteCore

/// A part of a control, as FindControl and TrackControl answer with and
/// the Control Manager's routines take (ControlPartCode). 0 is no part.
public struct ControlPart: Hashable, Sendable {

    /// The part code: 0 no part, 10 a button, 11 a checkbox or radio
    /// button, 20 and 21 a scroll bar's arrows, 22 and 23 its pages, 129
    /// its thumb, 254 the whole control drawn disabled, 255 inactive.
    public var rawValue: Int16

    public init(rawValue: Int16) {
        self.rawValue = rawValue
    }

    public init(_ rawValue: Int16) {
        self.rawValue = rawValue
    }

    /// kControlNoPart: no part, the whole control's own code too
    /// (kControlEntireControl).
    public static var none: ControlPart { ControlPart(0) }
    /// kControlPicturePart: the whole of a picture control.
    public static var picture: ControlPart { ControlPart(6) }
    /// kControlIconPart: the whole of an icon control.
    public static var icon: ControlPart { ControlPart(7) }
    /// kControlImageWellPart: the whole of an image well.
    public static var imageWell: ControlPart { ControlPart(26) }
    /// kControlListBoxPart: the whole of a list box.
    public static var listBox: ControlPart { ControlPart(24) }
    /// kControlListBoxDoubleClickPart: a list box clicked twice.
    public static var listBoxDoubleClick: ControlPart { ControlPart(25) }
    /// inButton, kControlButtonPart: the whole of a button.
    public static var button: ControlPart { ControlPart(10) }
    /// inCheckBox, kControlCheckBoxPart: the whole of a checkbox or radio
    /// button.
    public static var checkBox: ControlPart { ControlPart(11) }
    /// inUpButton, kControlUpButtonPart: the up arrow of a vertical scroll
    /// bar, the left arrow of a horizontal one.
    public static var upButton: ControlPart { ControlPart(20) }
    /// inDownButton, kControlDownButtonPart.
    public static var downButton: ControlPart { ControlPart(21) }
    /// inPageUp, kControlPageUpPart: the gray area above the thumb.
    public static var pageUp: ControlPart { ControlPart(22) }
    /// inPageDown, kControlPageDownPart.
    public static var pageDown: ControlPart { ControlPart(23) }
    /// inThumb, kControlIndicatorPart, kAppearancePartIndicator: the
    /// scroll box, or a slider's indicator.
    public static var thumb: ControlPart { ControlPart(129) }
    /// kAppearancePartMetaDisabled: the whole control, drawn disabled.
    public static var disabled: ControlPart { ControlPart(254) }
    /// kAppearancePartMetaInactive: the whole control, drawn inactive.
    public static var inactive: ControlPart { ControlPart(255) }
}

/// The kinds of control the standard definition functions draw, as the
/// classic's control definition IDs named them: a control definition
/// function's resource ID in the upper 12 bits of the ID and a variation
/// code in the lower 4. GetNewControl reads one from a 'CNTL' resource;
/// the layer that exports Carbon turns a procID into this.
public enum ControlKind: Hashable, Sendable {

    /// pushButProc: a button.
    case button
    /// checkBoxProc.
    case checkBox
    /// radioButProc.
    case radioButton
    /// scrollBarProc: vertical or horizontal, as its rectangle is tall or
    /// wide.
    case scrollBar
    /// popupMenuProc: a pop-up menu, holding its menu's resource ID.
    case popUpMenu
    /// kControlUserPaneProc: a pane that holds other controls and whose
    /// drawing and hit testing are the host's.
    case userPane
    /// kControlGroupBoxTextTitleProc: a primary group box, a titled frame
    /// that holds other controls.
    case groupBox
    /// kControlGroupBoxSecondaryTextTitleProc: a secondary group box.
    case secondaryGroupBox
    /// kControlStaticTextProc: text that can't be edited.
    case staticText
    /// kControlEditTextProc, and kControlEditTextPasswordProc for a
    /// password: text the user types.
    case editText(isPassword: Bool)
    /// kControlSeparatorLineProc: a line between groups of controls,
    /// vertical or horizontal as its rectangle is tall or wide.
    case separator
    /// kControlProgressBarProc: how far along something is.
    case progressBar
    /// kControlRelevanceBarProc: how well something matches.
    case relevanceBar
    /// kControlChasingArrowsProc: the sign of work with no known end.
    case chasingArrows
    /// kControlPlacardProc: a raised rectangle that holds information.
    case placard
    /// kControlWindowHeaderProc: the strip at the top of a window's content.
    case windowHeader
    /// kControlWindowListViewHeaderProc: the header of a window shown as a
    /// list.
    case windowListViewHeader
    /// kControlLittleArrowsProc: a pair of arrows that step a value up and
    /// down.
    case littleArrows
    /// kControlTriangleProc: a disclosure triangle, closed (0) or open (1),
    /// pointing right when closed, or left for the left-facing variant.
    case disclosureTriangle(isLeftFacing: Bool)
    /// kControlRadioGroupProc: holds radio buttons and keeps one of them
    /// on; its value is that one's place among them, from 1, or 0.
    case radioGroup
    /// kControlGroupBoxCheckBoxProc and its secondary relative: a group
    /// box whose title is a checkbox.
    case checkGroupBox(isSecondary: Bool)
    /// kControlGroupBoxPopupButtonProc and its secondary relative: a group
    /// box whose title is a pop-up menu, the chosen item its value.
    case popUpGroupBox(isSecondary: Bool)
    /// kControlClockTimeProc and its relatives: a time or a date.
    case clock(ClockType)
    /// kControlScrollTextBoxProc, and kControlScrollTextBoxAutoScrollProc
    /// for one that scrolls itself: text that can't be edited, in a box.
    case scrollingText(autoScrolls: Bool)
    /// kControlListBoxProc, and kControlListBoxAutoSizeProc for one made as
    /// high as whole cells: the frame of a list its host keeps and draws.
    case listBox(sizesItself: Bool)
    /// kControlBevelButtonSmallBevelProc and its relatives: a button with a
    /// small (0), normal (1) or large (2) bevel, which pushes, toggles or
    /// stays down as its behavior says.
    case bevelButton(bevel: UInt8)
    /// kControlTabLargeProc and its relatives: a pane with a row of tabs
    /// on its north (0), south (1), east (2) or west (3) side. Its value
    /// is the tab in front, from 1.
    case tabs(direction: UInt8, isSmall: Bool)
    /// kControlImageWellProc: an image in a framed well.
    case imageWell
    /// kControlPictureProc and kControlPictureNoTrackProc: a picture, which
    /// answers a click or doesn't.
    case picture(tracks: Bool)
    /// kControlIconProc and its relatives: an icon, which answers a click
    /// or doesn't.
    case icon(tracks: Bool)
    /// kControlSliderProc: a thumb dragged along a track to set a value,
    /// lying along the longer side of its rectangle.
    case slider
    /// kControlPopupArrowEastProc and its relatives: an arrow that marks a
    /// pop-up menu, pointing east (0), west (1), north (2) or south (3).
    case popupArrow(orientation: UInt8, isSmall: Bool)
    /// A disclosure button, Mac OS X's: an arrow button that is closed (0)
    /// or disclosed (1). It has no classic definition.
    case disclosureButton
    /// A round button, Mac OS X's, of the normal or the large size. It has
    /// no classic definition.
    case roundButton(isLarge: Bool)
    /// A segmented view, Mac OS X's: a row of buttons that push, toggle,
    /// stick or are on one at a time. It has no classic definition.
    case segmented
    /// A combo box, Mac OS X's: text to type, with a button that shows a list
    /// to choose it from. It has no classic definition.
    case comboBox
    /// A search field, Mac OS X's: text to type between a search and a cancel
    /// icon. It has no classic definition.
    case searchField
    /// A view that shows an image, Mac OS X's. The image is the host's to
    /// draw.
    case imageView
    /// A view that scrolls the one in it, Mac OS X's, with scroll bars that
    /// are controls in it too. It draws nothing itself.
    case scrollView
    /// A data browser: items in a list with columns, or in columns of their
    /// own. The host draws it.
    case dataBrowser
    /// A view of styled text to edit, Mac OS X's. The host keeps the text and
    /// draws it. It has no classic definition.
    case textView

    /// The control definition ID: 16 times the definition function's
    /// resource ID, plus the variation code. useWFont (8), the variation
    /// that draws the title in the window's font, isn't Graphite's: the
    /// definition draws with the system font, as the standard ones did.
    public var definitionID: Int16? {
        switch self {
        case .button: return 0
        case .checkBox: return 1
        case .radioButton: return 2
        case .scrollBar: return 16
        case .popUpMenu: return 1008
        case .userPane: return 256
        case .groupBox: return 160
        case .secondaryGroupBox: return 164
        case .staticText: return 288
        case .editText(let isPassword): return isPassword ? 274 : 272
        case .separator: return 144
        case .progressBar: return 80
        case .relevanceBar: return 81
        case .chasingArrows: return 112
        case .placard: return 224
        case .windowHeader: return 336
        case .windowListViewHeader: return 337
        case .littleArrows: return 96
        case .disclosureTriangle(let isLeftFacing): return isLeftFacing ? 65 : 64
        case .slider: return 48
        case .radioGroup: return 416
        case .imageWell: return 176
        case .tabs(let direction, let isSmall): return 128 + Int16(direction & 3) * 2 + (isSmall ? 1 : 0)
        case .bevelButton(let bevel): return 32 + Int16(min(bevel, 2))
        case .picture(let tracks): return tracks ? 304 : 305
        case .icon(let tracks): return tracks ? 320 : 321
        case .checkGroupBox(let isSecondary): return isSecondary ? 165 : 161
        case .popUpGroupBox(let isSecondary): return isSecondary ? 166 : 162
        case .listBox(let sizesItself): return sizesItself ? 353 : 352
        case .scrollingText(let autoScrolls): return autoScrolls ? 433 : 432
        case .dataBrowser: return 464
        case .clock(let type): return 240 + Int16(type.rawValue)
        case .popupArrow(let orientation, let isSmall): return 192 + Int16(orientation & 3) + (isSmall ? 4 : 0)
        case .disclosureButton, .roundButton, .segmented, .comboBox, .searchField, .imageView, .scrollView, .textView: return nil
        }
    }

    /// The kind of the classic's control definition ID, with its variation
    /// bits: the standard kinds read exactly, and a useWFont variation
    /// (the ID plus 8) reads as its kind; anything else is nil, the
    /// definition the host brings.
    public init?(definitionID: Int16) {
        switch definitionID {
        case 0, 8: self = .button
        case 464, 472: self = .dataBrowser
        case 1, 9: self = .checkBox
        case 2, 10: self = .radioButton
        case 16, 24: self = .scrollBar
        case 1008, 1008 + 8: self = .popUpMenu
        case 256: self = .userPane
        case 160: self = .groupBox
        case 164: self = .secondaryGroupBox
        case 288: self = .staticText
        case 272: self = .editText(isPassword: false)
        case 274: self = .editText(isPassword: true)
        case 144: self = .separator
        case 80: self = .progressBar
        case 81: self = .relevanceBar
        case 112: self = .chasingArrows
        case 224: self = .placard
        case 336: self = .windowHeader
        case 337: self = .windowListViewHeader
        case 96: self = .littleArrows
        // 66 and 67 are the variants that toggle themselves, which is the
        // host's to do.
        case 64, 66: self = .disclosureTriangle(isLeftFacing: false)
        case 65, 67: self = .disclosureTriangle(isLeftFacing: true)
        // A slider's variation bits (live feedback, tick marks, reversed,
        // no direction) are settings of the control, not kinds.
        case 48 ... 63: self = .slider
        case 416: self = .radioGroup
        case 176: self = .imageWell
        case 128 ... 135: self = .tabs(direction: UInt8((definitionID - 128) / 2), isSmall: definitionID % 2 == 1)
        // 4 more puts the button's menu on its right, a setting.
        case 32 ... 34, 36 ... 38: self = .bevelButton(bevel: UInt8(definitionID & 3))
        case 304, 305: self = .picture(tracks: definitionID == 304)
        // An icon from a color icon, a suite or an icon reference: which
        // is the content's matter, not the kind's.
        case 320 ... 325: self = .icon(tracks: definitionID % 2 == 0)
        case 161: self = .checkGroupBox(isSecondary: false)
        case 165: self = .checkGroupBox(isSecondary: true)
        case 162: self = .popUpGroupBox(isSecondary: false)
        case 166: self = .popUpGroupBox(isSecondary: true)
        case 352, 353: self = .listBox(sizesItself: definitionID == 353)
        case 432, 433: self = .scrollingText(autoScrolls: definitionID == 433)
        case 240 ... 243: self = .clock(ClockType(rawValue: UInt8(definitionID - 240)) ?? .hourMinute)
        case 192 ... 199: self = .popupArrow(orientation: UInt8((definitionID - 192) & 3), isSmall: definitionID >= 196)
        default: return nil
        }
    }
}

public extension ControlPart {
    /// kControlTrianglePart: a disclosure triangle.
    static let disclosureTriangle = ControlPart(rawValue: 4)
}

/// The kinds of value a control keeps, which the routines that read one
/// answer differently by: a button keeps none; a checkbox or radio button
/// an on-or-off one; a scroll bar a range.
public enum ControlValueKind: Hashable, Sendable {

    /// A control with no setting to read.
    case none

    /// On or off, as GetControlValue answers 1 or 0.
    case onOff

    /// A value in a range, as a scroll bar's or a dial's is.
    case range
}
