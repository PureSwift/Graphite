// When an item was made. Darwin's stat tells it; Linux tells it only through
// statx, which not every C library has and not every file system answers.

#if canImport(Glibc)
import Glibc
#elseif canImport(Musl)
import Musl
#endif

extension ItemStatus {

    /// When the item at a path was made, in Unix seconds; nil if the file
    /// system doesn't keep it. Symbolic links are followed.
    static func creationTime(path: String) -> Int64? {
        #if canImport(Glibc) || canImport(Musl)
        guard let statx = Self.statx else { return nil }
        return withUnsafeTemporaryAllocation(byteCount: Statx.size, alignment: 8) { record in
            record.initializeMemory(as: UInt8.self, repeating: 0)
            guard statx(AT_FDCWD, path, 0, Statx.creationTime, record.baseAddress!) == 0,
                  record.load(as: UInt32.self) & Statx.creationTime != 0 else { return nil }
            return record.load(fromByteOffset: Statx.creationTimeOffset, as: Int64.self)
        }
        #else
        return ItemStatus(path: path)?.created
        #endif
    }

    #if canImport(Glibc) || canImport(Musl)
    /// Linux's struct statx, whose layout is the same on every processor.
    private enum Statx {
        static let size = 256
        static let creationTimeOffset = 80
        /// STATX_BTIME, in what is asked for and in what was answered.
        static let creationTime: UInt32 = 0x800
    }

    private typealias StatxFunction = @convention(c) @Sendable (Int32, UnsafePointer<CChar>, Int32, UInt32, UnsafeMutableRawPointer) -> Int32

    /// The C library's statx, looked for as the program runs since older
    /// libraries have none.
    private static let statx = dlsym(nil, "statx").map { unsafeBitCast($0, to: StatxFunction.self) }
    #endif
}
