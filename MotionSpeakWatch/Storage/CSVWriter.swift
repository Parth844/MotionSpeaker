import Foundation

/// Streams motion samples to a CSV file in the app's Documents directory.
///
/// Files are named `<label>_yyyyMMdd_HHmmss.csv`. Writing is incremental (line by line
/// through a FileHandle) so open-ended "noise" sessions never accumulate samples in memory.
final class CSVWriter {
    enum CSVError: Error {
        case cannotCreateFile(URL)
        case alreadyClosed
    }

    static let header = "timestamp,accel_x,accel_y,accel_z,rot_x,rot_y,rot_z,quat_w,quat_x,quat_y,quat_z,label"

    let url: URL
    let label: GestureLabel
    private var handle: FileHandle?
    /// Appends arrive on the motion queue while close/discard run on the main actor.
    private let lock = NSLock()

    private static let fileNameFormatter: DateFormatter = {
        let f = DateFormatter()
        f.dateFormat = "yyyyMMdd_HHmmss"
        f.locale = Locale(identifier: "en_US_POSIX")
        return f
    }()

    static var documentsDirectory: URL {
        FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
    }

    init(label: GestureLabel, directory: URL = CSVWriter.documentsDirectory, date: Date = Date()) throws {
        self.label = label
        let name = "\(label.rawValue)_\(Self.fileNameFormatter.string(from: date)).csv"
        url = directory.appendingPathComponent(name)
        guard FileManager.default.createFile(atPath: url.path, contents: Data((Self.header + "\n").utf8)) else {
            throw CSVError.cannotCreateFile(url)
        }
        handle = try FileHandle(forWritingTo: url)
        try handle?.seekToEnd()
    }

    func append(_ sample: MotionSample) throws {
        lock.lock()
        defer { lock.unlock() }
        guard let handle else { throw CSVError.alreadyClosed }
        let line = [
            sample.timestamp, sample.accelX, sample.accelY, sample.accelZ,
            sample.rotX, sample.rotY, sample.rotZ,
            sample.quatW, sample.quatX, sample.quatY, sample.quatZ
        ].map { String(format: "%.6f", $0) }.joined(separator: ",") + ",\(label.rawValue)\n"
        try handle.write(contentsOf: Data(line.utf8))
    }

    /// Closes the file and returns its URL. The writer cannot be reused afterwards.
    @discardableResult
    func close() throws -> URL {
        lock.lock()
        defer { lock.unlock() }
        try handle?.close()
        handle = nil
        return url
    }

    /// Deletes the (possibly partial) file, e.g. when a recording is cancelled.
    func discard() {
        lock.lock()
        try? handle?.close()
        handle = nil
        lock.unlock()
        try? FileManager.default.removeItem(at: url)
    }

    deinit {
        try? handle?.close()
    }

    // MARK: - Recording inventory

    static func allRecordingURLs(in directory: URL = CSVWriter.documentsDirectory) -> [URL] {
        let urls = (try? FileManager.default.contentsOfDirectory(
            at: directory, includingPropertiesForKeys: nil
        )) ?? []
        return urls.filter { $0.pathExtension == "csv" }.sorted { $0.lastPathComponent < $1.lastPathComponent }
    }

    /// Number of saved clips per label, derived from file-name prefixes.
    static func recordingCounts(in directory: URL = CSVWriter.documentsDirectory) -> [GestureLabel: Int] {
        var counts: [GestureLabel: Int] = [:]
        for url in allRecordingURLs(in: directory) {
            let name = url.deletingPathExtension().lastPathComponent
            if let label = GestureLabel.allCases.first(where: { name.hasPrefix($0.rawValue + "_") }) {
                counts[label, default: 0] += 1
            }
        }
        return counts
    }

    static func deleteAllRecordings(in directory: URL = CSVWriter.documentsDirectory) throws {
        for url in allRecordingURLs(in: directory) {
            try FileManager.default.removeItem(at: url)
        }
    }
}
