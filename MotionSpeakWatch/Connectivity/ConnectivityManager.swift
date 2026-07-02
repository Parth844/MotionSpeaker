import Foundation
import WatchConnectivity

/// Watch-side WatchConnectivity manager. Ships recorded CSVs to the iPhone via
/// `transferFile`, queueing locally until the session activates and retrying queued
/// files on activation and reachability changes.
final class ConnectivityManager: NSObject, ObservableObject {
    static let shared = ConnectivityManager()

    /// Files waiting for session activation before they can be handed to WCSession.
    /// (Once handed over, WCSession itself queues transfers across reachability drops.)
    private var pendingURLs: [URL] = []
    private let pendingLock = NSLock()

    @Published private(set) var pendingTransferCount = 0
    @Published private(set) var isReachable = false
    @Published private(set) var activationState: WCSessionActivationState = .notActivated

    private override init() {
        super.init()
        guard WCSession.isSupported() else { return }
        let session = WCSession.default
        session.delegate = self
        session.activate()
    }

    /// Queues a CSV for transfer to the iPhone.
    func transfer(fileURL: URL) {
        guard WCSession.isSupported() else { return }
        let session = WCSession.default
        if session.activationState == .activated {
            session.transferFile(fileURL, metadata: ["name": fileURL.lastPathComponent])
        } else {
            pendingLock.lock()
            pendingURLs.append(fileURL)
            pendingLock.unlock()
        }
        refreshPendingCount()
    }

    /// Hands any locally queued files to WCSession. Called on activation and reachability changes.
    private func flushPending() {
        guard WCSession.isSupported(), WCSession.default.activationState == .activated else { return }
        pendingLock.lock()
        let urls = pendingURLs
        pendingURLs.removeAll()
        pendingLock.unlock()
        for url in urls where FileManager.default.fileExists(atPath: url.path) {
            WCSession.default.transferFile(url, metadata: ["name": url.lastPathComponent])
        }
        refreshPendingCount()
    }

    func refreshPendingCount() {
        pendingLock.lock()
        let queued = pendingURLs.count
        pendingLock.unlock()
        let inFlight = WCSession.isSupported() ? WCSession.default.outstandingFileTransfers.count : 0
        DispatchQueue.main.async {
            self.pendingTransferCount = queued + inFlight
        }
    }
}

extension ConnectivityManager: WCSessionDelegate {
    func session(
        _ session: WCSession,
        activationDidCompleteWith activationState: WCSessionActivationState,
        error: Error?
    ) {
        DispatchQueue.main.async {
            self.activationState = activationState
            self.isReachable = session.isReachable
        }
        if activationState == .activated {
            flushPending()
        }
    }

    func sessionReachabilityDidChange(_ session: WCSession) {
        DispatchQueue.main.async {
            self.isReachable = session.isReachable
        }
        flushPending()
    }

    func session(_ session: WCSession, didFinish fileTransfer: WCSessionFileTransfer, error: Error?) {
        if error != nil {
            // Re-queue the file so it retries on the next activation/reachability change.
            pendingLock.lock()
            pendingURLs.append(fileTransfer.file.fileURL)
            pendingLock.unlock()
        }
        refreshPendingCount()
    }
}
