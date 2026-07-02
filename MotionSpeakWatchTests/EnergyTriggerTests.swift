import XCTest
@testable import MotionSpeakWatch

final class EnergyTriggerTests: XCTestCase {

    func testVariance() {
        let trigger = EnergyTrigger()
        XCTAssertEqual(trigger.variance(of: []), 0)
        XCTAssertEqual(trigger.variance(of: [3, 3, 3]), 0)
        // Population variance of [1, 2, 3, 4, 5] is 2.
        XCTAssertEqual(trigger.variance(of: [1, 2, 3, 4, 5]), 2.0, accuracy: 1e-9)
    }

    func testNoTriggerBeforeWindowFills() {
        let trigger = EnergyTrigger(sampleRate: 50, windowDuration: 0.1, threshold: 0.0001)
        // Window holds 5 samples; the first 4 must never fire even with wild values.
        XCTAssertFalse(trigger.process(magnitude: 0.0))
        XCTAssertFalse(trigger.process(magnitude: 5.0))
        XCTAssertFalse(trigger.process(magnitude: 0.0))
        XCTAssertFalse(trigger.process(magnitude: 5.0))
    }

    func testQuietSignalDoesNotTrigger() {
        let trigger = EnergyTrigger(threshold: 0.05)
        // Resting wrist: tiny jitter around 0.02 g.
        for i in 0..<100 {
            let magnitude = 0.02 + 0.005 * sin(Double(i))
            XCTAssertFalse(trigger.process(magnitude: magnitude), "fired on quiet sample \(i)")
        }
    }

    func testEnergeticSignalTriggers() {
        let trigger = EnergyTrigger(threshold: 0.05)
        // Settle with quiet samples first.
        for _ in 0..<10 { _ = trigger.process(magnitude: 0.02) }
        // A sharp 2 g spike inside the 100 ms window produces variance >> 0.05 g².
        var fired = false
        for magnitude in [0.02, 2.0, 1.5, 0.8, 0.1] {
            if trigger.process(magnitude: magnitude) { fired = true }
        }
        XCTAssertTrue(fired)
    }

    func testThresholdIsRespected() {
        // Same signal, absurdly high threshold: must not fire.
        let strict = EnergyTrigger(threshold: 100.0)
        for _ in 0..<10 { _ = strict.process(magnitude: 0.02) }
        for magnitude in [0.02, 2.0, 1.5, 0.8, 0.1] {
            XCTAssertFalse(strict.process(magnitude: magnitude))
        }
    }

    func testResetClearsWindow() {
        let trigger = EnergyTrigger(threshold: 0.05)
        for _ in 0..<5 { _ = trigger.process(magnitude: 2.0) }
        trigger.reset()
        // After reset the window is empty again, so the next 4 samples can't fire.
        XCTAssertFalse(trigger.process(magnitude: 0.0))
        XCTAssertFalse(trigger.process(magnitude: 5.0))
        XCTAssertFalse(trigger.process(magnitude: 0.0))
        XCTAssertFalse(trigger.process(magnitude: 5.0))
    }
}
