import SharedDefaults
import UIKit
import WebKit

enum VoiceCaptureState: Equatable {
    case idle
    /// The microphone was asked for and has not opened yet.
    case starting
    /// The loudest sample of the last tenth of a second, 0 to 1.
    case listening(level: Float)
    case failed(reason: String)
}

/// Listens and recognises speech from inside the keyboard. iOS gives a keyboard extension no microphone of its
/// own; a web page the keyboard hosts may ask for one, and WebKit runs the page, the engine and the model with it,
/// in processes of its own. The page is made ready before the microphone key is tapped, so that the tap has only
/// the microphone to open and the first word is heard.
final class VoiceCapture: NSObject, WKScriptMessageHandler, WKUIDelegate, WKNavigationDelegate {
    var onChange: ((VoiceCaptureState) -> Void)?
    /// Words the engine will not change any more, each with the space before it.
    var onSettledText: ((String) -> Void)?
    /// The engine's current reading of the words after the settled ones, which the next reading replaces.
    var onUnfinishedText: ((String) -> Void)?
    private(set) var state = VoiceCaptureState.idle {
        didSet {
            guard state != oldValue else { return }
            onChange?(state)
        }
    }

    private var webView: WKWebView?
    private var isPageReady = false
    private var tappedAt: TimeInterval?
    private var preparedAt: TimeInterval = 0
    private static let messageName = "voice"
    private static var startScript: String { "startListening(\(Int(Date().timeIntervalSince1970 * 1000)))" }
    private static let language = "hy"
    private static let threads = 2
    private static let secondsToStart: TimeInterval = 10
    private static let secondsToFinish: TimeInterval = 15

    /// Loads the page when the voice files are there, without the microphone and without the engine.
    func prepare(in view: UIView) {
        guard webView == nil, let store = VoiceFileStore.shared, store.missingFiles.isEmpty else { return }
        let files = VoiceFileServer(store: store)
        let configuration = WKWebViewConfiguration()
        configuration.allowsInlineMediaPlayback = true
        configuration.mediaTypesRequiringUserActionForPlayback = []
        configuration.userContentController.add(self, name: Self.messageName)
        configuration.setURLSchemeHandler(files, forURLScheme: VoiceFileServer.scheme)
        #if targetEnvironment(simulator)
        // WebKit's test microphone: a Mac with no audio input gives the simulator none.
        configuration.preferences.setValue(true, forKey: "mockCaptureDevicesEnabled")
        #endif
        let webView = WKWebView(frame: CGRect(x: 0, y: 0, width: 1, height: 1), configuration: configuration)
        webView.uiDelegate = self
        webView.navigationDelegate = self
        webView.isUserInteractionEnabled = false
        // WebKit mutes the microphone of a page that is hidden or out of the view tree.
        webView.alpha = 0.01
        view.addSubview(webView)
        preparedAt = ProcessInfo.processInfo.systemUptime
        self.webView = webView
        webView.load(URLRequest(url: VoiceFileServer.pageURL(
            language: Self.language, threads: files.testThreads ?? Self.threads, testRecording: files.testRecording)))
    }

    func start(in view: UIView) {
        guard state == .idle || isFailed else { return }
        guard let store = VoiceFileStore.shared else {
            fail("Ձայնային մուտքը պահանջում է լիարժեք մուտք")
            return
        }
        guard store.missingFiles.isEmpty else {
            fail("Ձայնային մոդելը ներբեռնված չէ. բացեք Hayatar հավելվածը")
            return
        }
        prepare(in: view)
        guard let webView else { return }
        tappedAt = ProcessInfo.processInfo.systemUptime
        state = .starting
        report("starting")
        if isPageReady { webView.evaluateJavaScript(Self.startScript) }
        after(Self.secondsToStart, on: webView) { capture in
            if capture.state == .starting { capture.fail("the microphone did not open in \(Int(Self.secondsToStart)) s") }
        }
    }

    /// Lets the engine finish the sentence it is in, then goes idle. The page stays for the next listening.
    func finish() {
        guard let webView, state != .idle, !isFailed else {
            state = .idle
            return
        }
        webView.evaluateJavaScript("stopListening()")
        after(Self.secondsToFinish, on: webView) { capture in
            if capture.state != .idle { capture.close() }
        }
    }

    /// Ends listening at once and lets the page go, with the engine and the model it holds.
    func close() {
        webView?.configuration.userContentController.removeScriptMessageHandler(forName: Self.messageName)
        webView?.removeFromSuperview()
        webView = nil
        isPageReady = false
        if state != .idle, !isFailed { report("idle") }
        state = .idle
    }

    private var isFailed: Bool {
        if case .failed = state { return true }
        return false
    }

    private func fail(_ reason: String) {
        close()
        report("failed", reason)
        state = .failed(reason: reason)
    }

    private func after(_ seconds: TimeInterval, on page: WKWebView, _ action: @escaping (VoiceCapture) -> Void) {
        DispatchQueue.main.asyncAfter(deadline: .now() + seconds) { [weak self, weak page] in
            guard let self, let page, page === self.webView else { return }
            action(self)
        }
    }

    func userContentController(_ userContentController: WKUserContentController, didReceive message: WKScriptMessage) {
        guard let webView, let body = message.body as? [String], body.count == 2 else { return }
        let detail = body[1]
        switch body[0] {
        case "ready":
            isPageReady = true
            report("ready", "\(Int((ProcessInfo.processInfo.systemUptime - preparedAt) * 1000)) ms after the keyboard opened")
            if state == .starting { webView.evaluateJavaScript(Self.startScript) }
        case "loaded": report("loaded", detail)
        case "progress": report("progress", detail)
        case "note": report("note", detail)
        case "listening":
            guard state == .starting else { return }
            let milliseconds = tappedAt.map { Int((ProcessInfo.processInfo.systemUptime - $0) * 1000) } ?? 0
            report("listening", "\(milliseconds) ms after the tap, page: \(detail)")
            state = .listening(level: 0)
        case "level": if case .listening = state { state = .listening(level: Float(detail) ?? 0) }
        case "partial": onUnfinishedText?(detail)
        case "commit":
            report("text", detail)
            onSettledText?(detail)
        case "finished":
            if state != .idle { report("idle") }
            state = .idle
        case "failed": fail(detail)
        default: break
        }
    }

    func webView(_ webView: WKWebView, requestMediaCapturePermissionFor origin: WKSecurityOrigin, initiatedByFrame frame: WKFrameInfo,
                 type: WKMediaCaptureType, decisionHandler: @escaping (WKPermissionDecision) -> Void) {
        decisionHandler(type == .microphone ? .grant : .deny)
    }

    func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
        fail(error.localizedDescription)
    }

    func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) {
        fail(error.localizedDescription)
    }

    func webViewWebContentProcessDidTerminate(_ webView: WKWebView) {
        if state == .idle { close() } else { fail("iOS ended the page that listens") }
    }

    /// Keeps a file of what happened for the test script on the Mac, which cannot see inside a keyboard extension.
    private func report(_ step: String, _ detail: String = "") {
        #if targetEnvironment(simulator)
        guard let container = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: SharedDefaults.appGroupID) else { return }
        let file = container.appendingPathComponent("voice-capture.tsv")
        if !FileManager.default.fileExists(atPath: file.path) { try? Data().write(to: file) }
        guard let handle = try? FileHandle(forWritingTo: file) else { return }
        handle.seekToEndOfFile()
        handle.write(Data("\(step)\t\(detail.replacingOccurrences(of: "\n", with: " "))\n".utf8))
        try? handle.close()
        #endif
    }
}
