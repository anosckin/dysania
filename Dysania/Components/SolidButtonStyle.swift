import SwiftUI

/// The one thing to do on a screen: black on white, or the other way around in
/// dark mode.
struct SolidButtonStyle: ButtonStyle {
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.headline)
            .multilineTextAlignment(.center)
            // Still readable when it can't be pressed. It says what comes next.
            .foregroundStyle(isEnabled ? AnyShapeStyle(.background) : AnyShapeStyle(.secondary))
            .padding(.vertical, 14)
            .padding(.horizontal)
            .frame(maxWidth: .infinity)
            .background(.primary.opacity(isEnabled ? 1 : 0.12), in: .rect(cornerRadius: 12))
            .opacity(configuration.isPressed ? 0.6 : 1)
    }
}
