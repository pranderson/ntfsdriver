import Foundation

enum VolumeMode: Equatable {
    case readWrite
    case readOnly
    case unmounted
}

enum BusyReason: Equatable {
    case enablingWrite
    case mountingReadOnly
    case unmounting
    case ejecting
    case verifying
    case repairingJournal

    var label: String {
        switch self {
        case .repairingJournal: String(localized: "Saving undo snapshot and repairing…")
        case .enablingWrite: String(localized: "Enabling writing…")
        case .mountingReadOnly: String(localized: "Mounting read-only…")
        case .unmounting: String(localized: "Unmounting safely…")
        case .ejecting: String(localized: "Ejecting…")
        case .verifying: String(localized: "Verifying volume…")
        }
    }
}

struct NTFSVolume: Identifiable, Equatable {
    let disk: DiskDescription
    var mount: MountEntry?

    var id: String { disk.bsdName }
    var bsdName: String { disk.bsdName }
    var wholeDisk: String { disk.wholeDisk ?? disk.bsdName }

    var name: String {
        if let name = disk.volumeName, !name.isEmpty { return name }
        if let path = mount?.path { return (path as NSString).lastPathComponent }
        return String(localized: "Untitled")
    }

    var mode: VolumeMode {
        guard let mount else { return .unmounted }
        // The built-in macOS driver reports "ntfs" and is always read-only.
        // ntfs-3g mounts through macFUSE and reports a different type.
        if mount.readOnly || mount.type == "ntfs" { return .readOnly }
        return .readWrite
    }

    var usedFraction: Double {
        guard let mount, mount.totalBytes > 0 else { return 0 }
        return Double(mount.totalBytes - mount.freeBytes) / Double(mount.totalBytes)
    }

    var capacityBytes: Int64 { mount?.totalBytes ?? disk.mediaSize }

    var subtitle: String {
        let size = Format.bytes(disk.mediaSize)
        let bus = disk.busProtocol ?? ""
        return [bus, size].filter { !$0.isEmpty }.joined(separator: " · ")
    }
}

enum Format {
    static func bytes(_ value: Int64) -> String {
        ByteCountFormatter.string(fromByteCount: value, countStyle: .file)
    }
}
