// What a program asks of LSOpenFromURLSpec and the calls like it, on a
// system that has a desktop opener and no Mac applications: which items go
// to the opener, or why none does. LaunchRequestTests records what
// LSOpenCFURLRef and LSOpenFromURLSpec answer on macOS 27.0.1 for a request
// that names nothing and for one that names what isn't there. The rest is
// this library's own: an application can't be told to open anything, and
// nothing can be asked to print.

public struct LaunchRequest: Equatable, Sendable {

    /// The bits of LSLaunchFlags that change what is done here.
    public struct Flags: OptionSet, Sendable {
        public let rawValue: UInt32
        public init(rawValue: UInt32) { self.rawValue = rawValue }

        public static let defaults = Flags(rawValue: 0x1)
        /// Print the items instead of opening them.
        public static let andPrint = Flags(rawValue: 0x2)
    }

    /// Why a request opens nothing.
    public enum Failure: Error, Equatable, Sendable {
        /// The request names no application and no items.
        case nothingToOpen
        /// The application, or one of the items, isn't there.
        case itemNotFound
        /// Nothing here can do what is asked with the items.
        case applicationNotFound

        /// The result code: paramErr, fnfErr or kLSApplicationNotFoundErr.
        public var status: Int32 {
            switch self {
            case .nothingToOpen: -50
            case .itemNotFound: -43
            case .applicationNotFound: -10814
            }
        }
    }

    /// The application to open the items with, or to launch, if one is named.
    public var application: String?
    /// The items to open, as paths or as the text of URLs.
    public var items: [String]
    public var flags: Flags

    public init(application: String? = nil, items: [String], flags: Flags = .defaults) {
        self.application = application
        self.items = items
        self.flags = flags
    }

    /// The items to hand to the desktop's opener, in the request's order,
    /// given a test of whether an application or an item is there.
    public func itemsToOpen(exists: (String) -> Bool) throws(Failure) -> [String] {
        guard application != nil || !items.isEmpty else { throw .nothingToOpen }
        if let application, !exists(application) { throw .itemNotFound }
        guard items.allSatisfy(exists) else { throw .itemNotFound }
        guard application == nil, !flags.contains(.andPrint) else { throw .applicationNotFound }
        return items
    }

    /// Where a program of a name may be, in the order of a search path such
    /// as PATH: the name itself if it has a slash, and otherwise the name
    /// in each folder of the path, an empty entry standing for the working
    /// folder.
    public static func programCandidates(named name: String, searchPath: String) -> [String] {
        guard !name.isEmpty else { return [] }
        guard !name.contains("/") else { return [name] }
        return searchPath.split(separator: ":", omittingEmptySubsequences: false).map { folder in
            folder.isEmpty ? "./" + name : (folder.hasSuffix("/") ? folder + name : folder + "/" + name)
        }
    }
}
