import SwiftUI

@main
struct NTFSDriverApp: App {
    @StateObject private var preferences: Preferences
    @StateObject private var store: DiskStore

    init() {
        Screenshot.renderIfRequested()
        let preferences = Preferences()
        _preferences = StateObject(wrappedValue: preferences)
        _store = StateObject(wrappedValue: DiskStore(preferences: preferences))
    }

    var body: some Scene {
        MenuBarExtra {
            MenuContentView()
                .environmentObject(store)
                .environmentObject(preferences)
        } label: {
            Image(systemName: store.hasWritableVolume ? "externaldrive.fill.badge.checkmark" : "externaldrive")
        }
        .menuBarExtraStyle(.window)
    }
}
