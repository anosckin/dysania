import Foundation

extension [RingConfig] {
    /// `nil` when the name is fine. `id` is the config being edited.
    func problem(withName name: String, for id: UUID?) -> UserFacingError? {
        if name.isEmpty {
            return UserFacingError(
                title: "Your Config Needs a Name",
                message: "It isn't saved yet. Give it a name you'll recognize, like Early Flight."
            )
        }
        if contains(where: { $0.id != id && $0.name.localizedCaseInsensitiveCompare(name) == .orderedSame }) {
            return UserFacingError(
                title: "That Name Is Taken",
                message: "You already have a config called \(name). Pick a different name."
            )
        }
        return nil
    }
}

extension UserFacingError {
    static func configNotSaved(name: String) -> UserFacingError {
        UserFacingError(title: "Couldn't Save \(name)", message: "Your rings are still here. Try saving again.")
    }
}
