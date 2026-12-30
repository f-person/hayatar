import XCTest
@testable import SharedDefaults

final class VoiceFilesTests: XCTestCase {
    private var folder: URL!
    private var store: VoiceFileStore!

    override func setUpWithError() throws {
        folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        store = VoiceFileStore(directory: folder.appendingPathComponent("voice"))
    }

    override func tearDown() {
        try? FileManager.default.removeItem(at: folder)
    }

    private func download(holding text: String) throws -> URL {
        let file = folder.appendingPathComponent(UUID().uuidString)
        try Data(text.utf8).write(to: file)
        return file
    }

    func testChecksumIsTheStandardOne() throws {
        XCTAssertEqual(
            try VoiceFileStore.sha256(of: download(holding: "abc")),
            "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad")
        XCTAssertEqual(
            try VoiceFileStore.sha256(of: download(holding: "")),
            "e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855")
    }

    func testNothingIsThereBeforeADownload() {
        XCTAssertEqual(store.missingFiles, VoiceFile.allCases)
    }

    func testAFileThatIsNotThePinnedVersionIsRefusedAndRemoved() throws {
        let downloaded = try download(holding: "an error page in the model's place")
        XCTAssertThrowsError(try store.install(.model, from: downloaded)) {
            XCTAssertEqual($0 as? VoiceFileError, .checksumMismatch(.model))
        }
        XCTAssertFalse(FileManager.default.fileExists(atPath: downloaded.path))
        XCTAssertEqual(store.missingFiles, VoiceFile.allCases)
    }

    func testFilesInPlaceAreNotMissingAndRemovingTakesThemAll() throws {
        try FileManager.default.createDirectory(at: store.directory, withIntermediateDirectories: true)
        try Data().write(to: store.url(of: .model))
        XCTAssertEqual(store.missingFiles, [.speechDetector])
        store.removeAll()
        XCTAssertEqual(store.missingFiles, VoiceFile.allCases)
    }

    func testEveryFileIsPinnedToAFullChecksumAndASecureSource() {
        for file in VoiceFile.allCases {
            XCTAssertEqual(file.sha256.count, 64, file.rawValue)
            XCTAssertEqual(file.source.scheme, "https", file.rawValue)
            XCTAssertEqual(file.source.lastPathComponent, file.rawValue)
        }
        XCTAssertEqual(VoiceFile.totalByteCount, 38_750_250)
    }
}
