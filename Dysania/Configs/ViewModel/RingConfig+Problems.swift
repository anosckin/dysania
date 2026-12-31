import Foundation

extension [RingConfig] {
    /// `nil` when the name is fine. `id` is the config being edited.
    func problem(withName name: String, for id: UUID?) -> UserFacingError? {
        if name.isEmpty {
            return UserFacingError(
                title: String(localized: "Your Config Needs a Name"),
                message: String(localized: "It isn't saved yet. Give it a name you'll recognize, like No Excuses.")
            )
        }
        if contains(where: { $0.id != id && $0.name.localizedCaseInsensitiveCompare(name) == .orderedSame }) {
            return UserFacingError(
                title: String(localized: "That Name Is Taken"),
                message: String(localized: "You already have a config called \(name). Pick a different name.")
            )
        }
        return nil
    }
}

extension UserFacingError {
    static func configNotSaved(name: String) -> UserFacingError {
        UserFacingError(
            title: String(localized: "Couldn't Save \(name)"),
            message: String(localized: "Your rings are still here. Try saving again.")
        )
    }
}
