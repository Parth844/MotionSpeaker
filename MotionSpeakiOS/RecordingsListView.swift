import SwiftUI

/// Single-screen companion UI: lists CSVs received from the watch and shares them.
struct RecordingsListView: View {
    @EnvironmentObject private var connectivity: PhoneConnectivityManager

    var body: some View {
        NavigationStack {
            Group {
                if connectivity.receivedFiles.isEmpty {
                    ContentUnavailableView(
                        "No recordings yet",
                        systemImage: "applewatch.radiowaves.left.and.right",
                        description: Text("Record gestures on your watch — CSVs land here automatically.")
                    )
                } else {
                    List {
                        ForEach(connectivity.receivedFiles, id: \.self) { url in
                            HStack {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(url.lastPathComponent)
                                        .font(.subheadline)
                                        .lineLimit(1)
                                    Text(fileSizeString(url))
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                }
                                Spacer()
                                ShareLink(item: url) {
                                    Image(systemName: "square.and.arrow.up")
                                }
                                .buttonStyle(.borderless)
                            }
                        }
                        .onDelete { indexSet in
                            for index in indexSet {
                                connectivity.delete(connectivity.receivedFiles[index])
                            }
                        }
                    }
                }
            }
            .navigationTitle("MotionSpeak")
            .toolbar {
                if !connectivity.receivedFiles.isEmpty {
                    ToolbarItem(placement: .topBarTrailing) {
                        ShareLink("Share All", items: connectivity.receivedFiles)
                    }
                }
            }
            .refreshable {
                connectivity.refreshFileList()
            }
        }
    }

    private func fileSizeString(_ url: URL) -> String {
        let attributes = try? FileManager.default.attributesOfItem(atPath: url.path)
        let size = (attributes?[.size] as? NSNumber)?.int64Value ?? 0
        return ByteCountFormatter.string(fromByteCount: size, countStyle: .file)
    }
}
