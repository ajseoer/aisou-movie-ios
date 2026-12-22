import SwiftUI

@main
@MainActor
struct AisouNativeIOSApp: App {
    @StateObject private var store = AisouStore()

    var body: some Scene {
        WindowGroup {
            AisouRootView()
                .environmentObject(store)
                .preferredColorScheme(.light)
        }
    }
}
