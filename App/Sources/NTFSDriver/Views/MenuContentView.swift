import SwiftUI

struct MenuContentView: View {
    @EnvironmentObject private var store: DiskStore
    @StateObject private var showingSettings = ViewState(false)

    init(startInSettings: Bool = false) {
        _showingSettings = StateObject(wrappedValue: ViewState(startInSettings))
    }

    var body: some View {
        VStack(spacing: 0) {
            header
            Divider().opacity(0.6)

            ZStack {
                if showingSettings.value {
                    SettingsPage()
                        .transition(.move(edge: .trailing).combined(with: .opacity))
                } else {
                    disksPage
                        .transition(.move(edge: .leading).combined(with: .opacity))
                }
            }
            .animation(.spring(duration: 0.35), value: showingSettings.value)

            Divider().opacity(0.6)
            footer
        }
        .frame(width: 380)
        .task {
            await store.refreshSetup()
            store.refreshMounts()
        }
    }

    // MARK: Header

    private var header: some View {
        HStack(spacing: 11) {
            AppMark()
            VStack(alignment: .leading, spacing: 1) {
                Text("NTFS Driver")
                    .font(.system(size: 14, weight: .bold))
                Text(showingSettings.value ? LocalizedStringKey("Settings") : LocalizedStringKey("Read & write Windows drives"))
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
            }
            Spacer()
            IconButton(symbol: showingSettings.value ? "chevron.backward" : "gearshape.fill",
                       help: showingSettings.value ? "Back" : "Settings") {
                showingSettings.value.toggle()
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
    }

    // MARK: Disks

    private var disksPage: some View {
        VStack(spacing: 10) {
            if store.setup.checked && !store.setup.isReady {
                SetupCard()
            }
            if let notice = store.notice {
                NoticeBanner(notice: notice)
                    .transition(.move(edge: .top).combined(with: .opacity))
            }
            if store.volumes.isEmpty {
                EmptyStateView()
            } else if store.volumes.count > 3 {
                ScrollView {
                    VStack(spacing: 10) { cards }
                }
                .frame(height: 430)
            } else {
                cards
            }
        }
        .padding(12)
        .animation(.spring(duration: 0.35), value: store.notice)
        .animation(.spring(duration: 0.35), value: store.volumes.map(\.id))
    }

    private var cards: some View {
        ForEach(store.volumes) { volume in
            VolumeCard(volume: volume)
                .transition(.scale(scale: 0.96).combined(with: .opacity))
        }
    }

    // MARK: Footer

    private var footer: some View {
        HStack {
            if !store.volumes.isEmpty {
                Button {
                    Task { await store.ejectAll() }
                } label: {
                    Label("Eject All", systemImage: "eject.circle")
                }
                .buttonStyle(.plain)
                .foregroundStyle(.secondary)
            }
            Spacer()
            Button {
                NSApp.terminate(nil)
            } label: {
                Label("Quit", systemImage: "power")
            }
            .buttonStyle(.plain)
            .foregroundStyle(.secondary)
            .keyboardShortcut("q")
        }
        .font(.system(size: 11.5, weight: .medium))
        .padding(.horizontal, 14)
        .padding(.vertical, 9)
    }
}

// MARK: - Pieces

struct EmptyStateView: View {
    @StateObject private var pulse = ViewState(false)

    var body: some View {
        VStack(spacing: 10) {
            ZStack {
                Circle()
                    .fill(Theme.brand.opacity(0.15))
                    .frame(width: 74, height: 74)
                    .scaleEffect(pulse.value ? 1.08 : 0.94)
                Image(systemName: "cable.connector")
                    .font(.system(size: 28, weight: .semibold))
                    .foregroundStyle(Theme.brand)
            }
            .onAppear {
                withAnimation(.easeInOut(duration: 1.6).repeatForever(autoreverses: true)) { pulse.value = true }
            }
            Text("Connect an NTFS drive")
                .font(.system(size: 13, weight: .semibold))
            Text("External drives formatted on Windows will appear here, ready for reading and writing.")
                .font(.system(size: 11))
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .frame(maxWidth: 270)
        }
        .padding(.vertical, 22)
        .frame(maxWidth: .infinity)
    }
}

struct NoticeBanner: View {
    let notice: Notice
    @EnvironmentObject private var store: DiskStore

    private var tint: Color { notice.kind == .success ? Theme.tint(for: .readWrite) : .red }

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: notice.kind == .success ? "checkmark.circle.fill" : "exclamationmark.octagon.fill")
                .font(.system(size: 16))
                .foregroundStyle(tint)
            VStack(alignment: .leading, spacing: 4) {
                Text(notice.title)
                    .font(.system(size: 12, weight: .semibold))
                if !notice.detail.isEmpty {
                    Text(notice.detail)
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                if let action = notice.action {
                    Button {
                        switch action {
                        case .openExtensionSettings: SetupChecker.openExtensionSettings()
                        case .runInstaller: SetupChecker.runInstallerInTerminal()
                        case .repairJournal(let bsdName): Task { await store.repairJournal(bsdName) }
                        }
                    } label: {
                        switch action {
                        case .openExtensionSettings: Text("Open System Settings")
                        case .runInstaller: Text("Run Installer")
                        case .repairJournal: Label("Repair…", systemImage: "wrench.and.screwdriver")
                        }
                    }
                    .buttonStyle(PillButtonStyle())
                    .padding(.top, 2)
                }
            }
            Spacer(minLength: 0)
            Button {
                store.notice = nil
            } label: {
                Image(systemName: "xmark").font(.system(size: 9, weight: .bold))
            }
            .buttonStyle(.plain)
            .foregroundStyle(.secondary)
        }
        .padding(11)
        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(tint.opacity(0.1)))
        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(tint.opacity(0.25)))
    }
}

struct SetupCard: View {
    @EnvironmentObject private var store: DiskStore

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Image(systemName: "wand.and.stars")
                    .foregroundStyle(Theme.brand)
                Text("Finish setup to enable writing")
                    .font(.system(size: 12.5, weight: .semibold))
            }
            VStack(alignment: .leading, spacing: 6) {
                SetupRow(done: store.setup.macFUSE, title: "macFUSE", detail: "File system bridge")
                SetupRow(done: store.setup.engine, title: "NTFS engine", detail: "ntfs-3g, built from source")
                SetupRow(done: store.setup.helper, title: "Privileged helper", detail: "Mounts disks without asking every time")
            }
            HStack {
                Button {
                    SetupChecker.runInstallerInTerminal()
                } label: {
                    Label("Install in Terminal", systemImage: "terminal")
                }
                .buttonStyle(PillButtonStyle())
                Spacer()
                IconButton(symbol: "arrow.clockwise", help: "Check again") {
                    Task { await store.refreshSetup() }
                }
            }
        }
        .card(highlighted: true)
    }
}

struct SetupRow: View {
    let done: Bool
    let title: LocalizedStringKey
    let detail: LocalizedStringKey

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: done ? "checkmark.circle.fill" : "circle.dashed")
                .foregroundStyle(done ? Theme.tint(for: .readWrite) : .secondary)
                .font(.system(size: 13))
            Text(title).font(.system(size: 11.5, weight: .medium))
            Text(detail).font(.system(size: 11)).foregroundStyle(.secondary)
            Spacer()
        }
    }
}
