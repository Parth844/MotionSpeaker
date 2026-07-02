import SwiftUI

@main
struct MotionSpeakWatchApp: App {
    // Activate WatchConnectivity as early as possible so queued transfers flush on launch.
    @StateObject private var connectivity = ConnectivityManager.shared
    @StateObject private var liveController = LiveSessionController()
    @StateObject private var recordController = RecordController()

    var body: some Scene {
        WindowGroup {
            TabView {
                NavigationStack {
                    RecordView()
                }
                .environmentObject(recordController)
                NavigationStack {
                    LiveView()
                }
                .environmentObject(liveController)
                NavigationStack {
                    SettingsView()
                }
                .environmentObject(connectivity)
                .environmentObject(recordController)
            }
            .tabViewStyle(.verticalPage)
        }
    }
}
