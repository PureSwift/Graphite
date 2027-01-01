// A typeset line as ATSUI's direct access gives it (ATSUnicodeDirectAccess.h):
// a record for each glyph and one for the line's end, which a program reads,
// and can change once the line is laid out.

public extension ATSUTypesetter {

    /// ATSLayoutRecord: a glyph, its character and where it is.
    struct LayoutRecord: Hashable, Sendable {
        public var glyphID: UInt16
        public var flags: UInt32
        /// The character's offset in bytes from the line's start.
        public var byteOffset: Int
        /// From the line's start.
        public var x: Double

        public init(glyphID: UInt16, flags: UInt32, byteOffset: Int, x: Double) {
            self.glyphID = glyphID
            self.flags = flags
            self.byteOffset = byteOffset
            self.x = x
        }
    }

    /// The records of a line's glyphs, and a deleted glyph at its end.
    func layoutRecords(line index: Int) -> [LayoutRecord] {
        let line = lines[index]
        var records = line.glyphs.map { glyph in
            LayoutRecord(glyphID: glyphs[glyph].glyphID, flags: glyphs[glyph].flags, byteOffset: (glyphs[glyph].offset - line.range.lowerBound) * 2,
                         x: line.positions[glyph - line.glyphs.lowerBound])
        }
        records.append(LayoutRecord(glyphID: Self.deletedGlyph, flags: 0, byteOffset: line.range.count * 2, x: line.positions.last ?? 0))
        return records
    }

    /// Each of a line's glyphs' runs, and the last one's again for its end.
    func runIndices(line index: Int) -> [Int] {
        let found = lines[index].glyphs.map { glyphs[$0].run }
        return found + [found.last ?? 0]
    }

    /// Puts a line's glyphs where changed records have them. `rises` is how
    /// far up each goes, and `runs` the run whose font each is in, when there
    /// are any; there is one of each for each record. A glyph changed to the
    /// deleted one isn't drawn; one changed to another is still its
    /// character's.
    mutating func setLayoutRecords(_ records: [LayoutRecord], line index: Int, rises: [Double] = [], runs newRuns: [Int] = []) {
        let range = lines[index].glyphs
        guard records.count == range.count + 1 else { return }
        lines[index].positions = records.map(\.x)
        lines[index].rises = rises.count == records.count ? rises : []
        for (glyph, record) in zip(range, records) { glyphs[glyph].glyphID = record.glyphID }
        guard newRuns.count == records.count else { return }
        for (glyph, run) in zip(range, newRuns) where runs.indices.contains(run) { glyphs[glyph].run = run }
    }

    /// Adds a font no characters are in yet, for `setLayoutRecords`.
    mutating func addFont(_ font: Font) {
        runs.append(Run(range: range.upperBound ..< range.upperBound, font: font))
    }
}
