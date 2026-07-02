import Foundation
import AppIntents

/// Gesture parameter surfaced to Shortcuts.
enum GestureEntity: String, CaseIterable, AppEnum {
    case knockKnock = "knock_knock"
    case wristRoll = "wrist_roll"
    case airC = "air_c"

    static let typeDisplayRepresentation: TypeDisplayRepresentation = "Gesture"
    static let caseDisplayRepresentations: [GestureEntity: DisplayRepresentation] = [
        .knockKnock: "Knock Knock",
        .wristRoll: "Wrist Roll",
        .airC: "Air C"
    ]
}

/// Working v1 App Intent: logs a detected gesture. Detections donate this intent, and it
/// appears in Shortcuts, so users can already build "When MotionSpeak logs a gesture…"
/// automations. Future per-gesture actions follow the same shape.
struct LogGestureIntent: AppIntent {
    static let title: LocalizedStringResource = "Log Gesture"
    static let description = IntentDescription("Logs a MotionSpeak gesture detection.")

    @Parameter(title: "Gesture")
    var gesture: GestureEntity

    static var parameterSummary: some ParameterSummary {
        Summary("Log \(\.$gesture)")
    }

    func perform() async throws -> some IntentResult & ProvidesDialog {
        IntentGestureLog.shared.append(gesture)
        return .result(dialog: "Logged \(gesture.rawValue)")
    }
}

struct MotionSpeakShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(
            intent: LogGestureIntent(),
            phrases: ["Log a gesture in \(.applicationName)"],
            shortTitle: "Log Gesture",
            systemImageName: "hand.wave"
        )
    }
}

/// Tiny in-memory log the intent writes to, kept separate from the live-tab detection log.
final class IntentGestureLog {
    static let shared = IntentGestureLog()
    private(set) var entries: [(gesture: GestureEntity, date: Date)] = []
    private let lock = NSLock()

    func append(_ gesture: GestureEntity) {
        lock.lock()
        defer { lock.unlock() }
        entries.append((gesture, Date()))
    }
}
