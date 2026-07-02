import XCTest
@testable import MotionSpeakWatch

final class KnockDetectorTests: XCTestCase {

    private let sampleRate = 50.0

    /// Builds a 1.5 s magnitude array (75 samples) with spikes at the given sample indices.
    private func magnitudes(spikesAt indices: [Int], height: Double = 2.0, baseline: Double = 0.05) -> [Double] {
        var values = [Double](repeating: baseline, count: 75)
        for index in indices where index < values.count {
            values[index] = height
        }
        return values
    }

    func testDetectsTwoKnocks300msApart() {
        // 300 ms gap = 15 samples at 50 Hz — squarely inside the 200–500 ms window.
        let values = magnitudes(spikesAt: [20, 35])
        XCTAssertTrue(RuleBasedKnockDetector.detectDoubleKnock(magnitudes: values, sampleRate: sampleRate))
    }

    func testDetectsAtGapBoundaries() {
        // Exactly 200 ms (10 samples) and exactly 500 ms (25 samples) are inclusive.
        XCTAssertTrue(RuleBasedKnockDetector.detectDoubleKnock(
            magnitudes: magnitudes(spikesAt: [20, 30]), sampleRate: sampleRate))
        XCTAssertTrue(RuleBasedKnockDetector.detectDoubleKnock(
            magnitudes: magnitudes(spikesAt: [20, 45]), sampleRate: sampleRate))
    }

    func testRejectsSingleKnock() {
        let values = magnitudes(spikesAt: [30])
        XCTAssertFalse(RuleBasedKnockDetector.detectDoubleKnock(magnitudes: values, sampleRate: sampleRate))
    }

    func testRejectsKnocksTooCloseTogether() {
        // 100 ms apart (5 samples) — below the 200 ms minimum.
        let values = magnitudes(spikesAt: [20, 25])
        XCTAssertFalse(RuleBasedKnockDetector.detectDoubleKnock(magnitudes: values, sampleRate: sampleRate))
    }

    func testRejectsKnocksTooFarApart() {
        // 700 ms apart (35 samples) — beyond the 500 ms maximum.
        let values = magnitudes(spikesAt: [20, 55])
        XCTAssertFalse(RuleBasedKnockDetector.detectDoubleKnock(magnitudes: values, sampleRate: sampleRate))
    }

    func testRejectsWeakPeaks() {
        // Two well-timed bumps that never exceed the 1.5 g threshold.
        let values = magnitudes(spikesAt: [20, 35], height: 1.2)
        XCTAssertFalse(RuleBasedKnockDetector.detectDoubleKnock(magnitudes: values, sampleRate: sampleRate))
    }

    func testRejectsFlatSignal() {
        let values = [Double](repeating: 0.03, count: 75)
        XCTAssertFalse(RuleBasedKnockDetector.detectDoubleKnock(magnitudes: values, sampleRate: sampleRate))
    }

    func testSustainedBurstCollapsesToOnePeak() {
        // 400 ms of continuous >1.5 g shaking is one burst, not multiple knocks.
        var values = [Double](repeating: 0.05, count: 75)
        for i in 20...40 { values[i] = 2.0 }
        XCTAssertFalse(RuleBasedKnockDetector.detectDoubleKnock(magnitudes: values, sampleRate: sampleRate))
    }

    func testThirdSpuriousPeakStillDetects() {
        // Knocks at 200 ms gap plus an unrelated early spike — pair search should still find it.
        let values = magnitudes(spikesAt: [2, 30, 40])
        XCTAssertTrue(RuleBasedKnockDetector.detectDoubleKnock(magnitudes: values, sampleRate: sampleRate))
    }

    func testPeakIndicesCollapsesBursts() {
        let values: [Double] = [0, 0, 1.8, 2.5, 1.9, 0, 0, 1.7, 0]
        let peaks = RuleBasedKnockDetector.peakIndices(in: values, threshold: 1.5)
        XCTAssertEqual(peaks, [3, 7]) // burst 2...4 collapses to its max at index 3
    }

    func testClassifyReturnsKnockPrediction() {
        let detector = RuleBasedKnockDetector()
        let window = magnitudes(spikesAt: [20, 35]).enumerated().map { i, mag in
            MotionSample(
                timestamp: Double(i) / sampleRate,
                accelX: mag, accelY: 0, accelZ: 0,
                rotX: 0, rotY: 0, rotZ: 0,
                quatW: 1, quatX: 0, quatY: 0, quatZ: 0
            )
        }
        let prediction = detector.classify(window: window)
        XCTAssertEqual(prediction?.label, .knockKnock)
        XCTAssertEqual(prediction?.confidence, 1.0)
    }

    func testClassifyReturnsNilForQuietWindow() {
        let detector = RuleBasedKnockDetector()
        let window = (0..<75).map { i in
            MotionSample(
                timestamp: Double(i) / sampleRate,
                accelX: 0.02, accelY: 0.01, accelZ: 0.02,
                rotX: 0, rotY: 0, rotZ: 0,
                quatW: 1, quatX: 0, quatY: 0, quatZ: 0
            )
        }
        XCTAssertNil(detector.classify(window: window))
    }
}
