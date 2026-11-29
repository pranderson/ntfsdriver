import AppKit
import Foundation

struct Notice: Identifiable, Equatable {
    enum Kind { case success, error }
    enum Action: Equatable {
        case openExtensionSettings
        case runInstaller
        case repairJournal(String)
    }

    let id = UUID()
    let kind: Kind
    let title: String
    var detail: String = ""
    var action: Action?

    static func == (lhs: Notice, rhs: Notice) -> Bool { lhs.id == rhs.id }
}

struct VerifyReport: Equatable {
    let passed: Bool
    let text: String
}

/// Single source of truth for connected NTFS volumes and every action on them.
@MainActor
final class DiskStore: ObservableObject {
    @Published private(set) var volumes: [NTFSVolume] = []
    @Published private(set) var busy: [String: BusyReason] = [:]
    @Published private(set) var setup = SetupStatus()
    @Published var notice: Notice?
    @Published var reports: [String: VerifyReport] = [:]

    let preferences: Preferences

    private var disks: [String: DiskDescription] = [:]
    private var knownMountPoints: [String: String] = [:]
    private var autoHandled: Set<String> = []
    private var watcher: DiskWatcher?
    private var observers: [NSObjectProtocol] = []
    private var noticeDismissal: Task<Void, Never>?

    init(preferences: Preferences) {
        self.preferences = preferences

        watcher = DiskWatcher()
        watcher?.onEvent = { [weak self] event in
            MainActor.assumeIsolated { self?.handle(event) }
        }
        watcher?.start()

        let center = NSWorkspace.shared.notificationCenter
        for name in [NSWorkspace.didMountNotification, NSWorkspace.didUnmountNotification, NSWorkspace.didRenameVolumeNotification] {
            observers.append(center.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.refreshMounts() }
            })
        }

        Task { await refreshSetup() }
    }

    /// Static store used to render README screenshots; touches no real disks.
    init(preferences: Preferences, previewVolumes: [NTFSVolume], notice: Notice? = nil) {
        self.preferences = preferences
        self.volumes = previewVolumes
        self.notice = notice
        self.setup = SetupStatus(macFUSE: true, engine: true, helper: true, checked: true)
    }

    var hasWritableVolume: Bool { volumes.contains { $0.mode == .readWrite } }

    // MARK: - State

    func refreshSetup() async {
        setup = await SetupChecker.check()
    }

    func refreshMounts() {
        let entries = MountTable.entries()
        volumes = disks.values
            .map { NTFSVolume(disk: $0, mount: mountEntry(for: $0.bsdName, in: entries)) }
            .sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }

    private func mountEntry(for bsdName: String, in entries: [MountEntry]) -> MountEntry? {
        if let entry = entries.first(where: { $0.from == "/dev/\(bsdName)" }) {
            return entry
        }
        // Some macFUSE backends do not report the device in the mount table;
        // fall back to what the helper told us, or to its root-owned record.
        let recorded = knownMountPoints[bsdName]
            ?? (try? String(contentsOfFile: "/var/run/ntfsdriver.\(bsdName).mountpoint", encoding: .utf8))?
                .trimmingCharacters(in: .whitespacesAndNewlines)
        if let path = recorded, !path.isEmpty {
            return entries.first(where: { $0.path == path })
        }
        return nil
    }

    private func handle(_ event: DiskWatcher.Event) {
        switch event {
        case .appeared(let disk):
            guard disk.isExternalNTFS else { return }
            AppLog.write("disk appeared \(disk.bsdName) (whole \(disk.wholeDisk ?? "-")) \(disk.busProtocol ?? "-") name=\(disk.volumeName ?? "-")")
            disks[disk.bsdName] = disk
            refreshMounts()
            scheduleAutoEnable(disk.bsdName)
        case .changed(let disk):
            if disk.isExternalNTFS {
                disks[disk.bsdName] = disk
            }
            refreshMounts()
        case .disappeared(let bsdName):
            guard disks[bsdName] != nil else { return }
            AppLog.write("disk disappeared \(bsdName)")
            disks.removeValue(forKey: bsdName)
            knownMountPoints.removeValue(forKey: bsdName)
            autoHandled.remove(bsdName)
            reports.removeValue(forKey: bsdName)
            refreshMounts()
        }
    }

    /// Paragon-style behaviour: when an NTFS disk shows up, make it writable.
    private func scheduleAutoEnable(_ bsdName: String) {
        guard preferences.autoEnableWrite, !autoHandled.contains(bsdName) else { return }
        autoHandled.insert(bsdName)

        Task {
            // Let macOS finish its own read-only mount first.
            try? await Task.sleep(for: .seconds(2))
            if !setup.checked { await refreshSetup() }
            refreshMounts()
            guard setup.isReady,
                  let volume = volumes.first(where: { $0.bsdName == bsdName }),
                  volume.mode != .readWrite,
                  !preferences.isAlwaysReadOnly(volume.disk.volumeUUID)
            else { return }
            await enableWrite(volume)
        }
    }

    // MARK: - Actions

    func enableWrite(_ volume: NTFSVolume, extraDetail: String = "") async {
        await perform(volume, .enablingWrite) {
            switch await Helper.mount(volume.bsdName) {
            case .success(let path):
                if !path.isEmpty { self.knownMountPoints[volume.bsdName] = path }
                self.show(Notice(kind: .success,
                                 title: String(localized: "“\(volume.name)” is ready for writing"),
                                 detail: extraDetail))
            case .failure(let error):
                self.show(error, for: volume)
            }
        }
    }

    /// Offered when ntfs-3g refused to write because Windows left the journal
    /// open. Asks for explicit confirmation, saves an undo snapshot, closes the
    /// journal, then enables writing.
    func repairJournal(_ bsdName: String) async {
        guard let volume = volumes.first(where: { $0.bsdName == bsdName }) else { return }

        let alert = NSAlert()
        alert.alertStyle = .warning
        alert.messageText = String(localized: "Repair “\(volume.name)”?")
        alert.informativeText = String(localized: """
        Windows left this disk's journal open (power loss, disk unplugged while in use, or Fast Startup). If that Windows PC is no longer available, NTFS Driver can close the journal so the disk can be written again.

        • Operations Windows had in progress when it stopped are discarded — usually whatever was being saved at that moment.
        • The contents of your files are not modified.
        • An exact undo snapshot is saved first in your home folder (NTFSDriver-snapshots).

        If you still have that Windows PC, prefer connecting the disk there and ejecting it safely.
        """)
        // The safe choice is the default button.
        alert.addButton(withTitle: String(localized: "Cancel"))
        let repair = alert.addButton(withTitle: String(localized: "Repair"))
        repair.hasDestructiveAction = true
        NSApp.activate(ignoringOtherApps: true)
        guard alert.runModal() == .alertSecondButtonReturn else {
            AppLog.write("journal repair of \(bsdName) cancelled by the user")
            return
        }

        var snapshot: String?
        await perform(volume, .repairingJournal) {
            switch await Helper.resetJournal(bsdName) {
            case .success(let path):
                snapshot = path
                AppLog.write("journal of \(bsdName) closed; undo snapshot at \(path)")
            case .failure(let error):
                self.show(error)
            }
        }
        guard let snapshot, let updated = volumes.first(where: { $0.bsdName == bsdName }) else { return }
        let detail = String(localized: "Journal closed. Undo snapshot saved in \((snapshot as NSString).abbreviatingWithTildeInPath).")
        await enableWrite(updated, extraDetail: detail)
    }

    func mountReadOnly(_ volume: NTFSVolume) async {
        await perform(volume, .mountingReadOnly) {
            if volume.mode == .readWrite {
                if case .failure(let error) = await Helper.unmount(volume.bsdName) {
                    self.show(error)
                    return
                }
            }
            if case .failure(let error) = await DiskUtil.mountReadOnly(volume.bsdName) {
                self.show(error)
            }
        }
    }

    func unmount(_ volume: NTFSVolume) async {
        await perform(volume, .unmounting) {
            let result: Result<Void, DriverError> = self.setup.helper
                ? await Helper.unmount(volume.bsdName)
                : await DiskUtil.unmount(volume.bsdName)
            if case .failure(let error) = result {
                self.show(error)
            }
        }
    }

    func eject(_ volume: NTFSVolume) async {
        await perform(volume, .ejecting) {
            await self.ejectDisk(volume.wholeDisk, name: volume.name)
        }
    }

    func ejectAll() async {
        let wholeDisks = Dictionary(grouping: volumes, by: \.wholeDisk)
        for (wholeDisk, members) in wholeDisks {
            guard let first = members.first else { continue }
            await perform(first, .ejecting) {
                await self.ejectDisk(wholeDisk, name: first.name)
            }
        }
    }

    func verify(_ volume: NTFSVolume) async {
        await perform(volume, .verifying) {
            let wasWritable = volume.mode == .readWrite
            if wasWritable, case .failure(let error) = await Helper.unmount(volume.bsdName) {
                self.show(error)
                return
            }
            let result = await Helper.verify(volume.bsdName)
            self.reports[volume.bsdName] = VerifyReport(passed: result.passed, text: result.report)
            if wasWritable {
                if case .success(let path) = await Helper.mount(volume.bsdName), !path.isEmpty {
                    self.knownMountPoints[volume.bsdName] = path
                }
            }
        }
    }

    func reveal(_ volume: NTFSVolume) {
        guard let path = volume.mount?.path else { return }
        NSWorkspace.shared.open(URL(fileURLWithPath: path, isDirectory: true))
    }

    func setAlwaysReadOnly(_ volume: NTFSVolume, _ enabled: Bool) {
        preferences.setAlwaysReadOnly(volume.disk.volumeUUID, enabled)
        objectWillChange.send()
    }

    func dismissReport(_ volume: NTFSVolume) {
        reports.removeValue(forKey: volume.bsdName)
    }

    // MARK: - Helpers

    private func ejectDisk(_ wholeDisk: String, name: String) async {
        // Safely unmount EVERY NTFS partition on this disk through the helper
        // first — regardless of the state the app believes it is in — so that
        // all pending writes are flushed before the disk goes away. The helper
        // returns immediately for partitions that are not mounted.
        let members = disks.values.filter { ($0.wholeDisk ?? $0.bsdName) == wholeDisk }.map(\.bsdName).sorted()
        AppLog.write("eject \(wholeDisk): partitions \(members)")
        for bsdName in members {
            let result: Result<Void, DriverError> = setup.helper
                ? await Helper.unmount(bsdName)
                : await DiskUtil.unmount(bsdName)
            if case .failure(let error) = result {
                show(error)
                return
            }
        }

        // Right after an unmount macOS may still be releasing the device.
        var lastError: DriverError?
        for attempt in 1...3 {
            switch await DiskUtil.eject(wholeDisk) {
            case .success:
                show(Notice(kind: .success, title: String(localized: "It is now safe to unplug “\(name)”")))
                return
            case .failure(let error):
                lastError = error
                AppLog.write("eject \(wholeDisk) attempt \(attempt) failed: \(error.detail)")
                if attempt < 3 { try? await Task.sleep(for: .seconds(1)) }
            }
        }
        if let lastError { show(lastError) }
    }

    private func perform(_ volume: NTFSVolume, _ reason: BusyReason, _ body: () async -> Void) async {
        guard busy[volume.id] == nil else { return }
        AppLog.write("action \(reason) on \(volume.bsdName) (whole \(volume.wholeDisk)) mode=\(volume.mode) mount=\(volume.mount?.path ?? "-") type=\(volume.mount?.type ?? "-")")
        busy[volume.id] = reason
        await body()
        busy[volume.id] = nil
        refreshMounts()
    }

    private func show(_ error: DriverError, for volume: NTFSVolume? = nil) {
        var action: Notice.Action?
        if error.opensExtensionSettings { action = .openExtensionSettings }
        if error.needsSetup { action = .runInstaller }
        if error.offersJournalRepair, let volume { action = .repairJournal(volume.bsdName) }
        show(Notice(kind: .error, title: error.title, detail: error.detail, action: action))
        if error.needsSetup { Task { await refreshSetup() } }
    }

    func show(_ notice: Notice) {
        self.notice = notice
        noticeDismissal?.cancel()
        guard notice.kind == .success else { return }
        noticeDismissal = Task {
            // Give people time to read notices that carry details.
            try? await Task.sleep(for: .seconds(notice.detail.isEmpty ? 4 : 15))
            guard !Task.isCancelled, self.notice?.id == notice.id else { return }
            self.notice = nil
        }
    }
}
