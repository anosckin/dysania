import SwiftUI

/// The line under the alarms that says how loud they ring. It's always there.
/// The tip pops up under it once, and points at where to find the steps later.
struct VolumeFooter: View {
    let isShowingTip: Bool
    let onHelp: () -> Void
    let onCloseTip: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 4) { line }
                VStack(alignment: .leading, spacing: 2) { line }
            }
            .font(.footnote)
            // The arrow hangs down from the line, over the edge of the tip.
            .zIndex(1)

            if isShowingTip {
                tip
                    .transition(.opacity)
            }
        }
        .buttonStyle(.plain)
        .padding(.vertical, 4)
    }

    @ViewBuilder
    private var line: some View {
        Text("Rings at your alarm volume.")
            .foregroundStyle(.secondary)
        Button(action: onHelp) {
            Text("How to Set It")
                .fontWeight(.semibold)
                .contentShape(.rect.inset(by: -10))
        }
        .overlay(alignment: .bottom) {
            if isShowingTip {
                TipArrow()
                    .offset(y: 13)
                    .transition(.opacity)
            }
        }
    }

    private var tip: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .firstTextBaseline) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Make sure your alarm is loud enough")
                        .font(.headline)
                    Text("The volume buttons can turn your alarm down too. You can stop that in Settings.")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
                Spacer(minLength: 8)
                Button(action: onCloseTip) {
                    Image(systemName: "xmark")
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(.secondary)
                        .contentShape(.rect.inset(by: -14))
                }
                .accessibilityLabel("Close")
            }
            Button(action: onHelp) {
                Text("Show Me How")
                    .font(.subheadline.weight(.semibold))
                    .contentShape(.rect.inset(by: -10))
            }
        }
        .padding()
        .overlay {
            RoundedRectangle(cornerRadius: 16)
                .strokeBorder(.separator)
        }
        .frame(maxWidth: 420, alignment: .leading)
    }
}

/// Covers a bit of the tip's edge, so the two read as one shape.
private struct TipArrow: View {
    var body: some View {
        ZStack {
            Triangle()
                .fill(.background)
            Triangle()
                .stroke(.separator)
        }
        .frame(width: 18, height: 9)
        .accessibilityHidden(true)
    }

    /// Open at the bottom, where it meets the tip.
    private struct Triangle: Shape {
        func path(in rect: CGRect) -> Path {
            Path { path in
                path.move(to: CGPoint(x: rect.minX, y: rect.maxY))
                path.addLine(to: CGPoint(x: rect.midX, y: rect.minY))
                path.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
            }
        }
    }
}
