import SwiftUI

/// SETTINGS tab: pipeline tunables (persisted via @AppStorage), recording cleanup,
/// and WatchConnectivity transfer status.
struct SettingsView: View {
    @EnvironmentObject private var connectivity: ConnectivityManager
    @EnvironmentObject private var recordController: RecordController

    @AppStorage(AppSettings.energyThresholdKey)
    private var energyThreshold = AppSettings.defaultEnergyThreshold
    @AppStorage(AppSettings.confidenceThresholdKey)
    private var confidenceThreshold = AppSettings.defaultConfidenceThreshold
    @AppStorage(AppSettings.cooldownKey)
    private var cooldown = AppSettings.defaultCooldown

    @State private var showingDeleteConfirmation = false

    var body: some View {
        Form {
            Section("Detection") {
                VStack(alignment: .leading) {
                    Text("Energy trigger: \(energyThreshold, specifier: "%.3f") g²")
                        .font(.footnote)
                    Slider(value: $energyThreshold, in: 0.005...0.3, step: 0.005)
                }
                VStack(alignment: .leading) {
                    Text("Confidence: \(confidenceThreshold, specifier: "%.2f")")
                        .font(.footnote)
                    Slider(value: $confidenceThreshold, in: 0.5...0.99, step: 0.01)
                }
                VStack(alignment: .leading) {
                    Text("Cooldown: \(cooldown, specifier: "%.1f") s")
                        .font(.footnote)
                    Slider(value: $cooldown, in: 0.5...5.0, step: 0.1)
                }
                Text("Changes apply the next time Gesture Mode starts.")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }

            Section("Transfers") {
                HStack {
                    Text("Pending")
                    Spacer()
                    Text("\(connectivity.pendingTransferCount)")
                        .foregroundStyle(.secondary)
                }
                HStack {
                    Text("iPhone")
                    Spacer()
                    Text(connectivity.isReachable ? "Reachable" : "Not reachable")
                        .foregroundStyle(connectivity.isReachable ? .green : .secondary)
                }
            }

            Section {
                Button("Delete all recordings", role: .destructive) {
                    showingDeleteConfirmation = true
                }
            }
        }
        .navigationTitle("Settings")
        .onAppear { connectivity.refreshPendingCount() }
        .confirmationDialog(
            "Delete all recorded CSV files?",
            isPresented: $showingDeleteConfirmation,
            titleVisibility: .visible
        ) {
            Button("Delete All", role: .destructive) {
                try? CSVWriter.deleteAllRecordings()
                recordController.refreshCounts()
            }
            Button("Cancel", role: .cancel) {}
        }
    }
}
