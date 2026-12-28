import SwiftUI

@main
struct DysaniaApp: App {
    var body: some Scene {
        WindowGroup {
            RootView()
        }
    }
}

struct RootView: View {
    @Environment(\.scenePhase) private var scenePhase
    @State private var viewModel = RootViewModel()

    var body: some View {
        @Bindable var viewModel = viewModel
        @Bindable var router = viewModel.router

        NavigationStack(path: $router.path) {
            AlarmListView()
                .navigationDestination(for: Router.Destination.self) { destination in
                    switch destination {
                    case .configs: ConfigListView()
                    }
                }
        }
        .safeAreaInset(edge: .bottom) {
            // Below every screen, so "I'm Up" is there wherever the app was left.
            TimelineView(.everyMinute) { context in
                let wakeUp = viewModel.wakeUp(at: context.date)
                VStack(spacing: 0) {
                    if viewModel.isAskingAboutVolume {
                        VolumeQuestionBar(
                            onTooQuiet: { Task { await viewModel.answerTooQuiet() } },
                            onLoudEnough: { Task { await viewModel.answerLoudEnough() } }
                        )
                        .transition(.move(edge: .bottom).combined(with: .opacity))
                    }
                    if let wakeUp {
                        WakeUpBar(wakeUp: wakeUp) {
                            Task { await viewModel.markUp(wakeUp) }
                        }
                        .id(wakeUp.alarmId)
                        .transition(.move(edge: .bottom).combined(with: .opacity))
                    }
                }
                .animation(.default, value: wakeUp)
                .animation(.default, value: viewModel.isAskingAboutVolume)
            }
        }
        .sheet(isPresented: $viewModel.isPresentingProblems) {
            if let alarmId = viewModel.problemsAlarmId {
                ProblemsView(alarmId: alarmId) {
                    Task { await viewModel.askAboutVolume() }
                }
            }
        }
        .sheet(isPresented: $viewModel.isPresentingVolumeHelp) {
            VolumeHelpView()
        }
        .environment(viewModel.router)
        .errorAlert($viewModel.alertError)
        .task { await viewModel.followAlarms() }
        .task { await viewModel.followRingAnswers() }
        .task { await viewModel.followVolumeHints() }
        .onChange(of: scenePhase, initial: true) { _, phase in
            switch phase {
            case .active: Task { await viewModel.appBecameActive() }
            case .background: Task { await viewModel.appWentToBackground() }
            default: break
            }
        }
    }
}
