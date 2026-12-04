import SwiftUI

@main
struct FreeVoiceApp: App {
    @StateObject private var callManager = CallManager()
    @StateObject private var authManager = SupabaseAuthManager()

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environmentObject(callManager)
                .environmentObject(authManager)
        }
    }
}
