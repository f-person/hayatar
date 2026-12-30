import Foundation
import SharedDefaults
import WebKit

/// Hands the page and the voice files to the web view under an address of the keyboard's own, so nothing of it
/// goes over a network and a file is never read whole into the keyboard's memory.
final class VoiceFileServer: NSObject, WKURLSchemeHandler {
    static let scheme = "hayatar-voice"
    static let testRecordingName = "test-audio.pcm"
    private static let engineName = "tinyasr.wasm"
    private static let pageName = "page.html"

    static func pageURL(language: String, hearsTestRecording: Bool) -> URL {
        URL(string: "\(scheme)://keyboard/\(pageName)?language=\(language)\(hearsTestRecording ? "#recording" : "")")!
    }

    private let store: VoiceFileStore

    init(store: VoiceFileStore) {
        self.store = store
    }

    var hasTestRecording: Bool {
        #if targetEnvironment(simulator)
        FileManager.default.fileExists(atPath: store.directory.appendingPathComponent(Self.testRecordingName).path)
        #else
        false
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
        if name == Self.pageName { return Data(VoicePage.html.utf8) }
        if name == Self.engineName {
            return Bundle.main.url(forResource: name, withExtension: nil).flatMap { try? Data(contentsOf: $0, options: .mappedIfSafe) }
        }
        guard VoiceFile(rawValue: name) != nil || (name == Self.testRecordingName && hasTestRecording) else { return nil }
        return try? Data(contentsOf: store.directory.appendingPathComponent(name), options: .mappedIfSafe)
    }
}
