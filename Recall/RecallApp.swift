import SwiftUI

@main
struct RecallApp: App {
    @State private var model = RecallModel()

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(model)
                .preferredColorScheme(.dark)
        }
    }
}

struct RootView: View {
    @Environment(RecallModel.self) private var model

    var body: some View {
        Group {
            switch model.phase {
            case .welcome:
                WelcomeView()
            case .denied:
                AccessDeniedView()
            case .scanning:
                ScanningView()
                    .onAppear { Task { await model.refresh() } }
            case .empty:
                EmptyLibraryView()
            case .ready:
                MomentsTimelineView()
            }
        }
        .animation(.smooth, value: model.phase)
    }
}
