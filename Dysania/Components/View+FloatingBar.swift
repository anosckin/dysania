import SwiftUI

extension View {
    /// A box over the bottom of the app, whichever screen is open.
    func floatingBar() -> some View {
        frame(maxWidth: .infinity, alignment: .leading)
            .padding()
            // A plain colour: the background style is see-through while a sheet comes up in dark mode.
            .background(Color(.systemBackground), in: .rect(cornerRadius: 16))
            .overlay {
                RoundedRectangle(cornerRadius: 16)
                    .strokeBorder(.separator)
            }
            .frame(maxWidth: 480)
            .padding(.horizontal)
            .padding(.bottom, 8)
    }
}
