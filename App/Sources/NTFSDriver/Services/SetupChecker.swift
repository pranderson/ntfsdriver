import AppKit
import Foundation

struct SetupStatus: Equatable {
    var macFUSE = false
    var engine = false
    var helper = false
    var checked = false

    var isReady: Bool { macFUSE && engine && helper }
}

enum SetupChecker {
    static func check() async -> SetupStatus {
        let fm = FileManager.default
        return SetupStatus(
            macFUSE: fm.fileExists(atPath: Paths.macFUSE),
            engine: fm.fileExists(atPath: Paths.engine),
            helper: await Helper.isAuthorized(),
            checked: true
        )
    }

    /// Opens Terminal with the bundled installer, so the person sees exactly
    /// what runs and types their password into the standard sudo prompt.
    static func runInstallerInTerminal() {
        guard let script = Bundle.main.url(forResource: "install", withExtension: "sh", subdirectory: "scripts") else {
            NSWorkspace.shared.open(Paths.repository)
            return
        }
        let command = "clear; '\(script.path)' --components-only"
        let source = """
        tell application "Terminal"
            activate
            do script "\(command.replacingOccurrences(of: "\\", with: "\\\\").replacingOccurrences(of: "\"", with: "\\\""))"
        end tell
        """
        var error: NSDictionary?
        NSAppleScript(source: source)?.executeAndReturnError(&error)
        if error != nil {
            NSWorkspace.shared.open(Paths.repository)
        }
    }

    static func openExtensionSettings() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.LoginItems-Settings.extension") {
            NSWorkspace.shared.open(url)
        }
    }
}
