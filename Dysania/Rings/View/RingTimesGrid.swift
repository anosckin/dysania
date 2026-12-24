import SwiftUI

/// The times an alarm will ring, to look at.
struct RingTimesGrid: View {
    let upBy: ClockTime
    let rings: [Int]

    @ScaledMetric private var minWidth: CGFloat = 72

    var body: some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: minWidth), alignment: .leading)], alignment: .leading, spacing: 12) {
            ForEach(rings, id: \.self) { ring in
                Text(upBy.earlier(by: ring).text)
                    .monospacedDigit()
                    .lineLimit(1)
                    .fixedSize()
                    .transition(.opacity)
            }
        }
        .padding(.vertical, 4)
    }
}
