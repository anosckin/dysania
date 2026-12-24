import SwiftUI

/// The one thing to do on a screen: black on white, or the other way around in
/// dark mode.
struct SolidButtonStyle: ButtonStyle {
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.headline)
            .multilineTextAlignment(.center)
            .foregroundStyle(.background)
            .padding(.vertical, 14)
            .padding(.horizontal)
            .frame(maxWidth: .infinity)
            .background(.primary, in: .rect(cornerRadius: 12))
            .opacity(!isEnabled ? 0.3 : configuration.isPressed ? 0.6 : 1)
    }
}
