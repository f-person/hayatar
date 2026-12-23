import HayatarKeyboardCore
import SharedDefaults
import UIKit

final class KeyboardViewController: UIInputViewController, KeyboardViewDelegate {
    private lazy var defaults = SharedDefaults(canAccessCloud: hasFullAccess)
    private var preferences: KeyboardPreferences?
    private var session: TypingSession?
    private var sessionDocument: UUID?
    private var shownRequest: LayoutRequest?
    private var shownPalette: KeyboardPalette?
    private let keyboardView = KeyboardView()
    private let click = KeyClick()
    private var heightConstraint: NSLayoutConstraint?
    private var repeatTimer: Timer?

    override func viewDidLoad() {
        super.viewDidLoad()
        keyboardView.delegate = self
        keyboardView.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(keyboardView)
        let height = view.heightAnchor.constraint(equalToConstant: 0)
        height.priority = .required - 1
        heightConstraint = height
        NSLayoutConstraint.activate([
            keyboardView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            keyboardView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            keyboardView.topAnchor.constraint(equalTo: view.topAnchor),
            keyboardView.bottomAnchor.constraint(equalTo: view.bottomAnchor),
            height,
        ])
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        let preferences = KeyboardPreferences(defaults)
        self.preferences = preferences
        click.playsHaptics = preferences.playsHaptics && hasFullAccess
        click.playsSounds = preferences.playsSounds && hasFullAccess
        session = nil
        followField()
    }

    override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)
        repeatTimer?.invalidate()
        repeatTimer = nil
        keyboardView.endContact()
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        showKeys()
    }

    override func traitCollectionDidChange(_ previousTraitCollection: UITraitCollection?) {
        super.traitCollectionDidChange(previousTraitCollection)
        showKeys()
    }

    override func textDidChange(_ textInput: UITextInput?) {
        super.textDidChange(textInput)
        followField()
    }

    override func selectionDidChange(_ textInput: UITextInput?) {
        super.selectionDidChange(textInput)
        followField()
    }

    func keyboardView(_ view: KeyboardView, send event: KeyEvent, at time: TimeInterval) {
        send(event, at: time)
    }

    private func send(_ event: KeyEvent, at time: TimeInterval) {
        repeatTimer?.invalidate()
        repeatTimer = nil
        guard var session else { return }
        let outcome = session.handle(event, at: time, context: textDocumentProxy.documentContext)
        self.session = session
        textDocumentProxy.apply(outcome.edits)
        if let feedback = outcome.feedback {
            click.play(feedback)
        }
        if let repeatAfter = outcome.repeatAfter {
            repeatTimer = Timer.scheduledTimer(withTimeInterval: repeatAfter, repeats: false) { [weak self] _ in
                self?.send(.repeatTimerFired, at: ProcessInfo.processInfo.systemUptime)
            }
        }
        if outcome.switchesToNextKeyboard {
            advanceToNextInputMode()
        }
        showKeys()
    }

    private func followField() {
        guard let preferences else { return }
        let field = textDocumentProxy.fieldTraits
        let context = textDocumentProxy.documentContext
        let document = textDocumentProxy.documentIdentifier
        if session?.field == field, sessionDocument == document {
            session?.contextChanged(context)
        } else {
            sessionDocument = document
            session = TypingSession(configuration: preferences.typing, field: field, context: context)
        }
        showKeys()
    }

    private func showKeys() {
        guard let preferences, let session, view.bounds.width > 0 else { return }
        let screen = view.window?.screen ?? UIScreen.main
        let isLandscape = screen.bounds.width > screen.bounds.height
        let request = LayoutRequest(
            width: Double(view.bounds.width),
            sideInset: Double(max(view.safeAreaInsets.left, view.safeAreaInsets.right)),
            scale: Double(screen.scale),
            metrics: isLandscape ? .phoneLandscape : .phonePortrait,
            settings: preferences.settings,
            state: session.state,
            showsNextKeyboardKey: needsInputModeSwitchKey)
        let palette: KeyboardPalette
        if traitCollection.userInterfaceStyle == .dark {
            palette = .dark
        } else {
            palette = textDocumentProxy.keyboardAppearance == .dark ? .darkOverLight : .light
        }
        guard request != shownRequest || palette != shownPalette else { return }
        shownRequest = request
        shownPalette = palette
        let layout = KeyboardLayout(request)
        heightConstraint?.constant = CGFloat(layout.height)
        keyboardView.show(layout, palette: palette, cornerRadius: request.metrics.cornerRadius)
        DrawnKeysReport.write(layout, in: keyboardView)
    }
}
