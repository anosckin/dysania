import SwiftUI

/// Floats over the app while an alarm still has rings to go.
struct WakeUpBar: View {
    let wakeUp: WakeUp
    let onUp: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text("Be up by \(wakeUp.upBy.text)")
                    .font(.headline)
                Text(wakeUp.ringsLeftText)
                    .font(.subheadline.monospacedDigit())
                    .foregroundStyle(.secondary)
                    .contentTransition(.numericText())
            }
            Button("I'm Up", action: onUp)
                .buttonStyle(SolidButtonStyle())
        }
        .padding()
        .background(.background, in: .rect(cornerRadius: 16))
        .overlay {
            RoundedRectangle(cornerRadius: 16)
                .strokeBorder(.separator)
        }
        .frame(maxWidth: 480)
        .padding(.horizontal)
        .padding(.bottom, 8)
    }
}
