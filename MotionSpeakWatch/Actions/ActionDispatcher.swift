import Foundation
import WatchKit
import os.log

/// Maps a detected gesture to an action. v1 ships a logging + haptic implementation;
/// the protocol seam is where per-gesture App Intents plug in later (see LogGestureIntent
/// for the working example already wired to Shortcuts).
protocol ActionDispatcher {
    func dispatch(_ detection: DetectionEvent)
}

struct DefaultActionDispatcher: ActionDispatcher {
    private static let logger = Logger(subsystem: "com.parth.motionspeak.watchkitapp", category: "actions")

    func dispatch(_ detection: DetectionEvent) {
        Self.logger.info(
            "Gesture detected: \(detection.label.rawValue, privacy: .public) confidence \(detection.confidence, format: .fixed(precision: 2))"
        )
        Task { @MainActor in
            WKInterfaceDevice.current().play(detection.label.detectionHaptic)
        }
    }
}

extension GestureLabel {
    /// Distinct haptic per gesture so detections are recognizable without looking.
    var detectionHaptic: WKHapticType {
        switch self {
        case .knockKnock: return .notification
        case .wristRoll: return .directionUp
        case .airC: return .success
        case .noise: return .click // never dispatched; noise detections are ignored upstream
        }
    }
}
