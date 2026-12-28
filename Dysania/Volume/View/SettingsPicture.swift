import SwiftUI

/// Part of a screen in the Settings app. Everything that doesn't matter for the
/// step is a gray bar, so it reads as a picture and not as something to tap.
struct SettingsPicture<Content: View>: View {
    let title: String
    @ViewBuilder let content: Content

    var body: some View {
        VStack(spacing: 12) {
            Text(title)
                .font(.footnote.weight(.semibold))
            content
        }
        .font(.subheadline)
        .padding([.horizontal, .top], 14)
        .background(Color(.systemGroupedBackground))
        .clipShape(shape)
        .overlay { shape.strokeBorder(.separator) }
        // The rest of the screen goes on below.
        .mask {
            LinearGradient(
                stops: [.init(color: .black, location: 0.7), .init(color: .clear, location: 1)],
                startPoint: .top,
                endPoint: .bottom
            )
        }
        .frame(maxWidth: 320)
        .dynamicTypeSize(...DynamicTypeSize.xxLarge)
        .allowsHitTesting(false)
        // The steps already say all of it.
        .accessibilityHidden(true)
    }

    private var shape: UnevenRoundedRectangle {
        UnevenRoundedRectangle(topLeadingRadius: 22, topTrailingRadius: 22)
    }
}

/// White, like the groups of rows in Settings.
struct SettingsPictureGroup<Content: View>: View {
    @ViewBuilder let content: Content

    var body: some View {
        VStack(spacing: 0) { content }
            .padding(.horizontal, 14)
            .background(Color(.secondarySystemGroupedBackground), in: .rect(cornerRadius: 16))
    }
}

/// A row that doesn't matter for the step.
struct SettingsPictureFiller: View {
    let width: CGFloat

    var body: some View {
        HStack(spacing: 12) {
            RoundedRectangle(cornerRadius: 6)
                .frame(width: 24, height: 24)
            Capsule()
                .frame(width: width, height: 8)
            Spacer()
        }
        .foregroundStyle(.quaternary)
        .padding(.vertical, 9)
    }
}
