/// The uniform type identifiers of the four-character types a clipboard
/// carries, as Apple's list of system-declared identifiers gives them. A
/// type with no identifier there has none here: nothing is made up for it.
public enum FlavorIdentifier {

    private static func code(_ text: String) -> UInt32 { text.utf8.reduce(0) { $0 << 8 | UInt32($1) } }

    /// Each identifier with its types, the first being the one it is known by.
    private static let table: [(identifier: String, types: [String])] = [
        ("public.utf8-plain-text", ["utf8"]),
        ("public.utf16-external-plain-text", ["ut16"]),
        ("public.utf16-plain-text", ["utxt"]),
        ("com.apple.traditional-mac-plain-text", ["TEXT"]),
        ("public.rtf", ["RTF "]),
        ("public.html", ["HTML"]),
        ("public.url", ["url "]),
        ("public.file-url", ["furl"]),
        ("public.url-name", ["urln"]),
        ("public.vcard", ["vCrd"]),
        ("public.jpeg", ["JPEG"]),
        ("public.jpeg-2000", ["jp2 "]),
        ("public.tiff", ["TIFF"]),
        ("com.apple.pict", ["PICT"]),
        ("com.apple.macpaint-image", ["PNTG"]),
        ("public.png", ["PNGf"]),
        ("com.apple.quicktime-image", ["qtif"]),
        ("com.apple.icns", ["icns"]),
        ("com.apple.txn.text-multimedia-data", ["txtn"]),
        ("com.apple.quicktime-movie", ["MooV"]),
        ("public.avi", ["Vfw "]),
        ("public.mpeg", ["MPG ", "MPEG"]),
        ("public.mpeg-4", ["mpg4"]),
        ("public.3gpp", ["3gpp"]),
        ("public.3gpp2", ["3gp2"]),
        ("public.mp3", ["MPG3", "mpg3", "Mp3 ", "MP3 ", "mp3!", "MP3!"]),
        ("public.mpeg-4-audio", ["M4A "]),
        ("public.ulaw-audio", ["ULAW"]),
        ("public.aifc-audio", ["AIFC"]),
        ("public.aiff-audio", ["AIFF"]),
        ("com.apple.coreaudio-format", ["caff"]),
        ("com.apple.alias-record", ["alis"]),
        ("com.apple.colorsync-profile", ["prof"]),
        ("com.adobe.pdf", ["PDF "]),
        ("com.compuserve.gif", ["GIFf"]),
        ("com.microsoft.bmp", ["BMP ", "BMPf"]),
        ("com.microsoft.waveform-audio", [".WAV", "WAVE"]),
        ("com.truevision.tga-image", ["TPIC"]),
        ("com.sgi.sgi-image", [".SGI"]),
        ("com.digidesign.sd2-audio", ["Sd2f"]),
    ]

    private static let identifiers: [UInt32: String] = {
        var found: [UInt32: String] = [:]
        for entry in table { for type in entry.types { found[code(type)] = entry.identifier } }
        return found
    }()

    private static let types: [String: UInt32] = {
        var found: [String: UInt32] = [:]
        for entry in table { found[entry.identifier] = code(entry.types[0]) }
        return found
    }()

    /// The identifier of a four-character type, if the list has one.
    public static func identifier(ofType type: UInt32) -> String? { identifiers[type] }

    /// The four-character type an identifier is known by, if the list has one.
    public static func type(ofIdentifier identifier: String) -> UInt32? { types[identifier] }
}
