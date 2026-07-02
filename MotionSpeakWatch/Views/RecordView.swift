import SwiftUI

/// RECORD tab: pick a label, record a clip, watch per-label sample counts grow.
struct RecordView: View {
    @EnvironmentObject private var controller: RecordController

    var body: some View {
        ScrollView {
            VStack(spacing: 10) {
                Picker("Gesture", selection: $controller.selectedLabel) {
                    ForEach(GestureLabel.allCases) { label in
                        Text(label.displayName).tag(label)
                    }
                }
                .pickerStyle(.navigationLink)
                .disabled(controller.phase.isBusy)

                recordButton

                if let error = controller.lastError {
                    Text(error)
                        .font(.footnote)
                        .foregroundStyle(.red)
                }

                Divider()

                VStack(alignment: .leading, spacing: 4) {
                    ForEach(GestureLabel.allCases) { label in
                        HStack {
                            Text(label.displayName)
                                .font(.footnote)
                            Spacer()
                            Text("\(controller.counts[label, default: 0]) clips")
                                .font(.footnote.monospacedDigit())
                                .foregroundStyle(.secondary)
                        }
                    }
                }
            }
            .padding(.horizontal, 4)
        }
        .navigationTitle("Record")
        .onAppear { controller.refreshCounts() }
    }

    @ViewBuilder
    private var recordButton: some View {
        switch controller.phase {
        case .idle:
            Button {
                controller.beginRecording()
            } label: {
                Label("Record", systemImage: "record.circle")
                    .font(.headline)
                    .frame(maxWidth: .infinity, minHeight: 44)
            }
            .tint(.red)

        case .countdown(let tick):
            Button {
                controller.stopOrCancel()
            } label: {
                Text("\(tick)")
                    .font(.system(size: 34, weight: .bold, design: .rounded))
                    .frame(maxWidth: .infinity, minHeight: 44)
            }
            .tint(.orange)

        case .recording(let elapsed):
            Button {
                controller.stopOrCancel()
            } label: {
                VStack(spacing: 2) {
                    Label(
                        controller.selectedLabel.isFixedLengthRecording ? "Recording…" : "Stop",
                        systemImage: "stop.circle.fill"
                    )
                    .font(.headline)
                    Text(String(format: "%.1fs", elapsed))
                        .font(.footnote.monospacedDigit())
                        .foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, minHeight: 44)
            }
            .tint(.red)
            // Fixed-length gesture clips stop themselves at 2.0 s.
            .disabled(controller.selectedLabel.isFixedLengthRecording)

        case .saving:
            ProgressView("Saving…")
                .frame(maxWidth: .infinity, minHeight: 44)
        }
    }
}
