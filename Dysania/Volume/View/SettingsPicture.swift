import SwiftUI
import UIKit

/// Part of the Settings app. Everything that doesn't matter for the step is a gray
/// bar, so it reads as a picture and not as something to tap.
struct SettingsPicture<Content: View>: View {
    var width: CGFloat = 320
    @ViewBuilder let content: Content

    var body: some View {
        content
            .font(.subheadline)
            .background(Color.settingsBackground)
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
            .frame(maxWidth: width)
            // In line with the text of the steps.
            .padding(.leading, 20)
            .dynamicTypeSize(...DynamicTypeSize.xxLarge)
            .allowsHitTesting(false)
            // The steps already say all of it.
            .accessibilityHidden(true)
    }

    private var shape: UnevenRoundedRectangle {
        UnevenRoundedRectangle(topLeadingRadius: 22, topTrailingRadius: 22)
    }
}

/// One page of Settings, with its name on top.
struct SettingsPicturePage<Content: View>: View {
    let title: String
    @ViewBuilder let content: Content

    var body: some View {
        VStack(spacing: 12) {
            Text(title)
                .font(.footnote.weight(.semibold))
            content
        }
        .padding([.horizontal, .top], 14)
    }
}

/// Rows that belong together.
struct SettingsPictureGroup<Content: View>: View {
    @ViewBuilder let content: Content

    var body: some View {
        VStack(spacing: 0) { content }
            .padding(.horizontal, 14)
            .background(Color.settingsRow, in: .rect(cornerRadius: 16))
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
                .frame(maxWidth: width)
                .frame(height: 8)
            Spacer(minLength: 0)
        }
        .foregroundStyle(.quaternary)
        .padding(.vertical, 9)
    }
}

extension Color {
    static let settingsBackground = Color(UIColor.systemGroupedBackground.behindSheets)
    static let settingsRow = Color(UIColor.secondarySystemGroupedBackground.behindSheets)
    static let settingsSidebar = Color(UIColor.systemGray5.behindSheets)
    static let settingsSelection = Color(UIColor.systemGray4.behindSheets)
}

private extension UIColor {
    /// In dark mode a sheet makes colors lighter. Settings isn't in a sheet, so its
    /// background is black.
    var behindSheets: UIColor {
        UIColor { traits in
            self.resolvedColor(with: traits.modifyingTraits { $0.userInterfaceLevel = .base })
        }
    }
}
