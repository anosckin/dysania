import Foundation
import Observation

@MainActor @Observable
final class Router {
    var path: [Destination] = []

    enum Destination: Hashable {
        case configs
        case puzzles
    }

    func navigate(to destination: Destination) {
        path.append(destination)
    }
}
