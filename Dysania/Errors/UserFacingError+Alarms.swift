import Foundation

extension UserFacingError {
    static let alarmsNotAllowed = UserFacingError(
        title: "Dysania Isn't Allowed to Ring",
        message: "Allow alarms for Dysania in Settings, then try again."
    )

    static let couldNotAskForAlarms = UserFacingError(
        title: "Couldn't Ask to Ring",
        message: "iOS didn't show the question. You can allow alarms for Dysania in Settings instead."
    )
}
