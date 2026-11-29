import DiskArbitration
import Foundation

/// What Disk Arbitration knows about a partition.
struct DiskDescription: Equatable {
    let bsdName: String
    let wholeDisk: String?
    let volumeKind: String?
    let volumeName: String?
    let volumeUUID: String?
    let mediaSize: Int64
    let isInternal: Bool
    let isWhole: Bool
    let busProtocol: String?
    let deviceModel: String?

    /// An external NTFS partition — the only kind of disk this app touches.
    var isExternalNTFS: Bool {
        !isInternal && !isWhole && volumeKind?.lowercased() == "ntfs"
    }

    init(bsdName: String, wholeDisk: String?, volumeKind: String?, volumeName: String?, volumeUUID: String?,
         mediaSize: Int64, isInternal: Bool, isWhole: Bool, busProtocol: String?, deviceModel: String?) {
        self.bsdName = bsdName
        self.wholeDisk = wholeDisk
        self.volumeKind = volumeKind
        self.volumeName = volumeName
        self.volumeUUID = volumeUUID
        self.mediaSize = mediaSize
        self.isInternal = isInternal
        self.isWhole = isWhole
        self.busProtocol = busProtocol
        self.deviceModel = deviceModel
    }

    init?(disk: DADisk) {
        guard let bsd = DADiskGetBSDName(disk).map({ String(cString: $0) }),
              let info = DADiskCopyDescription(disk) as? [String: Any]
        else { return nil }

        func value<T>(_ key: CFString) -> T? { info[key as String] as? T }

        bsdName = bsd
        wholeDisk = Self.wholeDiskName(of: disk, bsdName: bsd)
        volumeKind = value(kDADiskDescriptionVolumeKindKey)
        volumeName = value(kDADiskDescriptionVolumeNameKey)
        if let uuid = info[kDADiskDescriptionVolumeUUIDKey as String] {
            volumeUUID = CFUUIDCreateString(nil, (uuid as! CFUUID)) as String?
        } else {
            volumeUUID = nil
        }
        mediaSize = (value(kDADiskDescriptionMediaSizeKey) as NSNumber?)?.int64Value ?? 0
        // Disk images ("Virtual Interface") carry no DeviceInternal key; internal
        // disks always report true. The helper re-validates independently.
        isInternal = value(kDADiskDescriptionDeviceInternalKey) ?? false
        isWhole = value(kDADiskDescriptionMediaWholeKey) ?? false
        busProtocol = value(kDADiskDescriptionDeviceProtocolKey)
        deviceModel = (value(kDADiskDescriptionDeviceModelKey) as String?)?
            .trimmingCharacters(in: .whitespaces)
    }

    /// BSD name of the whole disk ("disk4" for "disk4s2").
    ///
    /// DADiskGetBSDName returns a pointer into the DADisk object, so the
    /// whole-disk object must stay alive while the string is copied —
    /// otherwise the result is garbage from freed memory.
    static func wholeDiskName(of disk: DADisk, bsdName: String) -> String? {
        if let whole = DADiskCopyWholeDisk(disk) {
            let name: String? = withExtendedLifetime(whole) {
                DADiskGetBSDName(whole).map { String(cString: $0) }
            }
            if let name, name.range(of: #"^disk[0-9]+$"#, options: .regularExpression) != nil {
                return name
            }
        }
        // Fallback: strip the partition suffix.
        if let range = bsdName.range(of: #"^disk[0-9]+"#, options: .regularExpression) {
            return String(bsdName[range])
        }
        return nil
    }
}

/// Wraps a Disk Arbitration session and reports disks as they come and go.
final class DiskWatcher {
    enum Event {
        case appeared(DiskDescription)
        case changed(DiskDescription)
        case disappeared(String)
    }

    var onEvent: ((Event) -> Void)?
    private let session: DASession

    init?() {
        guard let session = DASessionCreate(kCFAllocatorDefault) else { return nil }
        self.session = session
    }

    func start() {
        let context = Unmanaged.passUnretained(self).toOpaque()

        DARegisterDiskAppearedCallback(session, nil, { disk, context in
            guard let context, let description = DiskDescription(disk: disk) else { return }
            Unmanaged<DiskWatcher>.fromOpaque(context).takeUnretainedValue().onEvent?(.appeared(description))
        }, context)

        DARegisterDiskDescriptionChangedCallback(session, nil, nil, { disk, _, context in
            guard let context, let description = DiskDescription(disk: disk) else { return }
            Unmanaged<DiskWatcher>.fromOpaque(context).takeUnretainedValue().onEvent?(.changed(description))
        }, context)

        DARegisterDiskDisappearedCallback(session, nil, { disk, context in
            guard let context, let bsd = DADiskGetBSDName(disk) else { return }
            Unmanaged<DiskWatcher>.fromOpaque(context).takeUnretainedValue().onEvent?(.disappeared(String(cString: bsd)))
        }, context)

        DASessionSetDispatchQueue(session, .main)
    }

    deinit {
        DASessionSetDispatchQueue(session, nil)
    }
}
