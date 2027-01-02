// What Launch Services tells of an item from its name and what it is: the
// name to show for it, its extension, and the flags of LSCopyItemInfo.
// LaunchItemTests records what LSCopyDisplayNameForURL and
// LSCopyItemInfoForURL answer on macOS 27.0.1 for plain files, folders,
// symbolic links, and items whose extension is "app" or "bundle". Nothing
// inside an item is looked at, so an application is known by its name alone.

public struct LaunchItem: Equatable, Sendable {

    /// What the file system says the item is, without following a link.
    public enum Kind: Sendable {
        case file, directory, symbolicLink
    }

    /// The bits of LSItemInfoFlags.
    public struct Flags: OptionSet, Sendable {
        public let rawValue: UInt32
        public init(rawValue: UInt32) { self.rawValue = rawValue }

        public static let plainFile = Flags(rawValue: 0x1)
        public static let package = Flags(rawValue: 0x2)
        public static let application = Flags(rawValue: 0x4)
        public static let container = Flags(rawValue: 0x8)
        public static let aliasFile = Flags(rawValue: 0x10)
        public static let symbolicLink = Flags(rawValue: 0x20)
        public static let invisible = Flags(rawValue: 0x40)
        public static let nativeApplication = Flags(rawValue: 0x80)
        public static let extensionHidden = Flags(rawValue: 0x10_0000)
        /// A bit no header names, which an application has.
        public static let applicationExtra = Flags(rawValue: 0x40_0000)
    }

    /// The item's name in its folder, as a POSIX path has it.
    public var name: String
    public var kind: Kind

    public init(name: String, kind: Kind) {
        self.name = name
        self.kind = kind
    }

    /// Whether the name ends in ".app", in either case. A link never counts.
    public var isApplication: Bool {
        kind != .symbolicLink && FileNameExtension.of(name)?.lowercased() == "app"
    }

    /// The extension of the name, as written; an application's is "app".
    public var pathExtension: String? {
        isApplication ? "app" : FileNameExtension.of(name)
    }

    /// The flags of the item.
    public var flags: Flags {
        var flags: Flags
        switch kind {
        case .symbolicLink: flags = [.aliasFile, .symbolicLink]
        case .file: flags = .plainFile
        case .directory:
            flags = .container
            if FileNameExtension.of(name)?.lowercased() == "bundle" { flags.insert(.package) }
        }
        if isApplication {
            flags.formUnion([.application, .nativeApplication, .extensionHidden, .applicationExtra])
            if kind == .directory { flags.insert(.package) }
        }
        if name.hasPrefix(".") { flags.insert(.invisible) }
        return flags
    }

    /// The kind of thing the item is, in English, as LSCopyKindStringForURL
    /// tells it where no type is registered for the item's extension: an
    /// application by its name, a link, a folder, and any other file a
    /// document.
    public var kindString: String {
        if isApplication { return "Application" }
        switch kind {
        case .symbolicLink: return "Alias"
        case .directory: return "Folder"
        case .file: return "Document"
        }
    }

    /// The name to show: an application's without its extension, and a colon
    /// of the POSIX name as the slash it stands for.
    public var displayName: String {
        var shown = Array(name.utf16)
        if isApplication, let start = FileNameExtension.start(inName: shown) {
            shown.removeSubrange((start - 1)...)
        }
        return String(decoding: shown.map { $0 == 0x3A ? 0x2F : $0 }, as: UTF16.self)
    }
}
