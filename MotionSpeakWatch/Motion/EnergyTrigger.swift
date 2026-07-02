import Foundation

/// Detects candidate gesture starts from acceleration-magnitude energy.
///
/// Maintains a sliding 100 ms window (5 samples at 50 Hz) of acceleration magnitudes
/// and fires when the window's variance exceeds a tunable threshold (default 0.05 g²).
/// The caller is responsible for debounce/cooldown.
final class EnergyTrigger {
    /// Variance threshold in g². Tunable from Settings.
    var threshold: Double

    private var window: RingBuffer<Double>

    init(sampleRate: Double = 50.0, windowDuration: TimeInterval = 0.1, threshold: Double = 0.05) {
        self.threshold = threshold
        let samples = max(2, Int((sampleRate * windowDuration).rounded()))
        window = RingBuffer(capacity: samples)
    }

    /// Feed one acceleration magnitude (in g). Returns true when the full window's
    /// variance exceeds the threshold.
    func process(magnitude: Double) -> Bool {
        window.append(magnitude)
        guard window.isFull else { return false }
        return variance(of: window.snapshot()) > threshold
    }

    func reset() {
        window.removeAll()
    }

    /// Population variance. Exposed for unit tests.
    func variance(of values: [Double]) -> Double {
        guard !values.isEmpty else { return 0 }
        let mean = values.reduce(0, +) / Double(values.count)
        let sumSquared = values.reduce(0) { $0 + ($1 - mean) * ($1 - mean) }
        return sumSquared / Double(values.count)
    }
}
