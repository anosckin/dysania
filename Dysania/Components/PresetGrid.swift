import SwiftUI

/// Buttons for the values people pick most, in even columns. Long names and
/// large text get fewer columns, so no word is broken or cut off.
struct PresetGrid<Value: Hashable, Content: View>: View {
    let values: [Value]
    /// How many to try, from most to fewest.
    let columns: [Int]
    @ViewBuilder let button: (Value) -> Content

    var body: some View {
        ViewThatFits(in: .horizontal) {
            ForEach(columns, id: \.self) { columns in
                EvenColumns(columns: columns) {
                    ForEach(values, id: \.self, content: button)
                }
            }
        }
    }
}

/// Asks for enough room to give every column the width of the widest button.
/// A `Grid` only asks for the sum of them, then splits it evenly and squeezes
/// the widest one.
private struct EvenColumns: Layout {
    let columns: Int
    private let spacing: CGFloat = 8

    init(columns: Int) {
        self.columns = columns
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let gaps = spacing * CGFloat(columns - 1)
        let widest = subviews.map { $0.sizeThatFits(.unspecified).width }.max() ?? 0
        let width = proposal.width ?? widest * CGFloat(columns) + gaps
        let heights = rowHeights(subviews, columnWidth: (width - gaps) / CGFloat(columns))
        return CGSize(width: width, height: heights.reduce(0, +) + spacing * CGFloat(max(heights.count - 1, 0)))
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let columnWidth = (bounds.width - spacing * CGFloat(columns - 1)) / CGFloat(columns)
        var y = bounds.minY
        for (row, height) in rowHeights(subviews, columnWidth: columnWidth).enumerated() {
            for (column, index) in (row * columns ..< min((row + 1) * columns, subviews.count)).enumerated() {
                subviews[index].place(
                    at: CGPoint(x: bounds.minX + CGFloat(column) * (columnWidth + spacing), y: y + height / 2),
                    anchor: .leading,
                    proposal: ProposedViewSize(width: columnWidth, height: height)
                )
            }
            y += height + spacing
        }
    }

    private func rowHeights(_ subviews: Subviews, columnWidth: CGFloat) -> [CGFloat] {
        stride(from: 0, to: subviews.count, by: columns).map { start in
            subviews[start ..< min(start + columns, subviews.count)]
                .map { $0.sizeThatFits(ProposedViewSize(width: max(columnWidth, 0), height: nil)).height }
                .max() ?? 0
        }
    }
}
