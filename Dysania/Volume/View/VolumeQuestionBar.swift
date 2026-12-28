import SwiftUI

/// Asks once, in the morning, when people know the answer.
struct VolumeQuestionBar: View {
    let onTooQuiet: () -> Void
    let onLoudEnough: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text("Was your alarm loud enough?")
                    .font(.headline)
                Text("If not, you can turn it up in the Settings app.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 10) { answers }
                VStack(spacing: 10) { answers }
            }
            .buttonStyle(OutlineButtonStyle())
        }
        .floatingBar()
    }

    @ViewBuilder
    private var answers: some View {
        Button("Too Quiet", action: onTooQuiet)
        Button("Loud Enough", action: onLoudEnough)
    }
}
