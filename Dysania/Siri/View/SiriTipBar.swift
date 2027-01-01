import SwiftUI

/// Where an alarm is added by hand: next time it can be asked for. Over the bottom
/// of the sheet, because at the end of the form it's out of sight.
struct SiriTipBar: View {
    /// Shows how it goes.
    let onOpen: () -> Void
    let onClose: () -> Void

    // Plain colours throughout: the primary and secondary styles are drawn dimmed
    // while a sheet is coming up, then brighten.
    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            Button(action: onOpen) {
                HStack(alignment: .firstTextBaseline, spacing: 12) {
                    // Apple's Siri logo only comes with its own tip, and that one's words are fixed.
                    Image(systemName: "waveform")
                        .foregroundStyle(Color(.secondaryLabel))
                        .accessibilityHidden(true)
                    Text("Next time, say \(Text(verbatim: "\u{201C}\(SiriAlarm.phrase)\u{201D}").bold()) to Siri")
                        .foregroundStyle(Color(.label))
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                .contentShape(.rect.inset(by: -10))
            }
            .accessibilityHint("Shows how it goes")
            Button(action: onClose) {
                Image(systemName: "xmark")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(Color(.secondaryLabel))
                    .contentShape(.rect.inset(by: -14))
            }
            .accessibilityLabel("Close")
        }
        .buttonStyle(.plain)
        .font(.subheadline)
        .floatingBar()
    }
}
