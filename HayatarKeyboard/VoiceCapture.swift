import SharedDefaults
import UIKit
import WebKit

enum VoiceCaptureState: Equatable {
    case idle
    /// The page is reading the engine and the model and asking for the microphone.
    case starting
    /// `level` is the loudest sample of the last tenth of a second, 0 to 1; `unfinished` the words the engine may
    /// still change.
    case listening(level: Float, unfinished: String)
    case failed(reason: String)
}

/// Listens and recognises speech from inside the keyboard. iOS gives a keyboard extension no microphone of its
/// own; a web page the keyboard hosts may ask for one, and WebKit runs the page, the engine and the model with it,
/// in processes of its own.
final class VoiceCapture: NSObject, WKScriptMessageHandler, WKUIDelegate, WKNavigationDelegate {
    var onChange: ((VoiceCaptureState) -> Void)?
    /// Words the engine will not change any more, each with the space before it.
    var onText: ((String) -> Void)?
    private(set) var state = VoiceCaptureState.idle {
        didSet {
            guard state != oldValue else { return }
            onChange?(state)
        }
    }

    private var webView: WKWebView?
    private static let messageName = "voice"
    private static let language = "hy"
    private static let secondsToStart: TimeInterval = 30
    private static let secondsToFinish: TimeInterval = 5

    func start(in view: UIView) {
        guard webView == nil else { return }
        guard let store = VoiceFileStore.shared else {
            fail("Ձայնային մուտքը պահանջում է լիարժեք մուտք")
            return
        }
        guard store.missingFiles.isEmpty else {
            fail("Ձայնային մոդելը ներբեռնված չէ. բացեք Hayatar հավելվածը")
            return
        }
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
        self.webView = webView
        state = .starting
        report("starting")
        webView.load(URLRequest(url: VoiceFileServer.pageURL(language: Self.language, hearsTestRecording: files.hasTestRecording)))
        after(Self.secondsToStart, on: webView) { capture in
            if capture.state == .starting { capture.fail("the microphone did not start in \(Int(Self.secondsToStart)) s") }
        }
    }

    /// Lets the engine finish the sentence it is in, then goes idle.
    func finish() {
        guard let webView, case .listening = state else {
            stop()
            return
        }
        webView.evaluateJavaScript("stopListening()")
        after(Self.secondsToFinish, on: webView) { $0.stop() }
    }

    func stop() {
        closePage()
        if state != .idle { report("idle") }
        state = .idle
    }

    private func fail(_ reason: String) {
        closePage()
        report("failed", reason)
        state = .failed(reason: reason)
    }

    private func closePage() {
        webView?.configuration.userContentController.removeScriptMessageHandler(forName: Self.messageName)
        webView?.removeFromSuperview()
        webView = nil
    }

    private func after(_ seconds: TimeInterval, on page: WKWebView, _ action: @escaping (VoiceCapture) -> Void) {
        DispatchQueue.main.asyncAfter(deadline: .now() + seconds) { [weak self, weak page] in
            guard let self, let page, page === self.webView else { return }
            action(self)
        }
    }

    func userContentController(_ userContentController: WKUserContentController, didReceive message: WKScriptMessage) {
        guard webView != nil, let body = message.body as? [String], body.count == 2 else { return }
        let detail = body[1]
        var level: Float = 0, unfinished = ""
        if case .listening(let knownLevel, let knownUnfinished) = state {
            (level, unfinished) = (knownLevel, knownUnfinished)
        }
        switch body[0] {
        case "loaded": report("loaded", detail)
        case "listening":
            report("listening")
            state = .listening(level: 0, unfinished: "")
        case "level": state = .listening(level: Float(detail) ?? 0, unfinished: unfinished)
        case "partial": state = .listening(level: level, unfinished: detail)
        case "commit":
            report("text", detail)
            state = .listening(level: level, unfinished: "")
            onText?(detail)
        case "finished": stop()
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
        fail("iOS ended the page that listens")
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
