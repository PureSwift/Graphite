// Editing a Multilingual Text Engine document the way a user does: typing,
// cutting and pasting, and changing styles, each step kept for undo and
// redo, plus finding text and converting it to the data types programs
// ask for.

import GraphiteCore

/// What an undoable step did, by the Multilingual Text Engine's action keys.
public enum TXNAction: UInt32, Sendable {
    case typing = 0
    case cut = 1
    case paste = 2
    case clear = 3
    case changeFont = 4
    case changeColor = 5
    case changeSize = 6
    case changeStyle = 7
    case alignLeft = 8
    case alignCenter = 9
    case alignRight = 10
    case drop = 11
    case move = 12
    case fontFeature = 13
    case fontVariation = 14
    /// A group of steps the program named.
    case group = 1024
}

/// A document's text, runs and selection at one moment.
struct TXNSnapshot {
    var units: [UInt16]
    var styles: TextEditStyleRuns
    var selection: Range<Int>
}

/// One step of the undo history.
public struct TXNUndoStep {
    public let action: TXNAction
    /// The name the program gave a group.
    public let name: String?
    let before: TXNSnapshot
    var after: TXNSnapshot
}

extension TXNObject {
    var snapshot: TXNSnapshot { TXNSnapshot(units: units, styles: styles, selection: selection) }

    func restore(_ state: TXNSnapshot) {
        replaceAll(state.units, styles: state.styles)
        select(state.selection)
    }

    private func replaceAll(_ text: [UInt16], styles runs: TextEditStyleRuns) {
        replaceUnits(0..<units.count, with: text, styles: nil)
        styles = runs
    }

    /// Records a step from a state to the current one: typing joins the
    /// typing before it; inside a group, the group takes the step.
    func record(_ action: TXNAction, from before: TXNSnapshot, text: Bool) {
        redoSteps.removeAll()
        if text { textChanges += 1 } else { styleChanges += 1 }
        if var group = openGroup {
            group.after = snapshot
            openGroup = group
            return
        }
        if action == .typing, isTyping, var last = undoSteps.popLast(), last.action == .typing {
            last.after = snapshot
            undoSteps.append(last)
            return
        }
        undoSteps.append(TXNUndoStep(action: action, name: nil, before: before, after: snapshot))
        changeCount += 1
        isTyping = action == .typing
    }

    /// Ends a run of typing, so the next typed text is a step of its own.
    public func endTyping() { isTyping = false }

    // MARK: Edits

    /// Puts text in place of the selection, as the user does; refused in a
    /// read-only document.
    @discardableResult
    public func type(_ text: [UInt16], action: TXNAction = .typing, styles given: [TextEditStyleRun]? = nil) -> Bool {
        guard !readOnly else { return false }
        if action != .typing { endTyping() }
        let before = snapshot
        let range = selection
        guard text.count <= Int(Self.endOffset) - (units.count - range.count) else { return false }
        if text.isEmpty && range.isEmpty { return false }
        replaceUnits(range, with: text, styles: given)
        let caret = range.lowerBound + text.count
        select(caret..<caret)
        record(action, from: before, text: true)
        if action != .typing { endTyping() }
        return true
    }

    /// Removes the character before the insertion point, or the selection.
    @discardableResult
    public func deleteBackward() -> Bool {
        guard !readOnly else { return false }
        if selection.isEmpty {
            guard selection.lowerBound > 0 else { return false }
            var start = selection.lowerBound - 1
            if start > 0, UTF16.isTrailSurrogate(units[start]), UTF16.isLeadSurrogate(units[start - 1]) { start -= 1 }
            select(start..<selection.upperBound)
        }
        return type([])
    }

    /// Removes the character after the insertion point, or the selection.
    @discardableResult
    public func deleteForward() -> Bool {
        guard !readOnly else { return false }
        if selection.isEmpty {
            guard selection.upperBound < units.count else { return false }
            var end = selection.upperBound + 1
            if end < units.count, UTF16.isLeadSurrogate(units[end - 1]), UTF16.isTrailSurrogate(units[end]) { end += 1 }
            select(selection.lowerBound..<end)
        }
        return type([])
    }

