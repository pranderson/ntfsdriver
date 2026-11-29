import SwiftUI

struct VolumeCard: View {
    let volume: NTFSVolume
    @EnvironmentObject private var store: DiskStore
    @EnvironmentObject private var preferences: Preferences
    @StateObject private var hovering = ViewState(false)

    private var busy: BusyReason? { store.busy[volume.id] }
    private var report: VerifyReport? { store.reports[volume.id] }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .top, spacing: 12) {
                DriveIcon(mode: volume.mode)

                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 6) {
                        Text(volume.name)
                            .font(.system(size: 13.5, weight: .semibold))
                            .lineLimit(1)
                            .truncationMode(.middle)
                        Spacer(minLength: 4)
                        ModeBadge(mode: volume.mode)
                    }
                    Text(volume.subtitle)
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                }
            }

            if let mount = volume.mount {
                VStack(alignment: .leading, spacing: 5) {
                    UsageBar(fraction: volume.usedFraction, mode: volume.mode)
                    HStack {
                        Text("\(Format.bytes(mount.totalBytes - mount.freeBytes)) used")
                        Spacer()
                        Text("\(Format.bytes(mount.freeBytes)) free")
                    }
                    .font(.system(size: 10.5, weight: .medium))
                    .foregroundStyle(.secondary)
                    .monospacedDigit()
                }
            }

            actions

            if let report {
                VerifyReportView(report: report) { store.dismissReport(volume) }
                    .transition(.move(edge: .top).combined(with: .opacity))
            }
        }
        .card(highlighted: hovering.value)
        .onHover { hovering.value = $0 }
        .animation(.easeOut(duration: 0.15), value: hovering.value)
        .animation(.spring(duration: 0.35), value: volume.mode)
        .animation(.spring(duration: 0.35), value: busy)
        .animation(.spring(duration: 0.35), value: report)
    }

    @ViewBuilder
    private var actions: some View {
        if let busy {
            HStack(spacing: 8) {
                ProgressView().controlSize(.small)
                Text(busy.label)
                    .font(.system(size: 11.5, weight: .medium))
                    .foregroundStyle(.secondary)
                Spacer()
            }
            .frame(height: 28)
        } else {
            HStack(spacing: 6) {
                primaryButton
                Spacer()
                if volume.mount != nil {
                    IconButton(symbol: "folder", help: "Show in Finder") { store.reveal(volume) }
                }
                IconButton(symbol: "eject.fill", help: "Eject safely") {
                    Task { await store.eject(volume) }
                }
                moreMenu
            }
        }
    }

    @ViewBuilder
    private var primaryButton: some View {
        switch volume.mode {
        case .readOnly, .unmounted:
            Button {
                Task { await store.enableWrite(volume) }
            } label: {
                Label("Enable Writing", systemImage: "square.and.pencil")
            }
            .buttonStyle(PillButtonStyle())
            .disabled(!store.setup.isReady)
            .opacity(store.setup.isReady ? 1 : 0.5)
            .help(store.setup.isReady ? "Mount with read & write access" : "Finish setup first")
        case .readWrite:
            Button {
                store.reveal(volume)
            } label: {
                Label("Open", systemImage: "arrow.up.forward.app")
            }
            .buttonStyle(PillButtonStyle(gradient: Theme.gradient(for: .readWrite)))
        }
    }

    @ViewBuilder
    private var moreMenu: some View {
        if Screenshot.isActive {
            Image(systemName: "ellipsis")
                .font(.system(size: 12, weight: .bold))
                .frame(width: 28, height: 28)
                .background(Circle().fill(Color.primary.opacity(0.06)))
        } else {
            menu
        }
    }

    private var menu: some View {
        Menu {
            if volume.mode != .readOnly {
                Button("Mount Read-Only", systemImage: "lock") {
                    Task { await store.mountReadOnly(volume) }
                }
            }
            if volume.mount != nil {
                Button("Unmount", systemImage: "eject") {
                    Task { await store.unmount(volume) }
                }
            }
            Button("Verify Volume", systemImage: "stethoscope") {
                Task { await store.verify(volume) }
            }
            .disabled(!store.setup.isReady)

            Divider()

            Toggle("Always Mount Read-Only", isOn: Binding(
                get: { preferences.isAlwaysReadOnly(volume.disk.volumeUUID) },
                set: { store.setAlwaysReadOnly(volume, $0) }
            ))
            .disabled(volume.disk.volumeUUID == nil)
        } label: {
            Image(systemName: "ellipsis")
                .font(.system(size: 12, weight: .bold))
                .frame(width: 28, height: 28)
                .background(Circle().fill(Color.primary.opacity(0.06)))
                .contentShape(Circle())
        }
        .menuStyle(.borderlessButton)
        .menuIndicator(.hidden)
        .fixedSize()
        .help("More actions")
    }
}

struct VerifyReportView: View {
    let report: VerifyReport
    let dismiss: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Label(report.passed ? "No problems found" : "Problems found",
                      systemImage: report.passed ? "checkmark.seal.fill" : "exclamationmark.triangle.fill")
                    .font(.system(size: 11.5, weight: .semibold))
                    .foregroundStyle(report.passed ? Theme.tint(for: .readWrite) : .orange)
                Spacer()
                Button(action: dismiss) {
                    Image(systemName: "xmark").font(.system(size: 9, weight: .bold))
                }
                .buttonStyle(.plain)
                .foregroundStyle(.secondary)
            }
            ScrollView {
                Text(report.text)
                    .font(.system(size: 10, design: .monospaced))
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .textSelection(.enabled)
            }
            .frame(maxHeight: 90)
            if !report.passed {
                Text("Run “chkdsk /f” on this disk in Windows to repair it.")
                    .font(.system(size: 10.5))
                    .foregroundStyle(.secondary)
            }
        }
        .padding(10)
        .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Color.primary.opacity(0.05)))
    }
}
