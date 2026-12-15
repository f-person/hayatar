import SwiftUI
import UIKit

final class ArmenianTextView: UITextView {
    // Asks iOS for the enabled keyboard whose language is Armenian, so the benchmark needs no globe-key navigation.
    override var textInputMode: UITextInputMode? {
        UITextInputMode.activeInputModes.first { $0.primaryLanguage?.hasPrefix("hy") == true } ?? super.textInputMode
    }

    override var textInputContextIdentifier: String? { "" }
}

/// Shows and hides the keyboard `BENCH_CYCLES` times (default: shows it once and leaves it up).
final class KeyboardCycler {
    private let textView: UITextView
    private let visibleSeconds: TimeInterval
    private let hiddenSeconds: TimeInterval
    private var remainingCycles: Int
    private var observer: NSObjectProtocol?

    init(textView: UITextView, environment: [String: String]) {
        self.textView = textView
        remainingCycles = environment["BENCH_CYCLES"].flatMap(Int.init) ?? 0
        visibleSeconds = environment["BENCH_VISIBLE_SECONDS"].flatMap(Double.init) ?? 4
        hiddenSeconds = environment["BENCH_HIDDEN_SECONDS"].flatMap(Double.init) ?? 2
        observer = NotificationCenter.default.addObserver(forName: UIResponder.keyboardDidShowNotification, object: nil, queue: .main) { notification in
            let frame = notification.userInfo?[UIResponder.keyboardFrameEndUserInfoKey] as? CGRect ?? .zero
            print("HOST,did_show,\(Date().timeIntervalSince1970),height=\(Int(frame.height))")
            fflush(stdout)
        }
    }

    func show() {
        print("HOST,request,\(Date().timeIntervalSince1970),language=\(textView.textInputMode?.primaryLanguage ?? "none")")
        fflush(stdout)
        textView.becomeFirstResponder()
        guard remainingCycles > 0 else { return }
        remainingCycles -= 1
        DispatchQueue.main.asyncAfter(deadline: .now() + visibleSeconds) {
            self.textView.resignFirstResponder()
            print("HOST,hide,\(Date().timeIntervalSince1970)")
            fflush(stdout)
            DispatchQueue.main.asyncAfter(deadline: .now() + self.hiddenSeconds) { self.show() }
        }
    }
}

struct Editor: UIViewRepresentable {
    final class Coordinator { var cycler: KeyboardCycler? }

    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeUIView(context: Context) -> ArmenianTextView {
        let textView = ArmenianTextView()
        textView.font = .systemFont(ofSize: 18)
        textView.accessibilityIdentifier = "editor"
        let cycler = KeyboardCycler(textView: textView, environment: ProcessInfo.processInfo.environment)
        context.coordinator.cycler = cycler
        DispatchQueue.main.asyncAfter(deadline: .now() + 1) { cycler.show() }
        return textView
    }

    func updateUIView(_ textView: ArmenianTextView, context: Context) {}
}

@main
struct BenchHostApp: App {
    var body: some Scene {
        WindowGroup {
            Editor().padding()
        }
    }
}
