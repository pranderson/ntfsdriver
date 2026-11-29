import SwiftUI

enum Theme {
    static let brand = LinearGradient(
        colors: [Color(red: 0.36, green: 0.33, blue: 0.98), Color(red: 0.18, green: 0.62, blue: 0.98)],
        startPoint: .topLeading, endPoint: .bottomTrailing
    )

    static let cornerRadius: CGFloat = 14

    static func tint(for mode: VolumeMode) -> Color {
        switch mode {
        case .readWrite: Color(red: 0.20, green: 0.78, blue: 0.45)
        case .readOnly: Color(red: 1.00, green: 0.62, blue: 0.04)
        case .unmounted: Color.secondary
        }
    }

    static func gradient(for mode: VolumeMode) -> LinearGradient {
        let colors: [Color]
        switch mode {
        case .readWrite: colors = [Color(red: 0.19, green: 0.82, blue: 0.55), Color(red: 0.12, green: 0.62, blue: 0.78)]
        case .readOnly: colors = [Color(red: 1.00, green: 0.75, blue: 0.20), Color(red: 1.00, green: 0.50, blue: 0.10)]
        case .unmounted: colors = [Color(white: 0.62), Color(white: 0.46)]
        }
        return LinearGradient(colors: colors, startPoint: .topLeading, endPoint: .bottomTrailing)
    }

    static func label(for mode: VolumeMode) -> LocalizedStringKey {
        switch mode {
        case .readWrite: "Read & Write"
        case .readOnly: "Read-Only"
        case .unmounted: "Not Mounted"
        }
    }

    static func symbol(for mode: VolumeMode) -> String {
        switch mode {
        case .readWrite: "pencil"
        case .readOnly: "lock.fill"
        case .unmounted: "moon.zzz.fill"
        }
    }
}
