/// Roman-script Text Utilities operations.
public enum TextUtilities {
    /// Compares Pascal strings using the original Macintosh file-system rules.
    /// This operation does not apply the rules of other script systems.
    public static func equalString(
        _ first: PascalString,
        _ second: PascalString,
        caseSensitive: Bool,
        diacriticSensitive: Bool
    ) -> Bool {
        guard first.count == second.count else { return false }
        return zip(first.bytes, second.bytes).allSatisfy { left, right in
            if (left == 0x20 && right == 0xCA) || (left == 0xCA && right == 0x20) {
                return true
            }
            return folded(left, caseSensitive: caseSensitive, diacriticSensitive: diacriticSensitive)
                == folded(right, caseSensitive: caseSensitive, diacriticSensitive: diacriticSensitive)
        }
    }

    /// RelString: how the first string sorts against the second, -1 before,
    /// 0 equal or 1 after, by the ordering HFS sorts catalog names with.
    /// Strings compare byte by byte through `relStringKeys`, the first
    /// difference deciding; a prefix sorts before the longer string. This
    /// operation does not apply the rules of other script systems.
    public static func relString(
        _ first: PascalString,
        _ second: PascalString,
        caseSensitive: Bool,
        diacriticSensitive: Bool
    ) -> Int16 {
        let keys = relStringKeys[(caseSensitive ? 2 : 0) + (diacriticSensitive ? 1 : 0)]
        for (left, right) in zip(first.bytes, second.bytes) {
            let (a, b) = (keys[Int(left)], keys[Int(right)])
            if a != b { return a < b ? -1 : 1 }
        }
        if first.count == second.count { return 0 }
        return first.count < second.count ? -1 : 1
    }

    // The original Macintosh character set stops at 0xD8. Executor's
    // osutil.c records comparison tables measured on a Macintosh:
    // https://github.com/ctm/executor/blob/master/src/osutil.c
    // Mac OS 9.2.2 and CarbonCore on Mac OS X 10.5.8 confirm the grave accent
    // is distinct; Executor's 0x60 case-fold entry appears to be a
    // transcription error.
    private static func folded(_ byte: UInt8, caseSensitive: Bool, diacriticSensitive: Bool) -> UInt8 {
        var value = byte
        if !diacriticSensitive {
            switch value {
            case 0x80, 0x81, 0xCB, 0xCC: value = 0x41
            case 0x82: value = 0x43
            case 0x83: value = 0x45
            case 0x84: value = 0x4E
            case 0x85, 0xAF, 0xCD: value = 0x4F
            case 0x86: value = 0x55
            case 0x87...0x8C, 0xBB: value = 0x61
            case 0x8D: value = 0x63
            case 0x8E...0x91: value = 0x65
            case 0x92...0x95: value = 0x69
            case 0x96: value = 0x6E
            case 0x97...0x9B, 0xBC, 0xBF: value = 0x6F
            case 0x9C...0x9F: value = 0x75
            case 0xCA: value = 0x20
            case 0xD8: value = 0x79
            default: break
            }
        }
        if !caseSensitive {
            switch value {
            case 0x61...0x7A: value -= 0x20
            case 0x88: value = 0xCB
            case 0x8A: value = 0x80
            case 0x8B: value = 0xCC
            case 0x8C: value = 0x81
            case 0x8D: value = 0x82
            case 0x8E: value = 0x83
            case 0x96: value = 0x84
            case 0x9A: value = 0x85
            case 0x9B: value = 0xCD
            case 0x9F: value = 0x86
            case 0xBE: value = 0xAE
            case 0xBF: value = 0xAF
            case 0xCF: value = 0xCE
            default: break
            }
        }
        return value
    }
}
