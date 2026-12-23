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
    private let suggestionBar = SuggestionBarView()
    private var spellChecker: SpellChecker?
    private let click = KeyClick()
    private var heightConstraint: NSLayoutConstraint?
    private var gestureTimer: Timer?

    override func viewDidLoad() {
        super.viewDidLoad()
        keyboardView.delegate = self
        keyboardView.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(keyboardView)
        view.addSubview(suggestionBar)
        suggestionBar.onChoose = { [weak self] suggestion in
            self?.send(.suggestionChosen(suggestion), at: ProcessInfo.processInfo.systemUptime)
        }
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
        if spellChecker?.dictionaryChoice != preferences.suggestionDictionary || spellChecker?.yevSpelling != preferences.yevSpelling {
            spellChecker = preferences.suggestionDictionary.flatMap { SpellChecker(dictionary: $0, yevSpelling: preferences.yevSpelling) }
            assert(spellChecker != nil || preferences.suggestionDictionary == nil, "the chosen dictionary did not open")
        }
        spellChecker?.forgetLatest()
        suggestionBar.show([])
        suggestionBar.isHidden = spellChecker == nil
        session = nil
        followField()
    }

    override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)
        gestureTimer?.invalidate()
        gestureTimer = nil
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
        guard var session else { return }
        var isDrag = false
        if case .dragged = event { isDrag = true }
        if isDrag, !session.followsFingerTravel { return }
        gestureTimer?.invalidate()
        gestureTimer = nil
        let wasMovingCaret = session.state.surface == .caretTrackpad
        // Reading the field takes long enough to hold up the touches of a moving finger.
        let context = isDrag ? session.knownContext : textDocumentProxy.documentContext
        let outcome = session.handle(event, at: time, context: context)
        self.session = session
        textDocumentProxy.apply(outcome.edits, in: context)
        if let feedback = outcome.feedback {
            click.play(feedback)
        }
        if let timerAfter = outcome.timerAfter {
            gestureTimer = Timer.scheduledTimer(withTimeInterval: timerAfter, repeats: false) { [weak self] _ in
                self?.send(.timerFired, at: ProcessInfo.processInfo.systemUptime)
            }
        }
        if outcome.switchesToNextKeyboard {
            advanceToNextInputMode()
        }
        showKeys()
        let isMovingCaret = session.state.surface == .caretTrackpad
        if !isMovingCaret, !outcome.edits.isEmpty || wasMovingCaret {
            showSuggestions(for: textDocumentProxy.documentContext)
        }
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
        if session?.state.surface != .caretTrackpad {
            showSuggestions(for: context)
        }
    }

    private func showKeys() {
        guard let preferences, let session, view.bounds.width > 0 else { return }
        let screen = view.window?.screen ?? UIScreen.main
        let isLandscape = screen.bounds.width > screen.bounds.height
        var metrics = isLandscape ? KeyMetrics.phoneLandscape : .phonePortrait
        if preferences.suggestionDictionary == nil {
            metrics = metrics.withoutSuggestions
        }
        suggestionBar.frame = CGRect(x: 0, y: 0, width: view.bounds.width, height: CGFloat(metrics.suggestionBandHeight))
        let request = LayoutRequest(
            width: Double(view.bounds.width),
            sideInset: Double(max(view.safeAreaInsets.left, view.safeAreaInsets.right)),
            scale: Double(screen.scale),
            metrics: metrics,
            settings: preferences.settings,
            state: session.state,
            showsNextKeyboardKey: needsInputModeSwitchKey)
        // A field that asks for a dark keyboard makes the keyboard's own traits dark too; only the screen's tell the system's.
        let palette: KeyboardPalette
        if screen.traitCollection.userInterfaceStyle == .dark {
            palette = .dark
        } else if traitCollection.userInterfaceStyle == .dark || textDocumentProxy.keyboardAppearance == .dark {
            palette = .darkOverLight
        } else {
            palette = .light
        }
        guard request != shownRequest || palette != shownPalette else { return }
        shownRequest = request
        shownPalette = palette
        let layout = KeyboardLayout(request)
        heightConstraint?.constant = CGFloat(layout.height)
        keyboardView.show(layout, palette: palette, cornerRadius: request.metrics.cornerRadius)
        suggestionBar.apply(palette)
        reportDrawnKeys()
    }

    private func showSuggestions(for context: DocumentContext) {
        spellChecker?.ask(SuggestionQuery(context)) { [weak self] suggestions in
            self?.suggestionBar.show(suggestions)
            self?.reportDrawnKeys()
        }
    }

    private func reportDrawnKeys() {
        guard let layout = keyboardView.layout else { return }
        let suggestionBoxes = suggestionBar.shownSlotFrames.map { suggestionBar.convert($0, to: keyboardView) }
        DrawnKeysReport.write(layout, suggestionBoxes: suggestionBoxes, in: keyboardView)
    }
}