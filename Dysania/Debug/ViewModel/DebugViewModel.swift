import Foundation
import Observation

/// Sets what the app remembers, to see a screen again without waiting a week for it.
@MainActor @Observable
final class DebugViewModel {
    enum ViewState {
        case idle
        case loading
        case loaded
        case error(UserFacingError)
    }

    private(set) var viewState: ViewState = .idle
    private(set) var siriTip = SiriTip.defaultValue
    var alertError: UserFacingError?

    private let siriTipRepository: SiriTipRepository
    private let time: TimeClient
    private var watcher: Task<Void, Never>?

    init(siriTipRepository: SiriTipRepository = .live(), time: TimeClient = .live()) {
        self.siriTipRepository = siriTipRepository
        self.time = time
    }

    var isSiriTipShowing: Bool {
        siriTip.isShowing(at: time.now())
    }

    func setup() async {
        guard case .idle = viewState else { return }
        viewState = .loading
        do {
            siriTip = try await siriTipRepository.fetch()
            viewState = .loaded
            watch()
        } catch {
            viewState = .error(UserFacingError(
                title: "Couldn't Load the Debug Values",
                message: "Nothing was changed. Close this and open it again."
            ))
        }
    }

    func neverClosed() async {
        await set(SiriTip(closedAt: nil, wasUsed: siriTip.wasUsed))
    }

    func closedJustNow() async {
        await set(SiriTip(closedAt: time.now(), wasUsed: siriTip.wasUsed))
    }

    /// Just over the week it stays away for.
    func closedOverAWeekAgo() async {
        await set(SiriTip(closedAt: time.now().addingTimeInterval(-SiriTip.rest - 60), wasUsed: siriTip.wasUsed))
    }

    func setUsed(_ wasUsed: Bool) async {
        await set(SiriTip(closedAt: siriTip.closedAt, wasUsed: wasUsed))
    }

    private func set(_ tip: SiriTip) async {
        do {
            try await siriTipRepository.set(tip)
        } catch {
            alertError = UserFacingError(
                title: "Couldn't Change the Siri Tip",
                message: "It's as it was. Try the same thing again."
            )
        }
    }

    private func watch() {
        watcher = Task { [weak self, siriTipRepository] in
            do {
                for try await tip in await siriTipRepository.tipStream() {
                    guard let self else { return }
                    self.siriTip = tip
                }
            } catch {
                self?.alertError = UserFacingError(
                    title: "Lost Track of the Siri Tip",
                    message: "What's shown here may be old. Close this and open it again."
                )
            }
        }
    }

    isolated deinit {
        watcher?.cancel()
    }
}
