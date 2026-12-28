import Foundation

extension UserFacingError {
    static let alarmsNotAllowed = UserFacingError(
        title: "Dysania Isn't Allowed to Ring",
        message: "Allow alarms for Dysania in the Settings app, then try again."
    )

    static let couldNotAskForAlarms = UserFacingError(
        title: "Couldn't Ask to Ring",
        message: "iOS didn't show the question. You can allow alarms for Dysania in the Settings app instead."
    )

    static let puzzlesAreLocked = UserFacingError(
        title: "Can't Change the Puzzles Yet",
        message: "An alarm still has rings to go. Try again once you're up."
    )

    static func alarmIsActive(_ alarm: Alarm) -> UserFacingError {
        UserFacingError(
            title: "Can't Change \(alarm.upBy.text) Yet",
            message: "It still has rings to go. Press I'm Up first."
        )
    }

    static func configIsActive(name: String) -> UserFacingError {
        UserFacingError(
            title: "Can't Change \(name) Yet",
            message: "An alarm that uses it still has rings to go. Try again once you're up."
        )
    }
}
