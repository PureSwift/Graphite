#if canImport(Glibc)
import Glibc
#elseif canImport(Musl)
import Musl
#elseif canImport(Darwin)
import Darwin
#endif
import GraphiteCore
import GraphiteFiles
import GraphiteNavigation

/// A folder of its own for a test, deleted at the end, with a tree for a
/// picker to look through:
///
///     Test HD            the volume, at the folder itself
///       Desktop          the desktop folder
///         On Desk        TEXT
///         Stuff
///       Documents
///         Drafts
///           Old          TEXT
///         Letter         TEXT
///         Notes          no type
///         Picture        PICT
///         .hidden
///       Floppy           a second volume, which can be ejected
///         Read Me        TEXT
final class PickerTree {

    let path: String

    private let root: String

    let fileSystem: FileSystem

    init() {
        var template = Array("/tmp/graphite-nav-XXXXXX".utf8CString)
        let made = template.withUnsafeMutableBufferPointer { mkdtemp($0.baseAddress!) }
        // The real path: /tmp is a link on macOS.
        let resolved = realpath(made!, nil)!
        root = String(cString: resolved)
        free(resolved)
        path = root + "/volume"
        mkdir(path, 0o755)
        fileSystem = FileSystem(defaultFolder: path, knownFolders: [path], knowsUserFolders: false)
        for folder in ["Desktop", "Desktop/Stuff", "Documents", "Documents/Drafts", "Floppy"] { mkdir(path(folder), 0o755) }
        file("Desktop/On Desk", type: "TEXT")
        file("Documents/Drafts/Old", type: "TEXT")
        file("Documents/Letter", type: "TEXT")
        file("Documents/Notes", type: nil)
        file("Documents/Picture", type: "PICT")
        file("Documents/.hidden", type: nil)
        file("Floppy/Read Me", type: "TEXT")
    }

    deinit {
        remove(root)
    }

    func path(_ name: String) -> String { path + "/" + name }

    func file(_ name: String, type: GraphiteCore.FourCharCode?) {
        let descriptor = open(path(name), O_WRONLY | O_CREAT | O_TRUNC, 0o644)
        precondition(descriptor >= 0)
        close(descriptor)
        if let type { try! fileSystem.setFinderInfo(FinderInfo(type: type, creator: "ttxt"), at: path(name)) }
    }

    var volume: FileBrowserVolume { FileBrowserVolume(reference: -100, name: "Test HD", rootPath: path) }

    var floppy: FileBrowserVolume {
        FileBrowserVolume(reference: -101, name: "Floppy", rootPath: path("Floppy"), isEjectable: true)
    }

    /// A picker that starts in Documents.
    func browser(floppy hasFloppy: Bool = false, startingAt folder: String = "Documents") -> FileBrowser {
        FileBrowser(fileSystem: fileSystem, volumes: hasFloppy ? [volume, floppy] : [volume],
                    desktopFolder: path("Desktop"), startingAt: path(folder))
    }

    private func remove(_ path: String) {
        var info = stat()
        guard lstat(path, &info) == 0 else { return }
        if info.st_mode & S_IFMT == S_IFDIR, let directory = opendir(path) {
            var names: [String] = []
            while let entry = readdir(directory) {
                let name = withUnsafeBytes(of: entry.pointee.d_name) { String(decoding: $0.prefix { $0 != 0 }, as: UTF8.self) }
                if name != "." && name != ".." { names.append(name) }
            }
            closedir(directory)
            for name in names { remove(path + "/" + name) }
            rmdir(path)
        } else {
            unlink(path)
        }
    }
}

extension FileBrowser {

    var names: [String] { entries.map(\.name) }

    func index(_ name: String) -> Int { entries.firstIndex { $0.name == name }! }
}
