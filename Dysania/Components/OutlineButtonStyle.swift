import SwiftUI

/// For answers that are worth the same. `SolidButtonStyle` is for the one thing
/// to do.
struct OutlineButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        let shape = RoundedRectangle(cornerRadius: 12)

        configuration.label
            .font(.headline)
            .multilineTextAlignment(.center)
            .padding(.vertical, 12)
            .padding(.horizontal)
            .frame(maxWidth: .infinity)
            .overlay { shape.strokeBorder(.tertiary) }
            .contentShape(shape)
            .opacity(configuration.isPressed ? 0.6 : 1)
    }
}
