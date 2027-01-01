import SwiftUI

/// The privacy policy, at the end of Settings. Apple wants it findable in the app, not up front.
struct PrivacySection: View {
    @State private var isPresentingPolicy = false

    var body: some View {
        Button {
            isPresentingPolicy = true
        } label: {
            Text("Privacy Policy")
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(.rect)
        }
        .tint(.primary)
        .sheet(isPresented: $isPresentingPolicy) {
            SafariView(url: AppLinks.privacyPolicy)
                .ignoresSafeArea()
        }
    }
}
