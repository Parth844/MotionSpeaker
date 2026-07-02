import XCTest
@testable import MotionSpeakWatch

final class RingBufferTests: XCTestCase {

    func testEmptyBuffer() {
        let buffer = RingBuffer<Int>(capacity: 5)
        XCTAssertTrue(buffer.isEmpty)
        XCTAssertFalse(buffer.isFull)
        XCTAssertEqual(buffer.count, 0)
        XCTAssertEqual(buffer.snapshot(), [])
    }

    func testAppendBelowCapacity() {
        var buffer = RingBuffer<Int>(capacity: 5)
        buffer.append(1)
        buffer.append(2)
        buffer.append(3)
        XCTAssertEqual(buffer.count, 3)
        XCTAssertFalse(buffer.isFull)
        XCTAssertEqual(buffer.snapshot(), [1, 2, 3])
        XCTAssertEqual(buffer[0], 1)
        XCTAssertEqual(buffer[2], 3)
    }

    func testOverwritesOldestWhenFull() {
        var buffer = RingBuffer<Int>(capacity: 3)
        for i in 1...5 { buffer.append(i) }
        XCTAssertTrue(buffer.isFull)
        XCTAssertEqual(buffer.count, 3)
        XCTAssertEqual(buffer.snapshot(), [3, 4, 5])
    }

    func testCountNeverExceedsCapacity() {
        var buffer = RingBuffer<Int>(capacity: 10)
        for i in 0..<1000 { buffer.append(i) }
        XCTAssertEqual(buffer.count, 10)
        XCTAssertEqual(buffer.snapshot(), Array(990..<1000))
    }

    func testSuffix() {
        var buffer = RingBuffer<Int>(capacity: 5)
        for i in 1...7 { buffer.append(i) } // holds 3...7
        XCTAssertEqual(buffer.suffix(3), [5, 6, 7])
        XCTAssertEqual(buffer.suffix(5), [3, 4, 5, 6, 7])
        XCTAssertEqual(buffer.suffix(10), [3, 4, 5, 6, 7]) // clamped to count
        XCTAssertEqual(buffer.suffix(0), [])
    }

    func testRemoveAll() {
        var buffer = RingBuffer<Int>(capacity: 3)
        for i in 1...5 { buffer.append(i) }
        buffer.removeAll()
        XCTAssertTrue(buffer.isEmpty)
        XCTAssertEqual(buffer.snapshot(), [])
        buffer.append(42)
        XCTAssertEqual(buffer.snapshot(), [42])
    }

    func testWorksWithStructs() {
        var buffer = RingBuffer<MotionSample>(capacity: 150)
        for i in 0..<300 {
            buffer.append(makeSample(timestamp: Double(i) / 50.0))
        }
        XCTAssertEqual(buffer.count, 150)
        XCTAssertEqual(buffer[0].timestamp, 150.0 / 50.0, accuracy: 1e-9)
        XCTAssertEqual(buffer[149].timestamp, 299.0 / 50.0, accuracy: 1e-9)
    }

    private func makeSample(timestamp: TimeInterval) -> MotionSample {
        MotionSample(
            timestamp: timestamp,
            accelX: 0, accelY: 0, accelZ: 0,
            rotX: 0, rotY: 0, rotZ: 0,
            quatW: 1, quatX: 0, quatY: 0, quatZ: 0
        )
    }
}
