import SwiftUI

extension View {
    /// A box over the bottom of the app, whichever screen is open.
    func floatingBar() -> some View {
        frame(maxWidth: .infinity, alignment: .leading)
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
