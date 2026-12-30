import Foundation
import SharedDefaults
import WebKit

/// Hands the page and the voice files to the web view under an address of the keyboard's own, so nothing of it
/// goes over a network and a file is never read whole into the keyboard's memory.
final class VoiceFileServer: NSObject, WKURLSchemeHandler {
    static let scheme = "hayatar-voice"
    static let testRecordingName = "test-audio.pcm"
    /// The engine built for one thread and for several, as the keyboard's build bundles them.
    private static let engineNames: Set = ["tinyasr.wasm", "tinyasr-mt.wasm"]
    private static let pageName = "page.html"
    private static let scripts = [
        pageName: VoicePage.html, "engine.js": VoicePage.engineScript, "helper.js": VoicePage.helperScript,
        "sleeper.js": VoicePage.sleeperScript,
    ]

    static func pageURL(language: String, threads: Int, testRecording: TestRecording?) -> URL {
        URL(string: "\(scheme)://keyboard/\(pageName)?language=\(language)&threads=\(threads)\(testRecording.map { "#" + $0.rawValue } ?? "")")!
    }

    private let store: VoiceFileStore

    init(store: VoiceFileStore) {
        self.store = store
    }

    /// How the page hears the recording a test script left in the folder, in the microphone's place.
    enum TestRecording: String {
        case asFastAsHeard = "recording"
        case atSpeechPace = "recording-realtime"
    }

    /// The number of threads a test script asks the engine to use, in a file it left in the folder.
    var testThreads: Int? {
        #if targetEnvironment(simulator)
        return (try? String(contentsOf: store.directory.appendingPathComponent("test-threads"), encoding: .utf8))
            .flatMap { Int($0.trimmingCharacters(in: .whitespacesAndNewlines)) }
        #else
        return nil
        #endif
    }

    var testRecording: TestRecording? {
        #if targetEnvironment(simulator)
        guard FileManager.default.fileExists(atPath: store.directory.appendingPathComponent(Self.testRecordingName).path) else { return nil }
        return FileManager.default.fileExists(atPath: store.directory.appendingPathComponent("test-at-speech-pace").path) ? .atSpeechPace : .asFastAsHeard
        #else
        return nil
        #endif
    }

    func webView(_ webView: WKWebView, start task: WKURLSchemeTask) {
        guard let url = task.request.url, let body = body(named: url.lastPathComponent) else {
            task.didFailWithError(URLError(.fileDoesNotExist))
            return
        }
        let type: String
        switch url.pathExtension {
        case "html": type = "text/html; charset=utf-8"
        case "wasm": type = "application/wasm"
        case "js": type = "text/javascript; charset=utf-8"
        default: type = "application/octet-stream"
        }
        // The two policies isolate the page from other origins, which WebKit asks for before it gives a page threads.
        let headers = [
            "Content-Type": type, "Content-Length": "\(body.count)",
            "Cross-Origin-Opener-Policy": "same-origin", "Cross-Origin-Embedder-Policy": "require-corp",
        ]
        guard let response = HTTPURLResponse(url: url, statusCode: 200, httpVersion: "HTTP/1.1", headerFields: headers) else {
            task.didFailWithError(URLError(.badServerResponse))
            return
        }
        task.didReceive(response)
        task.didReceive(body)
        task.didFinish()
    }

    func webView(_ webView: WKWebView, stop task: WKURLSchemeTask) {}

    private func body(named name: String) -> Data? {
        if let script = Self.scripts[name] { return Data(script.utf8) }
        if Self.engineNames.contains(name) {
            return Bundle.main.url(forResource: name, withExtension: nil).flatMap { try? Data(contentsOf: $0, options: .mappedIfSafe) }
        }
        guard VoiceFile(rawValue: name) != nil || (name == Self.testRecordingName && testRecording != nil) else { return nil }
        return try? Data(contentsOf: store.directory.appendingPathComponent(name), options: .mappedIfSafe)
    }
}
