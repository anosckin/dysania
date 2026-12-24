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
                Group {
                    if let wakeUp {
                        WakeUpBar(wakeUp: wakeUp) {
                            Task { await viewModel.markUp(wakeUp) }
                        }
                        .id(wakeUp.alarmId)
                        .transition(.move(edge: .bottom).combined(with: .opacity))
                    }
                }
                .animation(.default, value: wakeUp)
            }
        }
        .sheet(isPresented: $viewModel.isPresentingProblems) {
            if let alarmId = viewModel.problemsAlarmId {
                ProblemsView(alarmId: alarmId)
            }
        }
        .environment(viewModel.router)
        .errorAlert($viewModel.alertError)
        .task { await viewModel.followAlarms() }
        .task { await viewModel.followRingAnswers() }
        .onChange(of: scenePhase, initial: true) { _, phase in
            guard phase == .active else { return }
            Task { await viewModel.appBecameActive() }
        }
    }
}
