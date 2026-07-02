import Foundation

/// The set of gestures MotionSpeak knows about. Add a case here to extend the app —
/// the Record picker, CSV naming, classifier mapping, and haptics all key off this enum.
enum GestureLabel: String, CaseIterable, Identifiable, Codable {
    case knockKnock = "knock_knock"
    case wristRoll = "wrist_roll"
    case airC = "air_c"
    case noise = "noise"

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .knockKnock: return "Knock Knock"
        case .wristRoll: return "Wrist Roll"
        case .airC: return "Air C"
        case .noise: return "Noise"
        }
    }

    /// Noise is recorded open-ended (until the user stops); real gestures use a fixed clip length.
    var isFixedLengthRecording: Bool { self != .noise }

    /// Fixed clip length for gesture recordings, in seconds.
    static let gestureClipDuration: TimeInterval = 2.0
}

/// A single detection produced by the live pipeline.
struct DetectionEvent: Identifiable {
    let id = UUID()
    let label: GestureLabel
    let date: Date
    let confidence: Double
    let source: Source

    enum Source: String {
        case coreML = "Core ML"
        case ruleBased = "Rule-based"
    }
}
