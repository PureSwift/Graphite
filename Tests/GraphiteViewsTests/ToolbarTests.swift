import GraphiteViews
import Testing

// HIToolbar.h: an item's attributes in the windows that share a toolbar, and
// the order the commands that cycle through a toolbar's displays go in.

@Suite struct ToolbarTests {

    @Test func bits() {
        #expect(ToolbarItemAttributes.all.rawValue == 255 && ToolbarItemAttributes.mutable.rawValue == 0b1110_0110)
        #expect(ToolbarItemAttributes.sendsCommandToUserFocus.rawValue == 16 && ToolbarItemAttributes.isSeparator.rawValue == 8)
    }

    @Test func onlySomeAttributesChange() {
        var item = ToolbarItemState(attributes: [.isSeparator, .disabled])
        let duplicates = item.change(set: .allowsDuplicates, clear: .disabled)
        let separator = item.change(set: [], clear: .isSeparator, inherit: [], in: 1)
        let inherited = item.change(set: [], clear: [], inherit: .isSeparator, in: 1)
        #expect(!duplicates && !separator && !inherited)
        #expect(item.attributes == [.isSeparator, .disabled] && item.overridden(in: 1) == [])
        let changed = item.change(set: .selected, clear: .disabled)
        #expect(changed && item.attributes == [.isSeparator, .selected])
    }

    @Test func aWindowHasItsOwn() {
        var item = ToolbarItemState(attributes: .disabled)
        item.change(set: .selected, clear: .disabled, inherit: [], in: 1)
        #expect(item.attributes(in: 1) == .selected && item.overridden(in: 1) == [.selected, .disabled])
        #expect(item.attributes(in: 2) == .disabled && item.overridden(in: 2) == [])
        // The other windows' attributes change under it.
        item.change(set: .anchoredLeft, clear: .disabled)
        #expect(item.attributes(in: 1) == [.selected, .anchoredLeft] && item.attributes(in: 2) == .anchoredLeft)
    }

    @Test func aWindowInheritsAgain() {
        var item = ToolbarItemState(attributes: .disabled)
        item.change(set: .selected, clear: .disabled, inherit: [], in: 1)
        item.change(set: [], clear: [], inherit: .disabled, in: 1)
        #expect(item.attributes(in: 1) == [.disabled, .selected] && item.overridden(in: 1) == .selected)
        // Inheriting wins over changing.
        item.change(set: .labelDisabled, clear: [], inherit: [.labelDisabled, .selected], in: 1)
        #expect(item.attributes(in: 1) == .disabled && item == ToolbarItemState(attributes: .disabled))
        item.change(set: .selected, clear: [], inherit: [], in: 1)
        item.forget(window: 1)
        #expect(item.attributes(in: 1) == .disabled)
    }

    @Test func displaysCycle() {
        let small = ToolbarDisplay(mode: .iconOnly, size: .small)
        #expect(ToolbarDisplay(mode: .iconOnly, size: .normal).smaller == small)
        #expect(ToolbarDisplay(mode: .iconOnly, size: .normal).larger == ToolbarDisplay(mode: .iconAndLabel, size: .small))
        #expect(ToolbarDisplay().smaller == ToolbarDisplay(mode: .iconAndLabel, size: .small))
        #expect(ToolbarDisplay().larger == ToolbarDisplay(mode: .labelOnly, size: .small))
        var display = small
        for _ in 0 ..< 6 { display = display.smaller }
        #expect(display == small && small.smaller.larger == small)
    }
}
