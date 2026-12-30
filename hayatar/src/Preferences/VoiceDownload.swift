import Foundation
import SharedDefaults

/// Downloads the voice files into the folder the keyboard reads them from, one after another, and keeps only
/// those that match their pinned checksum.
final class VoiceDownload: NSObject, ObservableObject, URLSessionDownloadDelegate {
    enum Phase: Equatable {
        case absent
        case downloading(fraction: Double)
        case present
        case failed(reason: String)
    }

    @Published private(set) var phase: Phase

    private let store: VoiceFileStore?
    private var pending: [VoiceFile] = []
    private var finishedByteCount: Int64 = 0
    private lazy var session = URLSession(configuration: .default, delegate: self, delegateQueue: .main)

    init(store: VoiceFileStore? = .shared) {
        self.store = store
        phase = store?.missingFiles.isEmpty == true ? .present : .absent
    }

    func start() {
        guard let store else {
            phase = .failed(reason: "The folder shared with the keyboard cannot be reached.")
            return
        }
        if case .downloading = phase { return }
        pending = store.missingFiles
        finishedByteCount = VoiceFile.totalByteCount - pending.reduce(0) { $0 + $1.byteCount }
        downloadNext()
    }

    func remove() {
        session.getAllTasks { $0.forEach { $0.cancel() } }
        pending = []
        store?.removeAll()
        phase = .absent
    }

    private func downloadNext() {
        guard let file = pending.first else {
            phase = .present
            return
        }
        phase = .downloading(fraction: Double(finishedByteCount) / Double(VoiceFile.totalByteCount))
        session.downloadTask(with: file.source).resume()
    }

    func urlSession(_ session: URLSession, downloadTask: URLSessionDownloadTask, didWriteData bytesWritten: Int64,
                    totalBytesWritten: Int64, totalBytesExpectedToWrite: Int64) {
        guard !pending.isEmpty else { return }
        phase = .downloading(fraction: Double(finishedByteCount + totalBytesWritten) / Double(VoiceFile.totalByteCount))
    }

    func urlSession(_ session: URLSession, downloadTask: URLSessionDownloadTask, didFinishDownloadingTo location: URL) {
        guard let store, let file = pending.first else { return }
        do {
            try store.install(file, from: location)
            finishedByteCount += file.byteCount
            pending.removeFirst()
            downloadNext()
        } catch {
            pending = []
            phase = .failed(reason: "The downloaded \(file.rawValue) is not the expected file.")
        }
    }

    func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: Error?) {
        guard let error, !pending.isEmpty else { return }
        pending = []
        phase = .failed(reason: error.localizedDescription)
    }
}
