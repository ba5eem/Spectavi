import SwiftUI

@main
struct SpectaviApp: App {
    @State private var model = AppModel()

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(model)
                .preferredColorScheme(.dark)
                .tint(Theme.cyan)
        }
    }
}

/// First launch shows the walkthrough; after that, the home screen.
struct RootView: View {
    @Environment(AppModel.self) private var model
    @AppStorage("hasOnboarded") private var hasOnboarded = false

    var body: some View {
        Group {
            if hasOnboarded {
                HomeView()
                    .task { model.start() }
            } else {
                OnboardingView { withAnimation { hasOnboarded = true } }
            }
        }
    }
}
