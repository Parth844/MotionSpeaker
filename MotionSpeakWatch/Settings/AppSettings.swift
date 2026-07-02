import Foundation
import SwiftUI

/// Single source of truth for tunable-setting keys and defaults.
/// Views bind via @AppStorage; the live pipeline reads UserDefaults directly.
/// Only small scalar preferences live here — motion data goes to CSV files on disk.
enum AppSettings {
    static let energyThresholdKey = "energyTriggerThreshold"
    static let confidenceThresholdKey = "confidenceThreshold"
    static let cooldownKey = "detectionCooldown"

    static let defaultEnergyThreshold = 0.05   // g²
    static let defaultConfidenceThreshold = 0.85
    static let defaultCooldown = 1.2           // s

    static var energyThreshold: Double {
        value(forKey: energyThresholdKey, default: defaultEnergyThreshold)
    }

    static var confidenceThreshold: Double {
        value(forKey: confidenceThresholdKey, default: defaultConfidenceThreshold)
    }

    static var cooldown: Double {
        value(forKey: cooldownKey, default: defaultCooldown)
    }

    private static func value(forKey key: String, default defaultValue: Double) -> Double {
        UserDefaults.standard.object(forKey: key) as? Double ?? defaultValue
    }
}
