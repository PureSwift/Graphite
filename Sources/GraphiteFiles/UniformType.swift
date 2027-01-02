/// The classes of tag a type can have.
public enum UniformTypeTagClass {
    public static let filenameExtension = "public.filename-extension"
    public static let mimeType = "public.mime-type"
    public static let osType = "com.apple.ostype"
    public static let pasteboardType = "com.apple.nspboard-type"

    /// The tag as types store it, or nil when the class has no such tag. Extensions and MIME types ignore case.
    static func normalized(_ tag: String, in tagClass: String) -> String? {
        guard !tag.isEmpty else { return nil }
        switch tagClass {
        case filenameExtension:
            return tag.contains { $0 == "." || $0 == "/" } ? nil : tag.lowercased()
        case mimeType:
            return tag.contains("/") ? tag.lowercased() : nil
        default:
            return tag
        }
    }
}

/// What is known about one type.
public struct UniformType: Equatable, Sendable {
    public var identifier: String
    /// The types it conforms to directly.
    public var conformsTo: [String]
    /// Its tags by class, the preferred one first.
    public var tags: [String: [String]]
    public var description: String?
    public var version: Int?
    public var referenceURL: String?
    /// Whether the type was made up for a tag that no declared type has.
    public var isDynamic: Bool
    /// Whether something declares the type.
    public var isDeclared: Bool

    public init(identifier: String, conformsTo: [String] = [], tags: [String: [String]] = [:], description: String? = nil,
                version: Int? = nil, referenceURL: String? = nil, isDynamic: Bool = false, isDeclared: Bool = true) {
        self.identifier = identifier
        self.conformsTo = conformsTo
        self.tags = tags
        self.description = description
        self.version = version
        self.referenceURL = referenceURL
        self.isDynamic = isDynamic
        self.isDeclared = isDeclared
    }

    /// Whether the type is in the domain of types shared by every system.
    public var isPublic: Bool { !isDynamic && identifier.lowercased().hasPrefix("public.") }

    public var preferredFilenameExtension: String? { tags[UniformTypeTagClass.filenameExtension]?.first }
    public var preferredMIMEType: String? { tags[UniformTypeTagClass.mimeType]?.first }

    /// What a debugger shows after the object's class and address.
    public var debugSummary: String {
        "\(identifier) (\(isDynamic ? "dynamic" : "not dynamic"), \(isDeclared ? "declared" : "not declared"))"
    }
}
