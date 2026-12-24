import SwiftUI

/// The one thing to do on a screen: black on white, or the other way around in
/// dark mode.
struct SolidButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.headline)
            .foregroundStyle(.background)
            .padding(.vertical, 14)
            .padding(.horizontal)
            .frame(maxWidth: .infinity)
            .background(.primary, in: .rect(cornerRadius: 12))
            .opacity(configuration.isPressed ? 0.6 : 1)
    }
}
