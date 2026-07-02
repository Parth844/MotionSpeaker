import Foundation
import WatchKit
import AppIntents

/// Runs the live detection pipeline inside a WKExtendedRuntimeSession (self-care type,
/// see WKBackgroundModes in Info.plist and README).
///
/// Pipeline (all sample processing happens on MotionCapture's background queue):
///   50 Hz device motion → 3 s ring buffer → 100 ms energy trigger → wait for the
///   1.5 s window around the trigger to complete → classify → debounce → haptic + log.
final class LiveSessionController: NSObject, ObservableObject {
    enum SessionState: Equatable {
        case idle
        case starting
        case running
        case expiring
        case invalidated(String)

        var description: String {
            switch self {
            case .idle: return "Off"
            case .starting: return "Starting…"
            case .running: return "Listening"
            case .expiring: return "Session expiring soon"
            case .invalidated(let reason): return "Stopped: \(reason)"
            }
        }
    }

    // Window geometry at 50 Hz: 3 s ring buffer; 1.5 s classification window placed
    // around the trigger point (0.5 s before, 1.0 s after).
    private static let ringCapacity = 150
    private static let windowSize = 75
    private static let samplesAfterTrigger = 50

    @Published private(set) var state: SessionState = .idle
    @Published private(set) var detections: [DetectionEvent] = []
    @Published private(set) var usingCoreMLModel = false

    private var session: WKExtendedRuntimeSession?
    private let motion = MotionCapture()
    private var ring = RingBuffer<MotionSample>(capacity: LiveSessionController.ringCapacity)
    private var trigger = EnergyTrigger()
    private var classifier: GestureClassifying = RuleBasedKnockDetector()
    private let dispatcher: ActionDispatcher = DefaultActionDispatcher()

    // Pipeline state, touched only on the motion queue.
    private var sampleCounter = 0
    private var pendingClassifyAt: Int? // sampleCounter value at which the window is complete
    private var cooldownUntil: TimeInterval = 0
    private var confidenceThreshold = AppSettings.defaultConfidenceThreshold
    private var cooldownDuration = AppSettings.defaultCooldown

    var isActive: Bool {
        if case .running = state { return true }
        if case .starting = state { return true }
        if case .expiring = state { return true }
        return false
    }

    // MARK: - Start / stop

    @MainActor
    func start() {
        guard !isActive else { return }
        // Snapshot tunables once per session; the motion queue reads the copies.
        trigger = EnergyTrigger(threshold: AppSettings.energyThreshold)
        confidenceThreshold = AppSettings.confidenceThreshold
        cooldownDuration = AppSettings.cooldown
        classifier = GestureClassifierFactory.make()
        usingCoreMLModel = classifier is CoreMLGestureClassifier

        ring.removeAll()
        sampleCounter = 0
        pendingClassifyAt = nil
        cooldownUntil = 0

        state = .starting
        let session = WKExtendedRuntimeSession()
        session.delegate = self
        self.session = session
        session.start()
    }

    @MainActor
    func stop() {
        motion.stop()
        session?.invalidate()
        session = nil
        if state != .idle { state = .idle }
    }

    @MainActor
    func clearLog() {
        detections.removeAll()
    }

    private func startMotionPipeline() {
        motion.start { [weak self] sample in
            self?.process(sample)
        }
    }

    // MARK: - Pipeline (runs on the motion background queue)

    private func process(_ sample: MotionSample) {
        ring.append(sample)
        sampleCounter += 1

        let triggered = trigger.process(magnitude: sample.accelMagnitude)

        if pendingClassifyAt == nil,
           triggered,
           sample.timestamp >= cooldownUntil,
           sampleCounter >= Self.windowSize - Self.samplesAfterTrigger {
            // Wait until 1.0 s of post-trigger motion has arrived before classifying.
            pendingClassifyAt = sampleCounter + Self.samplesAfterTrigger
        }

        if let target = pendingClassifyAt, sampleCounter >= target {
            pendingClassifyAt = nil
            let window = ring.suffix(Self.windowSize)
            classify(window: window, at: sample.timestamp)
        }
    }

    private func classify(window: [MotionSample], at timestamp: TimeInterval) {
        guard window.count == Self.windowSize,
              let prediction = classifier.classify(window: window) else { return }

        // Noise predictions are silently ignored; everything else must clear the threshold.
        guard prediction.label != .noise, prediction.confidence > confidenceThreshold else { return }

        cooldownUntil = timestamp + cooldownDuration
        trigger.reset()

        let event = DetectionEvent(
            label: prediction.label,
            date: Date(),
            confidence: prediction.confidence,
            source: prediction.source
        )
        dispatcher.dispatch(event)
        donateIntent(for: prediction.label)

        DispatchQueue.main.async {
            self.detections.insert(event, at: 0)
            if self.detections.count > 50 {
                self.detections.removeLast(self.detections.count - 50)
            }
        }
    }

    /// Donate the v1 App Intent so Shortcuts learns about detections.
    private func donateIntent(for label: GestureLabel) {
        guard let gesture = GestureEntity(rawValue: label.rawValue) else { return }
        let intent = LogGestureIntent()
        intent.gesture = gesture
        Task { try? await IntentDonationManager.shared.donate(intent: intent) }
    }
}

// MARK: - WKExtendedRuntimeSessionDelegate

extension LiveSessionController: WKExtendedRuntimeSessionDelegate {
    func extendedRuntimeSessionDidStart(_ extendedRuntimeSession: WKExtendedRuntimeSession) {
        DispatchQueue.main.async {
            self.state = .running
        }
        startMotionPipeline()
    }

    func extendedRuntimeSessionWillExpire(_ extendedRuntimeSession: WKExtendedRuntimeSession) {
        DispatchQueue.main.async {
            self.state = .expiring
        }
    }

    func extendedRuntimeSession(
        _ extendedRuntimeSession: WKExtendedRuntimeSession,
        didInvalidateWith reason: WKExtendedRuntimeSessionInvalidationReason,
        error: Error?
    ) {
        motion.stop()
        DispatchQueue.main.async {
            self.session = nil
            self.state = .invalidated(Self.describe(reason))
        }
    }

    private static func describe(_ reason: WKExtendedRuntimeSessionInvalidationReason) -> String {
        switch reason {
        case .none: return "ended"
        case .sessionInProgress: return "another session in progress"
        case .expired: return "time expired"
        case .resignedFrontmost: return "app left foreground"
        case .suppressedBySystem: return "suppressed by system"
        case .error: return "error"
        @unknown default: return "unknown"
        }
    }
}
