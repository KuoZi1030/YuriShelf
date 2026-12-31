import SwiftUI

@main
struct YuriShelfApp: App {
    @StateObject private var environment = AppEnvironment()

    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(environment)
                .tint(YuriTheme.accent)
        }
    }
}
