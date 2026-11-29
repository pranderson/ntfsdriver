import Foundation

/// Paths shared with scripts/install.sh. Keep them in sync.
enum Paths {
    static let helper = "/Library/PrivilegedHelperTools/com.pranderson.ntfsdriver.helper"
    static let engine = "/opt/ntfsdriver/bin/ntfs-3g"
    static let macFUSE = "/Library/Filesystems/macfuse.fs"
    static let sudo = "/usr/bin/sudo"
    static let diskutil = "/usr/sbin/diskutil"
    static let log = "/var/log/ntfsdriver.log"
    static let repository = URL(string: "https://github.com/pranderson/ntfsdriver")!
}

/// A failure the app can explain to a person.
struct DriverError: Error, Identifiable, Equatable {
    let id = UUID()
    let title: String
    let detail: String
    var opensExtensionSettings = false
    var needsSetup = false
    /// Windows left the journal open; the app can offer to close it.
    var offersJournalRepair = false

    static func == (lhs: DriverError, rhs: DriverError) -> Bool { lhs.id == rhs.id }

    /// Translates a helper exit code into something actionable.
    static func fromHelper(_ result: ShellResult) -> DriverError {
        switch result.status {
        case 14, 15:
            return DriverError(
                title: String(localized: "Windows did not shut down completely"),
                detail: String(localized: "Writing was blocked to protect your files. Connect the disk to the Windows PC and eject it safely (or shut Windows down with Shift + Shut Down). If that PC is no longer available, use Repair. Read-only access was restored."),
                offersJournalRepair: true
            )
        case 13:
            return DriverError(
                title: String(localized: "The volume needs repair"),
                detail: String(localized: "NTFS reported inconsistencies. Run “chkdsk /f” on this disk in Windows before writing to it from the Mac.")
            )
        case 21:
            return DriverError(
                title: String(localized: "macFUSE could not mount the disk"),
                detail: String(localized: "Make sure macFUSE is enabled in System Settings › General › Login Items & Extensions › File System Extensions."),
                opensExtensionSettings: true
            )
        case 66:
            return DriverError(
                title: String(localized: "Components missing"),
                detail: String(localized: "The NTFS engine or macFUSE is not installed correctly. Run the installer again."),
                needsSetup: true
            )
        case 67:
            return DriverError(
                title: String(localized: "The disk is in use"),
                detail: String(localized: "Close any files or apps using this disk and try again.")
            )
        case 68:
            return DriverError(
                title: String(localized: "Still saving data"),
                detail: String(localized: "The disk is still finishing writes. Wait a moment before unplugging it, then try again.")
            )
        case 1 where result.stderr.contains("password is required") || result.stderr.contains("not allowed"):
            return DriverError(
                title: String(localized: "Helper not authorized"),
                detail: String(localized: "The privileged helper is not installed. Run the installer to finish setup."),
                needsSetup: true
            )
        default:
            let message = result.message
            return DriverError(
                title: String(localized: "The operation failed"),
                detail: message.isEmpty ? String(localized: "See \(Paths.log) for details.") : message
            )
        }
    }
}

/// Talks to the root-owned helper through `sudo -n` (never prompts).
enum Helper {
    static func mount(_ bsdName: String) async -> Result<String, DriverError> {
        let result = await Shell.run(Paths.sudo, ["-n", Paths.helper, "mount", bsdName])
        guard result.ok else { return .failure(.fromHelper(result)) }
        return .success(result.stdout.trimmingCharacters(in: .whitespacesAndNewlines))
    }

    static func unmount(_ bsdName: String) async -> Result<Void, DriverError> {
        let result = await Shell.run(Paths.sudo, ["-n", Paths.helper, "unmount", bsdName])
        return result.ok ? .success(()) : .failure(.fromHelper(result))
    }

    /// Closes a journal left open by Windows, after saving an undo snapshot.
    /// Returns the snapshot directory.
    static func resetJournal(_ bsdName: String) async -> Result<String, DriverError> {
        let result = await Shell.run(Paths.sudo, ["-n", Paths.helper, "reset-journal", bsdName])
        guard result.ok else { return .failure(.fromHelper(result)) }
        let snapshot = result.stdout
            .split(separator: "\n")
            .first(where: { $0.contains("saved in ") })
            .map { String($0.components(separatedBy: "saved in ").last ?? "") } ?? ""
        return .success(snapshot.trimmingCharacters(in: .whitespaces))
    }

    static func verify(_ bsdName: String) async -> (passed: Bool, report: String) {
        let result = await Shell.run(Paths.sudo, ["-n", Paths.helper, "verify", bsdName])
        let report = (result.stdout + result.stderr).trimmingCharacters(in: .whitespacesAndNewlines)
        return (result.ok, report)
    }

    static func isAuthorized() async -> Bool {
        guard FileManager.default.fileExists(atPath: Paths.helper) else { return false }
        return await Shell.run(Paths.sudo, ["-n", Paths.helper, "version"]).ok
    }
}

/// Built-in macOS operations that do not need privileges.
enum DiskUtil {
    static func mountReadOnly(_ bsdName: String) async -> Result<Void, DriverError> {
        let result = await Shell.run(Paths.diskutil, ["mount", "readOnly", "/dev/\(bsdName)"])
        return result.ok ? .success(()) : .failure(DriverError(title: String(localized: "Could not mount"), detail: result.message))
    }

    /// Used only when the helper is not installed (built-in read-only mounts).
    static func unmount(_ bsdName: String) async -> Result<Void, DriverError> {
        let result = await Shell.run(Paths.diskutil, ["unmount", "/dev/\(bsdName)"])
        if result.ok || result.message.contains("not mounted") { return .success(()) }
        return .failure(DriverError(
            title: String(localized: "The disk is in use"),
            detail: String(localized: "Close any files or apps using this disk and try again.")
        ))
    }

    static func eject(_ wholeDisk: String) async -> Result<Void, DriverError> {
        let result = await Shell.run(Paths.diskutil, ["eject", "/dev/\(wholeDisk)"])
        return result.ok ? .success(()) : .failure(DriverError(
            title: String(localized: "Could not eject"),
            detail: result.message.isEmpty ? String(localized: "Close any files or apps using this disk and try again.") : result.message
        ))
    }
}
