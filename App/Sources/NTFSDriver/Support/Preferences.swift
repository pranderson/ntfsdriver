import Foundation
import ServiceManagement

/// User preferences, persisted in UserDefaults.
final class Preferences: ObservableObject {
    private let defaults = UserDefaults.standard

    @Published var autoEnableWrite: Bool {
        didSet { defaults.set(autoEnableWrite, forKey: Keys.autoEnableWrite) }
    }

    /// Volume UUIDs the person wants to keep read-only.
    @Published private(set) var readOnlyVolumes: Set<String> {
        didSet { defaults.set(Array(readOnlyVolumes).sorted(), forKey: Keys.readOnlyVolumes) }
    }

    @Published private(set) var launchAtLogin: Bool = false

    init() {
        defaults.register(defaults: [Keys.autoEnableWrite: true])
        autoEnableWrite = defaults.bool(forKey: Keys.autoEnableWrite)
        readOnlyVolumes = Set(defaults.stringArray(forKey: Keys.readOnlyVolumes) ?? [])
        launchAtLogin = SMAppService.mainApp.status == .enabled
    }

    func isAlwaysReadOnly(_ uuid: String?) -> Bool {
        guard let uuid else { return false }
        return readOnlyVolumes.contains(uuid)
    }

    func setAlwaysReadOnly(_ uuid: String?, _ enabled: Bool) {
        guard let uuid else { return }
        if enabled { readOnlyVolumes.insert(uuid) } else { readOnlyVolumes.remove(uuid) }
    }

    /// Returns an error message if the change could not be applied.
    @discardableResult
    func setLaunchAtLogin(_ enabled: Bool) -> String? {
        defer { launchAtLogin = SMAppService.mainApp.status == .enabled }
        do {
            if enabled { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
            return nil
        } catch {
            return error.localizedDescription
        }
    }

    private enum Keys {
        static let autoEnableWrite = "autoEnableWrite"
        static let readOnlyVolumes = "readOnlyVolumes"
    }
}
