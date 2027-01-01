import Foundation

extension UserFacingError {
    static let alarmsNotAllowed = UserFacingError(
        title: String(localized: "Dysania Isn't Allowed to Ring"),
        message: String(localized: "Allow alarms for Dysania in the Settings app, then try again.")
    )

    static let couldNotAskForAlarms = UserFacingError(
        title: String(localized: "Couldn't Ask to Ring"),
        message: String(localized: "iOS didn't show the question. You can allow alarms for Dysania in the Settings app instead.")
    )

    static let settingsNotLoaded = UserFacingError(
        title: String(localized: "Couldn't Load Your Settings"),
        message: String(localized: "Dysania couldn't read your configs and puzzles. Your alarms still ring. Close the app and open it again.")
    )

    static let puzzlesAreLocked = UserFacingError(
        title: String(localized: "Can't Change the Puzzles Yet"),
        message: String(localized: "An alarm still has rings to go. Try again once you're up.")
    )

    static let puzzlesCantTurnOff = UserFacingError(
        title: String(localized: "Can't Turn Off the Puzzles Yet"),
        message: String(localized: "An alarm still has rings to go. Wait for the last one, or press I'm Up and solve the puzzles.")
    )

    static func alarmIsActive(_ alarm: Alarm) -> UserFacingError {
        UserFacingError(
            title: String(localized: "Can't Change \(alarm.label) Yet"),
            message: String(localized: "It still has rings to go. Press I'm Up first.")
        )
    }

    static func configIsActive(name: String) -> UserFacingError {
        UserFacingError(
            title: String(localized: "Can't Change \(name) Yet"),
            message: String(localized: "An alarm that uses it still has rings to go. Try again once you're up.")
        )
    }
}
