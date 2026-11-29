import SwiftUI

struct SettingsPage: View {
    @EnvironmentObject private var store: DiskStore
    @EnvironmentObject private var preferences: Preferences
    @StateObject private var loginError = ViewState<String?>(nil)

    private var version: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "dev"
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            section("General") {
                Toggle(isOn: $preferences.autoEnableWrite) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Enable writing automatically")
                            .font(.system(size: 12, weight: .medium))
                        Text("When an NTFS drive is connected, mount it with read & write access.")
                            .font(.system(size: 10.5))
                            .foregroundStyle(.secondary)
                    }
                }
                Divider().opacity(0.5)
                Toggle(isOn: Binding(
                    get: { preferences.launchAtLogin },
                    set: { loginError.value = preferences.setLaunchAtLogin($0) }
                )) {
                    Text("Open at login")
                        .font(.system(size: 12, weight: .medium))
                }
                if let message = loginError.value {
                    Text(message).font(.system(size: 10.5)).foregroundStyle(.red)
                }
            }

            section("Components") {
                SetupRow(done: store.setup.macFUSE, title: "macFUSE", detail: "File system bridge")
                SetupRow(done: store.setup.engine, title: "NTFS engine", detail: "ntfs-3g")
                SetupRow(done: store.setup.helper, title: "Privileged helper", detail: "sudo-authorized")
                HStack(spacing: 8) {
                    Button("Repair / Reinstall") { SetupChecker.runInstallerInTerminal() }
                    Button("Extensions…") { SetupChecker.openExtensionSettings() }
                    Spacer()
                    Button("Log") {
                        NSWorkspace.shared.open(URL(fileURLWithPath: Paths.log))
                    }
                }
                .buttonStyle(SoftButtonStyle())
                .padding(.top, 2)
            }

            section("About") {
                HStack(spacing: 10) {
                    AppMark(size: 28)
                    VStack(alignment: .leading, spacing: 1) {
                        Text("NTFS Driver \(version)").font(.system(size: 12, weight: .semibold))
                        Text("Free and open source · MIT License").font(.system(size: 10.5)).foregroundStyle(.secondary)
                    }
                    Spacer()
                    IconButton(symbol: "arrow.up.right", help: "Open the project on GitHub") {
                        NSWorkspace.shared.open(Paths.repository)
                    }
                }
                Text("Provided “as is”, without warranty of any kind. Always keep a backup of important files.")
                    .font(.system(size: 10.5))
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                Text("Powered by ntfs-3g (GPL) and macFUSE, installed separately.")
                    .font(.system(size: 10.5))
                    .foregroundStyle(.tertiary)
            }
        }
        .toggleStyle(GradientSwitchStyle())
        .padding(12)
    }

    private func section<Content: View>(_ title: LocalizedStringKey, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title)
                .font(.system(size: 10.5, weight: .semibold))
                .foregroundStyle(.secondary)
                .textCase(.uppercase)
                .padding(.leading, 4)
            VStack(alignment: .leading, spacing: 8) {
                content()
            }
            .card()
        }
    }
}
