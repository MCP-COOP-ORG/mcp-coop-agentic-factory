internal import SwiftUI

/// Точка входа параллельного модульного приложения `AgenticFactoryApp` (`Green`-контур миграции).
@main
struct AgenticFactoryApp: App {
    @State private var bootstrapper = AppBootstrapper()

    var body: some Scene {
        WindowGroup {
            AppRootView(bootstrapper: bootstrapper)
        }
    }
}
