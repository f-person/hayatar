import CryptoKit
import Foundation

/// A file of the Armenian speech model, by the name the keyboard's page asks for it under. Each is pinned to one
/// version of its source by a checksum, so a changed or damaged download is never used.
public enum VoiceFile: String, CaseIterable, Sendable {
    case model = "ka-hy.tzf.gz"
    case speechDetector = "silero_vad.onnx.gz"

    private static let repository = "https://huggingface.co/TelegramMessenger/TinyASR/resolve/0b8ad96c026b90e3d47e20fa2b3d7b0c87a68239/models/"

    public var source: URL {
        URL(string: Self.repository + rawValue)!
    }

    public var sha256: String {
        switch self {
        case .model: return "28977ea8f4dae34968e1bc8f717dc8c34773fdbad97e5991c4fa369e22e5d73b"
        case .speechDetector: return "4f4fd094f7d05a852d037c5c190c91fd2c0b87047f4f788da63ad7322e7fbc13"
        }
    }

    public var byteCount: Int64 {
        switch self {
        case .model: return 36_813_389
        case .speechDetector: return 1_936_861
        }
    }

    public static let totalByteCount = allCases.reduce(0) { $0 + $1.byteCount }
}

public enum VoiceFileError: Error, Equatable {
    case checksumMismatch(VoiceFile)
}

/// The folder the app downloads the voice files into and the keyboard reads them from.
public struct VoiceFileStore {
    public let directory: URL

    public init(directory: URL) {
        self.directory = directory
    }

    public static var shared: VoiceFileStore? {
        FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: SharedDefaults.appGroupID)
            .map { VoiceFileStore(directory: $0.appendingPathComponent("voice")) }
    }

    public func url(of file: VoiceFile) -> URL {
        directory.appendingPathComponent(file.rawValue)
    }

    public var missingFiles: [VoiceFile] {
        VoiceFile.allCases.filter { !FileManager.default.fileExists(atPath: url(of: $0).path) }
    }

    /// Moves a downloaded file into place when it is the pinned version, and removes it otherwise.
    public func install(_ file: VoiceFile, from downloaded: URL) throws {
        guard try Self.sha256(of: downloaded) == file.sha256 else {
            try? FileManager.default.removeItem(at: downloaded)
            throw VoiceFileError.checksumMismatch(file)
        }
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        try? FileManager.default.removeItem(at: url(of: file))
        try FileManager.default.moveItem(at: downloaded, to: url(of: file))
    }

    public func removeAll() {
        try? FileManager.default.removeItem(at: directory)
    }

    public static func sha256(of file: URL) throws -> String {
        let handle = try FileHandle(forReadingFrom: file)
        defer { try? handle.close() }
        var hasher = SHA256()
        while let piece = try handle.read(upToCount: 1 << 20), !piece.isEmpty {
            hasher.update(data: piece)
        }
        return hasher.finalize().map { String(format: "%02x", $0) }.joined()
    }
}
