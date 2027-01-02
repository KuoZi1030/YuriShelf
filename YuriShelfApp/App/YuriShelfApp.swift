import SwiftUI

@main
struct YuriShelfApp: App {
    @StateObject private var environment: AppEnvironment

    init() {
        BundledFontRegistry.ensureRegistered()
        _environment = StateObject(wrappedValue: AppEnvironment())
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(environment)
                .tint(YuriTheme.accent)
        }
    }
}
