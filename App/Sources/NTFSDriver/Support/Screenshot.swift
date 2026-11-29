import AppKit
import SwiftUI

/// `NTFSDriver --screenshot out.png [--dark]` renders the menu with sample
/// disks and exits. Used to produce the images in the README.
enum Screenshot {
    /// True while rendering; views swap controls that cannot render offscreen.
    static var isActive = false

    @MainActor
    static func renderIfRequested() {
        let args = CommandLine.arguments
        guard let index = args.firstIndex(of: "--screenshot"), index + 1 < args.count else { return }
        let output = URL(fileURLWithPath: args[index + 1])
        let dark = args.contains("--dark")
        let settings = args.contains("--settings")
        isActive = true

        let gb: Int64 = 1_000_000_000
        func disk(_ bsd: String, _ name: String, _ size: Int64, _ bus: String) -> DiskDescription {
            DiskDescription(bsdName: bsd, wholeDisk: String(bsd.prefix(5)), volumeKind: "ntfs", volumeName: name,
                            volumeUUID: UUID().uuidString, mediaSize: size, isInternal: false, isWhole: false,
                            busProtocol: bus, deviceModel: nil)
        }
        let volumes = [
            NTFSVolume(disk: disk("disk4s2", "Backup", 1000 * gb, "USB"),
                       mount: MountEntry(from: "/dev/disk4s2", path: "/Volumes/Backup", type: "macfuse",
                                         readOnly: false, totalBytes: 1000 * gb, freeBytes: 245 * gb)),
            NTFSVolume(disk: disk("disk5s2", "Media", 2000 * gb, "USB"),
                       mount: MountEntry(from: "/dev/disk5s2", path: "/Volumes/Media", type: "ntfs",
                                         readOnly: true, totalBytes: 2000 * gb, freeBytes: 610 * gb)),
            NTFSVolume(disk: disk("disk6s2", "Windows", 512 * gb, "Thunderbolt"), mount: nil),
        ]

        let preferences = Preferences()
        let store = DiskStore(
            preferences: preferences,
            previewVolumes: volumes,
            notice: Notice(kind: .success, title: String(localized: "“\("Backup")” is ready for writing"))
        )

        let view = MenuContentView(startInSettings: settings)
            .environmentObject(store)
            .environmentObject(preferences)
            .background(dark ? Color(white: 0.15) : Color(white: 0.965))
            .environment(\.colorScheme, dark ? .dark : .light)

        let renderer = ImageRenderer(content: view)
        renderer.scale = 2
        guard let cgImage = renderer.cgImage else {
            FileHandle.standardError.write(Data("render failed\n".utf8))
            exit(1)
        }
        let rep = NSBitmapImageRep(cgImage: cgImage)
        try? rep.representation(using: .png, properties: [:])?.write(to: output)
        exit(0)
    }
}
