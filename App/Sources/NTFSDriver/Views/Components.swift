import SwiftUI

/// The app mark: a drive on a vivid gradient tile.
struct AppMark: View {
    var size: CGFloat = 34

    var body: some View {
        RoundedRectangle(cornerRadius: size * 0.28, style: .continuous)
            .fill(Theme.brand)
            .frame(width: size, height: size)
            .overlay(
                Image(systemName: "externaldrive.fill")
                    .font(.system(size: size * 0.46, weight: .semibold))
                    .foregroundStyle(.white)
            )
            .overlay(alignment: .bottomTrailing) {
                Image(systemName: "pencil.circle.fill")
                    .font(.system(size: size * 0.38, weight: .bold))
                    .symbolRenderingMode(.palette)
                    .foregroundStyle(.white, Color(red: 0.20, green: 0.78, blue: 0.45))
                    .offset(x: size * 0.1, y: size * 0.1)
            }
            .shadow(color: Color(red: 0.3, green: 0.4, blue: 1).opacity(0.35), radius: 6, y: 3)
    }
}

/// A drive tile tinted by the volume's state.
struct DriveIcon: View {
    let mode: VolumeMode

    var body: some View {
        RoundedRectangle(cornerRadius: 11, style: .continuous)
            .fill(Theme.gradient(for: mode))
            .frame(width: 42, height: 42)
            .overlay(
                Image(systemName: "externaldrive.fill")
                    .font(.system(size: 19, weight: .semibold))
                    .foregroundStyle(.white)
            )
            .shadow(color: Theme.tint(for: mode).opacity(0.35), radius: 5, y: 2)
    }
}

struct ModeBadge: View {
    let mode: VolumeMode

    var body: some View {
        Label(Theme.label(for: mode), systemImage: Theme.symbol(for: mode))
            .font(.system(size: 10.5, weight: .semibold))
            .labelStyle(.titleAndIcon)
            .padding(.horizontal, 8)
            .padding(.vertical, 3)
            .foregroundStyle(Theme.tint(for: mode))
            .background(Capsule().fill(Theme.tint(for: mode).opacity(0.14)))
            .fixedSize()
    }
}

struct UsageBar: View {
    let fraction: Double
    let mode: VolumeMode

    var body: some View {
        GeometryReader { proxy in
            ZStack(alignment: .leading) {
                Capsule().fill(Color.primary.opacity(0.08))
                Capsule()
                    .fill(Theme.gradient(for: mode))
                    .frame(width: max(6, proxy.size.width * min(max(fraction, 0), 1)))
            }
        }
        .frame(height: 6)
        .animation(.spring(duration: 0.5), value: fraction)
    }
}

/// Small circular icon button with hover feedback.
struct IconButton: View {
    let symbol: String
    let help: LocalizedStringKey
    var role: ButtonRole?
    let action: () -> Void

    @StateObject private var hovering = ViewState(false)

    var body: some View {
        Button(role: role, action: action) {
            Image(systemName: symbol)
                .font(.system(size: 12, weight: .semibold))
                .frame(width: 28, height: 28)
                .background(Circle().fill(Color.primary.opacity(hovering.value ? 0.12 : 0.06)))
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .help(help)
        .onHover { hovering.value = $0 }
        .animation(.easeOut(duration: 0.12), value: hovering.value)
    }
}

/// Filled pill button used for the main action of a card.
struct PillButtonStyle: ButtonStyle {
    var gradient: LinearGradient = Theme.brand

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 12, weight: .semibold))
            .foregroundStyle(.white)
            .padding(.horizontal, 12)
            .frame(height: 28)
            .background(Capsule().fill(gradient))
            .opacity(configuration.isPressed ? 0.8 : 1)
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
            .animation(.easeOut(duration: 0.1), value: configuration.isPressed)
    }
}

/// Rounded translucent container used by cards and banners.
struct CardBackground: ViewModifier {
    var highlighted = false

    func body(content: Content) -> some View {
        content
            .padding(12)
            .background(
                RoundedRectangle(cornerRadius: Theme.cornerRadius, style: .continuous)
                    .fill(Color.primary.opacity(highlighted ? 0.07 : 0.045))
            )
            .overlay(
                RoundedRectangle(cornerRadius: Theme.cornerRadius, style: .continuous)
                    .strokeBorder(Color.primary.opacity(0.07))
            )
    }
}

extension View {
    func card(highlighted: Bool = false) -> some View {
        modifier(CardBackground(highlighted: highlighted))
    }
}

/// Local view state backed by an ObservableObject.
///
/// Recent SDKs implement `@State` as a macro whose plugin ships only with the
/// full Xcode. Using `@StateObject` + this box keeps the project buildable
/// with the Command Line Tools alone (`swift build`).
final class ViewState<Value>: ObservableObject {
    @Published var value: Value
    init(_ value: Value) { self.value = value }
}

/// Switch with the brand gradient, consistent with the rest of the UI.
struct GradientSwitchStyle: ToggleStyle {
    func makeBody(configuration: Configuration) -> some View {
        HStack(alignment: .center, spacing: 10) {
            configuration.label
            Spacer(minLength: 8)
            ZStack(alignment: configuration.isOn ? .trailing : .leading) {
                Capsule()
                    .fill(configuration.isOn ? AnyShapeStyle(Theme.brand) : AnyShapeStyle(Color.primary.opacity(0.16)))
                    .frame(width: 36, height: 21)
                Circle()
                    .fill(.white)
                    .shadow(color: .black.opacity(0.2), radius: 1, y: 0.5)
                    .frame(width: 17, height: 17)
                    .padding(2)
            }
            .animation(.spring(duration: 0.25), value: configuration.isOn)
            // Only the switch itself responds, like the system switch, so a
            // stray click on the description never flips a setting.
            .contentShape(Capsule())
            .onTapGesture { configuration.isOn.toggle() }
        }
    }
}

/// Subtle capsule button for secondary actions.
struct SoftButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 11, weight: .medium))
            .padding(.horizontal, 10)
            .frame(height: 24)
            .background(Capsule().fill(Color.primary.opacity(configuration.isPressed ? 0.14 : 0.08)))
            .contentShape(Capsule())
    }
}
