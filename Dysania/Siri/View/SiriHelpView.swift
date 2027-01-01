import SwiftUI

/// How adding an alarm through Siri goes, as the conversation it is.
struct SiriHelpView: View {
    @Environment(\.dismiss) private var dismiss

    /// An example. What's said to Siri is never translated: it only knows the phrase in English.
    private let example = Alarm(
        id: UUID(), name: "", upBy: ClockTime(hour: 7, minute: 0), weekdays: [], plan: .severity(.standard),
        rings: Severity.standard.rings, turnedOnAt: nil, quietUntil: nil
    )

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 10) {
                    bubble(SiriAlarm.phrase, isMine: true)
                    bubble(String(localized: "What time do you have to be up by?"), isMine: false)
                    bubble("7", isMine: true)
                    bubble(SiriAlarm.answer(for: example), isMine: false)
                    Text("It gets your default config.")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .padding(.top, 10)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding()
            }
            .navigationTitle("Alarms with Siri")
            .toolbarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
                .flat()
            }
        }
        .presentationBackground(.background)
        .presentationDetents([.medium, .large])
    }

    /// Drawn, so it has Siri's colours. Apple's own symbol only comes in one.
    private var siri: some View {
        Circle()
            .fill(AngularGradient(colors: [.pink, .purple, .blue, .cyan, .pink], center: .center))
            .frame(width: 24, height: 24)
            .accessibilityHidden(true)
    }

    private func bubble(_ text: String, isMine: Bool) -> some View {
        HStack(alignment: .bottom, spacing: 8) {
            if !isMine { siri }
            bubbleText(text, isMine: isMine)
        }
    }

    private func bubbleText(_ text: String, isMine: Bool) -> some View {
        Text(verbatim: text)
            .padding(.horizontal, 14)
            .padding(.vertical, 9)
            .foregroundStyle(isMine ? Color.white : Color.primary)
            .background(isMine ? AnyShapeStyle(Color.accentColor) : AnyShapeStyle(.quaternary), in: .rect(cornerRadius: 18))
            .frame(maxWidth: .infinity, alignment: isMine ? .trailing : .leading)
            // Leaves the other side free, so it reads as two people.
            .padding(isMine ? .leading : .trailing, 32)
            .accessibilityLabel(isMine ? String(localized: "You say \(text)") : String(localized: "Siri says \(text)"))
    }
}
