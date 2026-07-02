import Foundation
import WatchConnectivity

/// iPhone-side WatchConnectivity manager. Receives CSV files from the watch and
/// stores them under Documents/ReceivedRecordings for listing and export.
final class PhoneConnectivityManager: NSObject, ObservableObject {
    static let shared = PhoneConnectivityManager()

    @Published private(set) var receivedFiles: [URL] = []
    @Published private(set) var isWatchReachable = false

    static var storageDirectory: URL {
        let documents = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        let dir = documents.appendingPathComponent("ReceivedRecordings", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    private override init() {
        super.init()
        refreshFileList()
        guard WCSession.isSupported() else { return }
        let session = WCSession.default
        session.delegate = self
        session.activate()
    }

    func refreshFileList() {
        let urls = (try? FileManager.default.contentsOfDirectory(
            at: Self.storageDirectory, includingPropertiesForKeys: nil
        )) ?? []
        let sorted = urls.filter { $0.pathExtension == "csv" }
            .sorted { $0.lastPathComponent > $1.lastPathComponent }
        DispatchQueue.main.async {
            self.receivedFiles = sorted
        }
    }

    func delete(_ url: URL) {
        try? FileManager.default.removeItem(at: url)
        refreshFileList()
    }
}

extension PhoneConnectivityManager: WCSessionDelegate {
    func session(
        _ session: WCSession,
        activationDidCompleteWith activationState: WCSessionActivationState,
        error: Error?
    ) {
        DispatchQueue.main.async {
            self.isWatchReachable = session.isReachable
        }
    }

    func sessionDidBecomeInactive(_ session: WCSession) {}

    func sessionDidDeactivate(_ session: WCSession) {
        // Re-activate after a watch switch, per WCSession docs.
        session.activate()
    }

    func sessionReachabilityDidChange(_ session: WCSession) {
        DispatchQueue.main.async {
            self.isWatchReachable = session.isReachable
        }
    }

    func session(_ session: WCSession, didReceive file: WCSessionFile) {
        // The incoming temp file is deleted when this returns — move it immediately.
        let name = (file.metadata?["name"] as? String) ?? file.fileURL.lastPathComponent
        var destination = Self.storageDirectory.appendingPathComponent(name)
        if FileManager.default.fileExists(atPath: destination.path) {
            let base = destination.deletingPathExtension().lastPathComponent
            destination = Self.storageDirectory.appendingPathComponent("\(base)_\(UUID().uuidString.prefix(6)).csv")
        }
        try? FileManager.default.moveItem(at: file.fileURL, to: destination)
        refreshFileList()
    }
}
