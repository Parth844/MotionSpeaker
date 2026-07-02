import Foundation

/// One device-motion sample at 50 Hz.
/// Data columns (11): timestamp, userAcceleration xyz (in g), rotationRate xyz (rad/s),
/// attitude quaternion wxyz. The CSV adds a trailing label column.
struct MotionSample {
    let timestamp: TimeInterval
    let accelX: Double
    let accelY: Double
    let accelZ: Double
    let rotX: Double
    let rotY: Double
    let rotZ: Double
    let quatW: Double
    let quatX: Double
    let quatY: Double
    let quatZ: Double

    /// Magnitude of user acceleration in g. Drives the energy trigger and the knock detector.
    var accelMagnitude: Double {
        (accelX * accelX + accelY * accelY + accelZ * accelZ).squareRoot()
    }
}
