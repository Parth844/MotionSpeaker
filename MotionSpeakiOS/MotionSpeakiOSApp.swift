import SwiftUI

@main
struct MotionSpeakiOSApp: App {
    @StateObject private var connectivity = PhoneConnectivityManager.shared

    var body: some Scene {
        WindowGroup {
            RecordingsListView()
                .environmentObject(connectivity)
        }
    }
}
