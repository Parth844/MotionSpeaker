import Foundation
import CoreML

struct GesturePrediction {
    let label: GestureLabel
    let confidence: Double
    let source: DetectionEvent.Source
}

/// A classifier consumes a fixed 1.5 s window (75 samples at 50 Hz) and returns
/// its best prediction, or nil if nothing recognizable is present.
protocol GestureClassifying {
    func classify(window: [MotionSample]) -> GesturePrediction?
}

// MARK: - Factory

enum GestureClassifierFactory {
    /// Prefers the Core ML model if `GestureClassifier.mlmodel` was compiled into the bundle;
    /// otherwise falls back to the rule-based knock detector so the app is testable pre-training.
    static func make() -> GestureClassifying {
        if let coreML = CoreMLGestureClassifier() {
            return coreML
        }
        return RuleBasedKnockDetector()
    }
}

// MARK: - Rule-based fallback (knock_knock only)

/// Detects a double knock: two acceleration-magnitude peaks above 1.5 g
/// separated by 200–500 ms. Used until a trained Core ML model is dropped in.
struct RuleBasedKnockDetector: GestureClassifying {
    var peakThreshold: Double = 1.5      // g
    var minPeakGap: TimeInterval = 0.2   // s
    var maxPeakGap: TimeInterval = 0.5   // s
    var sampleRate: Double = MotionCapture.sampleRate

    func classify(window: [MotionSample]) -> GesturePrediction? {
        let magnitudes = window.map(\.accelMagnitude)
        guard Self.detectDoubleKnock(
            magnitudes: magnitudes,
            sampleRate: sampleRate,
            peakThreshold: peakThreshold,
            minGap: minPeakGap,
            maxGap: maxPeakGap
        ) else { return nil }
        // Rule-based detection has no probability; report full confidence so it
        // always clears the user's confidence threshold.
        return GesturePrediction(label: .knockKnock, confidence: 1.0, source: .ruleBased)
    }

    /// Pure function so unit tests can drive it with synthetic magnitude arrays.
    static func detectDoubleKnock(
        magnitudes: [Double],
        sampleRate: Double,
        peakThreshold: Double = 1.5,
        minGap: TimeInterval = 0.2,
        maxGap: TimeInterval = 0.5
    ) -> Bool {
        let peaks = peakIndices(in: magnitudes, threshold: peakThreshold)
        guard peaks.count >= 2 else { return false }
        for i in 0..<(peaks.count - 1) {
            for j in (i + 1)..<peaks.count {
                let gap = Double(peaks[j] - peaks[i]) / sampleRate
                if gap >= minGap && gap <= maxGap { return true }
            }
        }
        return false
    }

    /// Local maxima above `threshold`. Consecutive above-threshold samples collapse
    /// to the single largest sample of that burst, so one physical knock = one peak.
    static func peakIndices(in values: [Double], threshold: Double) -> [Int] {
        var peaks: [Int] = []
        var burstStart: Int? = nil
        for (i, v) in values.enumerated() {
            if v > threshold {
                if burstStart == nil { burstStart = i }
            } else if let start = burstStart {
                let burst = start..<i
                let maxIndex = burst.max { values[$0] < values[$1] }!
                peaks.append(maxIndex)
                burstStart = nil
            }
        }
        if let start = burstStart {
            let burst = start..<values.count
            let maxIndex = burst.max { values[$0] < values[$1] }!
            peaks.append(maxIndex)
        }
        return peaks
    }
}

// MARK: - Core ML classifier

/// Wraps a Create ML Activity Classifier model named `GestureClassifier.mlmodel`.
///
/// The model is expected to have one MLMultiArray input per CSV feature column
/// (accel_x … quat_z, each shaped [windowSize]) plus the LSTM `stateIn` array,
/// and outputs `label` (String) and `labelProbability` ([String: Double]) —
/// the interface Create ML generates for activity classifiers.
final class CoreMLGestureClassifier: GestureClassifying {
    private let model: MLModel
    private let windowSize: Int

    init?() {
        // Xcode compiles .mlmodel -> .mlmodelc at build time.
        guard let url = Bundle.main.url(forResource: "GestureClassifier", withExtension: "mlmodelc"),
              let model = try? MLModel(contentsOf: url) else {
            return nil
        }
        self.model = model

        // Read the expected window length from any feature input's shape.
        let inputs = model.modelDescription.inputDescriptionsByName
        if let feature = inputs.first(where: { $0.key != "stateIn" })?.value,
           let shape = feature.multiArrayConstraint?.shape.last?.intValue {
            windowSize = shape
        } else {
            windowSize = 75
        }
    }

    func classify(window: [MotionSample]) -> GesturePrediction? {
        guard window.count >= windowSize else { return nil }
        let samples = Array(window.suffix(windowSize))

        let featureValues: [String: [Double]] = [
            "accel_x": samples.map(\.accelX), "accel_y": samples.map(\.accelY), "accel_z": samples.map(\.accelZ),
            "rot_x": samples.map(\.rotX), "rot_y": samples.map(\.rotY), "rot_z": samples.map(\.rotZ),
            "quat_w": samples.map(\.quatW), "quat_x": samples.map(\.quatX),
            "quat_y": samples.map(\.quatY), "quat_z": samples.map(\.quatZ)
        ]

        var inputs: [String: MLFeatureValue] = [:]
        for (name, description) in model.modelDescription.inputDescriptionsByName {
            guard let constraint = description.multiArrayConstraint else { continue }
            if name == "stateIn" {
                // Fresh state per window: zeros.
                guard let state = try? MLMultiArray(shape: constraint.shape, dataType: .double) else { return nil }
                inputs[name] = MLFeatureValue(multiArray: state)
            } else if let values = featureValues[name] {
                guard let array = try? MLMultiArray(shape: [NSNumber(value: windowSize)], dataType: .double) else {
                    return nil
                }
                for (i, v) in values.enumerated() { array[i] = NSNumber(value: v) }
                inputs[name] = MLFeatureValue(multiArray: array)
            } else {
                // Model expects a feature we don't produce — bail rather than feed garbage.
                return nil
            }
        }

        guard let provider = try? MLDictionaryFeatureProvider(dictionary: inputs),
              let output = try? model.prediction(from: provider),
              let labelString = output.featureValue(for: "label")?.stringValue,
              let label = GestureLabel(rawValue: labelString) else {
            return nil
        }

        var confidence = 1.0
        if let probs = output.featureValue(for: "labelProbability")?.dictionaryValue,
           let p = probs[labelString]?.doubleValue {
            confidence = p
        }
        return GesturePrediction(label: label, confidence: confidence, source: .coreML)
    }
}
