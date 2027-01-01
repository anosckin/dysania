import Foundation

/// How this copy of the app got onto the device.
struct InstallClient: Sendable {
    /// Put there from Xcode, not downloaded from the App Store or TestFlight.
    var isFromXcode: @Sendable () -> Bool
}

extension InstallClient {
    static func live(bundle: Bundle = .main) -> Self {
        Self(isFromXcode: {
            #if targetEnvironment(simulator)
                true
            #else
                // Xcode leaves this file in the app. The App Store and TestFlight take it out.
                bundle.url(forResource: "embedded", withExtension: "mobileprovision") != nil
            #endif
        })
    }
}