    /// Gives a range what a mode takes from a style; with an empty range,
    /// sets the style the next typed text takes.
    @discardableResult
    public func setStyle(_ style: TextEditStyle, mode: TextEditStyleMode, range: Range<Int>, action: TXNAction) -> Bool {
        guard range.upperBound <= units.count else { return false }
        endTyping()
        guard !range.isEmpty else {
            let current = insertionStyle ?? styles.style(before: range.lowerBound)
            insertionStyle = current.applying(style, mode: mode)
            return true
        }
        let before = snapshot
        styles.set(style, mode: mode, from: range.lowerBound, to: range.upperBound, length: units.count)
        record(action, from: before, text: false)
        return true
    }

    /// The style runs a range covers, from its start.
    public func runs(in range: Range<Int>) -> [TextEditStyleRun] {
        guard !range.isEmpty else {
            return [TextEditStyleRun(start: 0, style: insertionStyle ?? styles.style(before: range.lowerBound))]
        }
        return styles.indices(from: range.lowerBound, to: range.upperBound).map {
            TextEditStyleRun(start: max(styles.runs[$0].start - range.lowerBound, 0), style: styles.runs[$0].style)
        }
    }

    /// Each run a range covers, clipped to it, by offset.
    public func runRanges(in range: Range<Int>) -> [(range: Range<Int>, style: TextEditStyle)] {
        guard !range.isEmpty else { return [(range, styles.style(at: range.lowerBound))] }
        return styles.indices(from: range.lowerBound, to: range.upperBound).map { index in
            let start = max(styles.runs[index].start, range.lowerBound)
            let end = min(styles.end(ofRun: index, length: units.count), range.upperBound)
            return (start..<end, styles.runs[index].style)
        }
    }

    // MARK: Keys

    /// A key the user typed: Backspace and Delete take away the selection
    /// or the character on their side; the arrows move the insertion point
    /// (left and right collapse a selection to its start or end; up and
    /// down move a line in `layout`); Return types a return; other control
    /// characters do nothing; anything else replaces the selection. True
    /// when the text changed.
    @discardableResult
    public func key(_ unit: UInt16, layout: TextEditLayout, destination: Rect, lineHeight: Int,
                    alignment: TextEditAlignment) -> Bool {
        func caret(_ offset: Int) {
            endTyping()
            select(offset..<offset)
        }
        switch unit {
        case 0x08: return deleteBackward()
        case 0x7F: return deleteForward()
        case 0x1C:
            var to = selection.isEmpty ? max(selection.lowerBound - 1, 0) : selection.lowerBound
            if selection.isEmpty, to > 0, UTF16.isTrailSurrogate(units[to]) { to -= 1 }
            caret(to)
            return false
        case 0x1D:
            var to = selection.isEmpty ? min(selection.upperBound + 1, units.count) : selection.upperBound
            if selection.isEmpty, to < units.count, UTF16.isTrailSurrogate(units[to]) { to += 1 }
            caret(to)
            return false
        case 0x1E, 0x1F:
            let up = unit == 0x1E
            caret(layout.offset(movingVertically: up ? -1 : 1, from: up ? selection.lowerBound : selection.upperBound,
                                in: destination, lineHeight: lineHeight, alignment: alignment))
            return false
        case 0x0D, 0x09: return type([unit])
        case ..<0x20: return false
        default: return type([unit])
        }
    }

    /// The word around an offset, which a double click selects: letters,
    /// digits, the underscore and the apostrophe.
    public func word(around offset: Int) -> Range<Int> {
        func isWord(_ index: Int) -> Bool {
            let unit = units[index]
            if unit == 0x5F || unit == 0x27 { return true }
            guard let scalar = Unicode.Scalar(unit) else { return UTF16.isLeadSurrogate(unit) || UTF16.isTrailSurrogate(unit) }
            return scalar.properties.isAlphabetic || scalar.properties.numericType != nil
        }
        var start = min(max(offset, 0), units.count), end = start
        while start > 0 && isWord(start - 1) { start -= 1 }
        while end < units.count && isWord(end) { end += 1 }
        return start..<end
    }

    /// Selects a range, ending any typing.
    public func choose(_ range: Range<Int>) {
        endTyping()
        select(range.clamped(to: 0..<units.count))
    }

    // MARK: Undo

    /// The step undo would take back; none while a group is open.
    public var undoableStep: TXNUndoStep? { openGroup == nil ? undoSteps.last : nil }

    /// The step redo would do again; none while a group is open.
    public var redoableStep: TXNUndoStep? { openGroup == nil ? redoSteps.last : nil }

