import Darwin
import Foundation

/// A snapshot of one entry of the kernel mount table.
struct MountEntry: Equatable {
    let from: String
    let path: String
    let type: String
    let readOnly: Bool
    let totalBytes: Int64
    let freeBytes: Int64
}

enum MountTable {
    static func entries() -> [MountEntry] {
        // getmntinfo_r_np is the thread-safe variant; it allocates the buffer.
        var buffer: UnsafeMutablePointer<statfs>?
        let count = getmntinfo_r_np(&buffer, MNT_NOWAIT)
        guard count > 0, let buffer else { return [] }
        defer { free(buffer) }

        return (0..<Int(count)).map { index in
            var fs = buffer[index]
            return MountEntry(
                from: cString(&fs.f_mntfromname),
                path: cString(&fs.f_mntonname),
                type: cString(&fs.f_fstypename),
                readOnly: (fs.f_flags & UInt32(MNT_RDONLY)) != 0,
                totalBytes: Int64(fs.f_blocks) * Int64(fs.f_bsize),
                freeBytes: Int64(fs.f_bavail) * Int64(fs.f_bsize)
            )
        }
    }

    private static func cString<T>(_ tuple: inout T) -> String {
        withUnsafeBytes(of: &tuple) { raw in
            String(decoding: raw.prefix(while: { $0 != 0 }), as: UTF8.self)
        }
    }
}
