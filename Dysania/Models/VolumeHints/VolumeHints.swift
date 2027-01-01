import Foundation

/// What the app has said about the alarm volume. It can't see that volume, so
/// it says each of these once and never nags anyone who has already set it.
struct VolumeHints: Hashable, Sendable {
    /// The raw values are what's saved.
    enum Progress: String, Sendable {
        case waiting
        case showing
        case done
    }

    /// Pops up under the first alarm.
    var tip: Progress
    /// Asks if it was loud enough, after the first "I'm Up".
    var question: Progress

    /// Does nothing if it has been shown before.
    mutating func showTip() {
        if tip == .waiting { tip = .showing }
    }

    mutating func closeTip() {
        tip = .done
    }

    /// Does nothing if it has been asked before. Takes the tip's place, so the
    /// two are never on screen together.
    mutating func ask() {
        guard question == .waiting else { return }
        question = .showing
        tip = .done
    }

    mutating func closeQuestion() {
        question = .done
    }

    /// Whatever is showing. What still waits gets its turn later.
    mutating func closeAll() {
        if tip == .showing { tip = .done }
        if question == .showing { question = .done }
    }
}
