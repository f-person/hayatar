import SwiftUI
import UIKit
import KeyboardKit
import SharedDefaults

/// The extension's own controller, with timestamps for the two moments a user waits for.
final class MeasuredKeyboardViewController: KeyboardViewController {
    let createdAt = CACurrentMediaTime()
    private(set) var loadedAt: CFTimeInterval?
    private(set) var appearedAt: CFTimeInterval?
    var onFirstAppearance: (() -> Void)?

    override func viewDidLoad() {
        super.viewDidLoad()
        loadedAt = CACurrentMediaTime()
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        guard appearedAt == nil else { return }
        appearedAt = CACurrentMediaTime()
        onFirstAppearance?()
    }
}

/// Shows a text view and, below it, the hayatar keyboard controller as a child. The keyboard writes into the
/// text view through KeyboardKit's text input proxy, so nothing depends on iOS presenting a keyboard.
final class HostViewController: UIViewController {
    let textView = UITextView()
    private let keyboardHeight: CGFloat = 320

    func attach(_ keyboard: KeyboardInputViewController) {
        addChild(keyboard)
        keyboard.view.frame = CGRect(x: 0, y: view.bounds.height - keyboardHeight, width: view.bounds.width, height: keyboardHeight)
        keyboard.view.autoresizingMask = [.flexibleWidth, .flexibleTopMargin]
        view.addSubview(keyboard.view)
        keyboard.didMove(toParent: self)
        keyboard.textInputProxy = TextInputProxy(input: textView)
    }

    func detach(_ keyboard: KeyboardInputViewController) {
        keyboard.willMove(toParent: nil)
        keyboard.view.removeFromSuperview()
        keyboard.removeFromParent()
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .systemBackground
        textView.font = .systemFont(ofSize: 17)
        textView.frame = view.bounds.inset(by: UIEdgeInsets(top: 60, left: 12, bottom: 0, right: 12))
        textView.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        textView.inputView = UIView()
        view.addSubview(textView)
    }

    private var benchmark: TypingBenchmark?

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        guard benchmark == nil else { return }
        let configuration = BenchmarkConfiguration(environment: ProcessInfo.processInfo.environment)
        configuration.writePreferences()
        let benchmark = TypingBenchmark(configuration: configuration, host: self)
        self.benchmark = benchmark
        DispatchQueue.main.asyncAfter(deadline: .now() + 1) { benchmark.start() }
    }
}

struct HostView: UIViewControllerRepresentable {
    func makeUIViewController(context: Context) -> HostViewController { HostViewController() }

    func updateUIViewController(_ host: HostViewController, context: Context) {}
}

@main
struct HarnessApp: App {
    var body: some Scene {
        WindowGroup {
            HostView().ignoresSafeArea()
        }
    }
}

struct BenchmarkConfiguration {
    enum Mode: String { case type, pick }

    let text: String
    let mode: Mode
    let keyInterval: TimeInterval
    let maximumSuggestionRank: Int
    let reshowCount: Int
    let holdSeconds: TimeInterval
    let dictionary: String
    let suggestionsEnabled: Bool
    let layout: String

    init(environment: [String: String]) {
        var text = environment["BENCH_TEXT"].flatMap { try? String(contentsOfFile: $0, encoding: .utf8) } ?? ""
        text = text.trimmingCharacters(in: .newlines)
        if let limit = environment["BENCH_MAX_CHARACTERS"].flatMap(Int.init), limit > 0 { text = String(text.prefix(limit)) }
        self.text = text
        mode = environment["BENCH_MODE"].flatMap(Mode.init) ?? .type
        keyInterval = (environment["BENCH_INTERVAL_MS"].flatMap(Double.init) ?? 150) / 1000
        maximumSuggestionRank = environment["BENCH_MAX_RANK"].flatMap(Int.init) ?? 6
        reshowCount = environment["BENCH_RESHOWS"].flatMap(Int.init) ?? 5
        holdSeconds = environment["BENCH_HOLD_SECONDS"].flatMap(Double.init) ?? 0
        dictionary = environment["BENCH_DICTIONARY"] ?? SpellCheckDictionary.armenianSpellCheckDictionary.rawValue
        suggestionsEnabled = environment["BENCH_SUGGESTIONS"] != "false"
        layout = environment["BENCH_LAYOUT"] ?? SLayout.phonetic.rawValue
    }

    func writePreferences() {
        let defaults = SharedDefaults(canAccessCloud: false)
        defaults.spellCheckDictionary.value = dictionary
        defaults.enableSuggestions.value = suggestionsEnabled
        defaults.layout.value = layout
    }
}
