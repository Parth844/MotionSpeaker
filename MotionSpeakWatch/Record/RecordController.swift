import Foundation
import WatchKit

/// Drives the Record tab: countdown → capture at 50 Hz → stream to CSV →
/// hand the file to WatchConnectivity for transfer to the iPhone.
@MainActor
final class RecordController: ObservableObject {
    enum Phase: Equatable {
        case idle
        case countdown(Int)
        case recording(elapsed: TimeInterval)
        case saving

        var isBusy: Bool { self != .idle }
    }

    @Published private(set) var phase: Phase = .idle
    @Published var selectedLabel: GestureLabel = .knockKnock
    @Published private(set) var counts: [GestureLabel: Int] = [:]
    @Published private(set) var lastError: String?

    private let motion = MotionCapture()
    private var writer: CSVWriter?
    private var countdownTask: Task<Void, Never>?
    private var recordingStart: Date?
    private var elapsedTimer: Timer?

    init() {
        refreshCounts()
    }

    func refreshCounts() {
        counts = CSVWriter.recordingCounts()
    }

    // MARK: - Recording flow

    func beginRecording() {
        guard phase == .idle else { return }
        lastError = nil
        let label = selectedLabel
        countdownTask = Task { [weak self] in
            guard let self else { return }
            for tick in stride(from: 3, through: 1, by: -1) {
                phase = .countdown(tick)
                WKInterfaceDevice.current().play(.click)
                try? await Task.sleep(nanoseconds: 1_000_000_000)
                if Task.isCancelled { return }
            }
            startCapture(label: label)
        }
    }

    /// Stops an open-ended noise recording, or cancels the countdown.
    func stopOrCancel() {
        countdownTask?.cancel()
        countdownTask = nil
        switch phase {
        case .countdown:
            phase = .idle
        case .recording:
            finishCapture()
        default:
            break
        }
    }

    private func startCapture(label: GestureLabel) {
        let writer: CSVWriter
        do {
            writer = try CSVWriter(label: label)
        } catch {
            lastError = "Could not create file: \(error.localizedDescription)"
            phase = .idle
            return
        }
        self.writer = writer

        WKInterfaceDevice.current().play(.start)
        recordingStart = Date()
        phase = .recording(elapsed: 0)

        let fixedDuration: TimeInterval? = label.isFixedLengthRecording ? GestureLabel.gestureClipDuration : nil
        let startUptime = ProcessInfo.processInfo.systemUptime

        // The callback runs on the motion queue and writes straight to disk —
        // no in-memory accumulation, so open-ended noise sessions stay flat on memory.
        let started = motion.start { [weak self] sample in
            try? writer.append(sample)

            if let fixedDuration, sample.timestamp - startUptime >= fixedDuration {
                Task { @MainActor in
                    self?.finishCapture()
                }
            }
        }

        guard started else {
            writer?.discard()
            writer = nil
            lastError = "Device motion unavailable"
            phase = .idle
            return
        }

        // UI elapsed readout for open-ended noise sessions.
        elapsedTimer = Timer.scheduledTimer(withTimeInterval: 0.5, repeats: true) { [weak self] _ in
            Task { @MainActor in
                guard let self, let start = self.recordingStart, case .recording = self.phase else { return }
                self.phase = .recording(elapsed: Date().timeIntervalSince(start))
            }
        }
    }

    private func finishCapture() {
        guard case .recording = phase, let writer else { return }
        phase = .saving
        motion.stop()
        elapsedTimer?.invalidate()
        elapsedTimer = nil
        recordingStart = nil
        self.writer = nil

        do {
            let url = try writer.close()
            ConnectivityManager.shared.transfer(fileURL: url)
            WKInterfaceDevice.current().play(.success)
            refreshCounts()
        } catch {
            lastError = "Save failed: \(error.localizedDescription)"
            WKInterfaceDevice.current().play(.failure)
        }
        phase = .idle
    }
}
