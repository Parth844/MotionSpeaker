import Foundation
import CoreMotion

/// Wraps CMMotionManager for 50 Hz device-motion capture.
///
/// Updates are delivered on a dedicated serial OperationQueue — never the main queue.
/// Consumers receive `MotionSample`s on that background queue and must marshal any
/// UI work back to the MainActor themselves.
final class MotionCapture {
    static let sampleRate: Double = 50.0

    private let motionManager = CMMotionManager()

    /// Serial background queue for motion callbacks, per the CMMotionManager contract.
    private let queue: OperationQueue = {
        let q = OperationQueue()
        q.name = "com.parth.motionspeak.motion"
        q.maxConcurrentOperationCount = 1
        q.qualityOfService = .userInitiated
        return q
    }()

    var isDeviceMotionAvailable: Bool { motionManager.isDeviceMotionAvailable }
    private(set) var isRunning = false

    /// Starts 50 Hz device-motion updates. `handler` is called on a background queue.
    /// Returns false if device motion is unavailable.
    @discardableResult
    func start(handler: @escaping (MotionSample) -> Void) -> Bool {
        guard motionManager.isDeviceMotionAvailable, !isRunning else {
            return isRunning
        }
        motionManager.deviceMotionUpdateInterval = 1.0 / Self.sampleRate
        motionManager.startDeviceMotionUpdates(to: queue) { motion, _ in
            guard let motion else { return }
            let q = motion.attitude.quaternion
            handler(MotionSample(
                timestamp: motion.timestamp,
                accelX: motion.userAcceleration.x,
                accelY: motion.userAcceleration.y,
                accelZ: motion.userAcceleration.z,
                rotX: motion.rotationRate.x,
                rotY: motion.rotationRate.y,
                rotZ: motion.rotationRate.z,
                quatW: q.w,
                quatX: q.x,
                quatY: q.y,
                quatZ: q.z
            ))
        }
        isRunning = true
        return true
    }

    func stop() {
        guard isRunning else { return }
        motionManager.stopDeviceMotionUpdates()
        isRunning = false
    }

    deinit {
        stop()
    }
}