    @discardableResult
    public func undo() -> Bool {
        guard openGroup == nil, let step = undoSteps.popLast() else { return false }
        endTyping()
        restore(step.before)
        redoSteps.append(step)
        changeCount = max(changeCount - 1, 0)
        return true
    }

    @discardableResult
    public func redo() -> Bool {
        guard openGroup == nil, let step = redoSteps.popLast() else { return false }
        endTyping()
        restore(step.after)
        undoSteps.append(step)
        changeCount += 1
        return true
    }

    public func clearUndo() {
        undoSteps.removeAll()
        redoSteps.removeAll()
        endTyping()
    }

    /// Starts a named group of steps that undo as one; groups don't nest.
    @discardableResult
    public func beginGroup(named name: String) -> Bool {
        guard openGroup == nil else { return false }
        endTyping()
        openGroup = TXNUndoStep(action: .group, name: name, before: snapshot, after: snapshot)
        return true
    }

    /// Ends the open group; one that changed nothing leaves no step.
    @discardableResult
    public func endGroup() -> Bool {
        guard let group = openGroup else { return false }
        openGroup = nil
        if group.before.units != group.after.units || group.before.styles != group.after.styles {
            undoSteps.append(group)
            changeCount += 1
            if let name = group.name { actionCounts[name, default: 0] += 1 }
        }
        return true
    }

    // MARK: Counts

    /// How many times steps of a group name have been done.
    public func count(ofGroup name: String) -> Int { actionCounts[name] ?? 0 }

    public func clearCount(ofGroup name: String) { actionCounts[name] = nil }

    /// How many text and style changes there have been.
    public func count(text: Bool, style: Bool) -> Int { (text ? textChanges : 0) + (style ? styleChanges : 0) }

    public func clearCounts(text: Bool, style: Bool) {
        if text { textChanges = 0 }
        if style { styleChanges = 0 }
    }

    public func clearChangeCount() { changeCount = 0 }

    // MARK: Finding

    /// The first match of a text in a range: optionally ignoring case, and
    /// only where neither end touches a letter or digit.
    public func find(_ pattern: [UInt16], in range: Range<Int>, ignoringCase: Bool, entireWord: Bool) -> Range<Int>? {
        guard !pattern.isEmpty, range.count >= pattern.count, range.upperBound <= units.count else { return nil }
        func fold(_ unit: UInt16) -> UInt16 {
            guard ignoringCase, let scalar = Unicode.Scalar(unit) else { return unit }
            let lowered = String(scalar).lowercased().utf16
            return lowered.count == 1 ? lowered.first! : unit
        }
        let wanted = pattern.map(fold)
        func isWord(_ index: Int) -> Bool {
            guard index >= 0, index < units.count, let scalar = Unicode.Scalar(units[index]) else { return false }
            return scalar.properties.isAlphabetic || scalar.properties.numericType != nil
        }
        var start = range.lowerBound
        while start + wanted.count <= range.upperBound {
            var matched = true
            for offset in 0..<wanted.count where fold(units[start + offset]) != wanted[offset] {
                matched = false
                break
            }
            if matched, !entireWord || (!isWord(start - 1) && !isWord(start + wanted.count)) {
                return start..<start + wanted.count
            }
            start += 1
        }
        return nil
    }

    // MARK: Data

    /// A range of the text as 'TEXT' (Mac OS Roman, '?' for what it can't
    /// hold) or 'utxt' (UTF-16 in this machine's order) bytes.
    public func data(in range: Range<Int>, type: UInt32) -> [UInt8]? {
        guard range.upperBound <= units.count else { return nil }
        let slice = Array(units[range])
        switch type {
        case 0x5445_5854: return Self.romanBytes(slice)
        case 0x7574_7874: return slice.withUnsafeBytes { Array($0) }
        default: return nil
        }
    }

    /// Each unit as one Mac OS Roman byte, '?' for what that can't hold, so
    /// a byte's offset is its unit's.
    public static func romanBytes(_ units: [UInt16]) -> [UInt8] {
        units.map { unit in
            if unit < 0x80 { return UInt8(unit) }
            guard let scalar = Unicode.Scalar(unit), let byte = MacRoman.encode(String(Character(scalar)))?.first
            else { return 0x3F }
            return byte
        }
    }

    /// The text as drawn: the echo character in place of each, if set.
    public var displayUnits: [UInt16] {
        guard let echo = echoCharacter else { return units }
        return units.map { $0 == 0x0D ? $0 : echo }
    }
}
