import SwiftUI

/// LIVE tab: toggle the extended runtime session and watch the detection log.
struct LiveView: View {
    @EnvironmentObject private var controller: LiveSessionController

    private static let timeFormatter: DateFormatter = {
        let f = DateFormatter()
        f.dateFormat = "HH:mm:ss"
        return f
    }()

    var body: some View {
        ScrollView {
            VStack(spacing: 8) {
                Button {
                    if controller.isActive {
                        controller.stop()
                    } else {
                        controller.start()
                    }
                } label: {
                    Label(
                        controller.isActive ? "Stop Gesture Mode" : "Start Gesture Mode",
                        systemImage: controller.isActive ? "stop.circle.fill" : "dot.radiowaves.left.and.right"
                    )
                    .font(.headline)
                    .frame(maxWidth: .infinity, minHeight: 44)
                }
                .tint(controller.isActive ? .red : .green)

                HStack {
                    Circle()
                        .fill(statusColor)
                        .frame(width: 8, height: 8)
                    Text(controller.state.description)
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                    Spacer()
                }

                if controller.isActive {
                    Text(controller.usingCoreMLModel ? "Core ML model" : "Rule-based (knock only)")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }

                Divider()

                if controller.detections.isEmpty {
                    Text("No detections yet")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .padding(.top, 8)
                } else {
                    ForEach(controller.detections) { event in
                        HStack {
                            VStack(alignment: .leading, spacing: 1) {
                                Text(event.label.displayName)
                                    .font(.footnote.weight(.semibold))
                                Text(Self.timeFormatter.string(from: event.date))
                                    .font(.caption2)
                                    .foregroundStyle(.secondary)
                            }
                            Spacer()
                            Text(String(format: "%.0f%%", event.confidence * 100))
                                .font(.caption.monospacedDigit())
                                .foregroundStyle(.green)
                        }
                        .padding(.vertical, 2)
                    }
                    Button("Clear Log") {
                        controller.clearLog()
                    }
                    .font(.footnote)
                    .tint(.secondary)
                }
            }
            .padding(.horizontal, 4)
        }
        .navigationTitle("Live")
    }

    private var statusColor: Color {
        switch controller.state {
        case .running: return .green
        case .starting, .expiring: return .orange
        case .idle: return .gray
        case .invalidated: return .red
        }
    }
}
