import HayatarKeyboardCore
import SharedDefaults
import UIKit

final class KeyboardViewController: UIInputViewController, KeyboardViewDelegate {
    private let resources = KeyboardResources.shared
    private lazy var localDefaults = SharedDefaults(canAccessCloud: false)
    private var startsCounted = 0
    private static let syncedSettingsQueue = DispatchQueue(label: "dev.fperson.hayatar.syncedSettings", qos: .userInitiated)
    private var preferences: KeyboardPreferences?
    private var session: TypingSession?
    private var sessionDocument: UUID?
    private var shownRequest: LayoutRequest?
    private var shownPalette: KeyboardPalette?
    private let keyboardView = KeyboardView(artwork: KeyboardResources.shared.artwork)
    private let suggestionBar = SuggestionBarView()
    private let voiceBar = VoiceBarView()
    private let voiceCapture = VoiceCapture()
    private var dictation = DictationWriter()
    private let click = KeyClick()
    private var heightConstraint: NSLayoutConstraint?
    private var gestureTimer: Timer?
    private lazy var emoji = EmojiPresenter(
        loadingOn: resources.loadingQueue,
        send: { [weak self] event in self?.send(event, at: ProcessInfo.processInfo.systemUptime) },
        contentChanged: { [weak self] in
            self?.showKeys()
            self?.reportDrawnKeys()
        })

    /// UIKit never frees the `UIInputView` it would make for the root, nor what that view holds; a plain view goes
    /// with its controller.
    override func loadView() {
        view = UIView()
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        keyboardView.delegate = self
        suggestionBar.onChoose = { [weak self] suggestion in
            self?.send(.suggestionChosen(suggestion), at: ProcessInfo.processInfo.systemUptime)
        }
        suggestionBar.trailingReserve = VoiceBarView.keyWidth
        voiceBar.onToggle = { [weak self] in self?.toggleListening() }
        voiceCapture.onSettledText = { [weak self] text in self?.write { $0.settle(text, after: $1) } }
        voiceCapture.onUnfinishedText = { [weak self] text in self?.write { $0.show(unfinished: text, after: $1) } }
        voiceCapture.onChange = { [weak self] state in
            self?.voiceBar.show(state)
            self?.suggestionBar.alpha = state == .idle ? 1 : 0
        }
        let height = view.heightAnchor.constraint(equalToConstant: 0)
        height.priority = .required - 1
        heightConstraint = height
    }

    deinit {
        guard isViewLoaded else { return }
        // An app ended under its keyboard takes the controller away with no word that the keyboard disappeared.
        if areViewsAttached {
            KeyboardHealthLog.shared.keyboardClosed()
        }
        detachViews()
    }

    private var areViewsAttached: Bool { keyboardView.superview != nil }

    private func attachViews() {
        guard !areViewsAttached else { return }
        heightConstraint?.isActive = true
        view.addSubview(keyboardView)
        view.addSubview(suggestionBar)
        view.addSubview(voiceBar)
        NSLayoutConstraint.activate([
            keyboardView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            keyboardView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            keyboardView.topAnchor.constraint(equalTo: view.topAnchor),
            keyboardView.bottomAnchor.constraint(equalTo: view.bottomAnchor),
        ])
    }

    /// A closed keyboard holds no views: iOS may keep its controller a while, and what stayed in the root cost
    /// 1.5 MB an opening.
    private func detachViews() {
        view.subviews.forEach { $0.removeFromSuperview() }
        heightConstraint?.isActive = false
    }

    /// The keys are drawn from the settings on this device at once; the settings kept in iCloud (asking for
    /// them takes a third of a second) follow from a queue of their own, so the dictionary never waits behind them.
    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        startsCounted += 1
        let start = startsCounted
        attachViews()
        apply(KeyboardPreferences(localDefaults))
        guard hasFullAccess else { return }
        Self.syncedSettingsQueue.async { [weak self] in
            let synced = KeyboardPreferences(SharedDefaults(canAccessCloud: true))
            DispatchQueue.main.async {
                guard let self, self.areViewsAttached, start == self.startsCounted, synced != self.preferences else { return }
                self.apply(synced)
            }
        }
    }

    private func apply(_ preferences: KeyboardPreferences) {
        self.preferences = preferences
        click.playsHaptics = preferences.playsHaptics && hasFullAccess
        click.playsSounds = preferences.playsSounds && hasFullAccess
        resources.artwork.keepPictures(of: preferences.theme)
        resources.keep(preferences.resourceNeeds) { [weak self] in self?.resourcesLoaded(for: preferences) }
        resources.spellChecker?.forgetLatest()
        show(.show(.suggestions([])))
        suggestionBar.isHidden = !preferences.showsSuggestions
        session = nil
        followField()
    }

    private func resourcesLoaded(for preferences: KeyboardPreferences) {
        guard preferences == self.preferences else { return }
        session?.configuration.isSwipeTypingEnabled = canReadSwipes(preferences)
        show(.suggest(SuggestionQuery(textDocumentProxy.documentContext)))
        favorLikelyLetters()
    }

    private func canReadSwipes(_ preferences: KeyboardPreferences) -> Bool {
        preferences.wantsSwipeTyping && resources.spellChecker?.canReadSwipes == true
    }

    override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)
        gestureTimer?.invalidate()
        gestureTimer = nil
        keyboardView.endContact()
        voiceCapture.close()
    }

    override func viewDidDisappear(_ animated: Bool) {
        super.viewDidDisappear(animated)
        KeyboardHealthLog.shared.keyboardClosed()
        emoji.discardViews()
        detachViews()
        KeyboardProcessRenewal.keyboardClosed()
    }

    override func didReceiveMemoryWarning() {
        super.didReceiveMemoryWarning()
        KeyboardHealthLog.shared.memoryWarned()
        emoji.discardWhatIsNotShown()
        resources.artwork.forgetPictures()
        if voiceCapture.state == .idle { voiceCapture.close() }
    }

    /// iOS holds back a touch that starts beside the screen's left or right edge until it knows the touch is not
    /// one of its own edge swipes, so the keys of the first and last column answered late: their popup and their
    /// held alternatives came well after the other keys'. The keyboard asks to have those touches first, and tells
    /// the edge recognisers of its window to stop holding them.
    override var preferredScreenEdgesDeferringSystemGestures: UIRectEdge { .all }

    private func takeTouchesAtTheScreenEdgesAtOnce() {
        setNeedsUpdateOfScreenEdgesDeferringSystemGestures()
        var holder: UIView? = view
        while let current = holder {
            current.gestureRecognizers?.forEach { $0.delaysTouchesBegan = false }
            holder = current.superview
        }
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        attachViews()
        KeyboardHealthLog.shared.keyboardOpened(hasFullAccess: hasFullAccess)
        KeyboardProcessRenewal.keyboardOpened()
        voiceCapture.prepare(in: view)
        takeTouchesAtTheScreenEdgesAtOnce()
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
        // Reading the field takes long enough to hold up the touches of a moving finger.
        let context = isDrag ? session.knownContext : textDocumentProxy.documentContext
        let outcome = session.handle(event, at: time, context: context)
        self.session = session
        if let timerAfter = outcome.timerAfter {
            gestureTimer = Timer.scheduledTimer(withTimeInterval: timerAfter, repeats: false) { [weak self] _ in
                self?.send(.timerFired, at: ProcessInfo.processInfo.systemUptime)
            }
        }
        carryOut(outcome, in: context)
        if !isDrag {
            favorLikelyLetters()
        }
    }

    private func receive(_ answer: SwipeAnswer) {
        guard areViewsAttached, var session else { return }
        let context = textDocumentProxy.documentContext
        let outcome = session.receive(answer, context: context)
        self.session = session
        carryOut(outcome, in: context)
    }

    private func carryOut(_ outcome: KeyOutcome, in context: DocumentContext) {
        textDocumentProxy.apply(outcome.edits, in: context)
        if let feedback = outcome.feedback {
            click.play(feedback)
        }
        if outcome.switchesToNextKeyboard {
            advanceToNextInputMode()
        }
        let isAnswerUsed = outcome.swipeRequest?.purpose == .word || preferences?.showsSuggestions == true
        if let request = outcome.swipeRequest, isAnswerUsed, let layout = keyboardView.layout {
            resources.spellChecker?.read(request, over: layout.swipeKeys) { [weak self] answer in self?.receive(answer) }
        }
        showKeys()
        if let band = outcome.band {
            show(band)
        }
    }

    private func followField() {
        guard let preferences else { return }
        let field = textDocumentProxy.fieldTraits
        let context = textDocumentProxy.documentContext
        let document = textDocumentProxy.documentIdentifierIfKnown
        let band: BandUpdate?
        if session?.field == field, sessionDocument == document {
            band = session?.contextChanged(context)
        } else {
            var typing = preferences.typing
            typing.isSwipeTypingEnabled = canReadSwipes(preferences)
            sessionDocument = document
            session = TypingSession(configuration: typing, field: field, context: context)
            band = .suggest(SuggestionQuery(context))
        }
        showKeys()
        favorLikelyLetters()
        if let band {
            show(band)
        }
    }

    private func showKeys() {
        guard areViewsAttached, let preferences, let session, view.bounds.width > 0 else { return }
        let screen = view.window?.screen ?? UIScreen.main
        let isLandscape = screen.bounds.width > screen.bounds.height
        let emojiSearchQuery = session.emojiSearchQuery
        var request = preferences.layoutRequest(
            keyboardWidth: Double(view.bounds.width),
            safeAreaSideInset: Double(max(view.safeAreaInsets.left, view.safeAreaInsets.right)),
            screen: DeviceScreen(width: Double(screen.bounds.width), height: Double(screen.bounds.height)), scale: Double(screen.scale),
            onPad: traitCollection.userInterfaceIdiom == .pad, state: session.state, showsNextKeyboardKey: needsInputModeSwitchKey)
        if emojiSearchQuery != nil {
            request.metrics = request.metrics.withBand(height: EmojiSearchBarView.Metrics.height)
        }
        suggestionBar.frame = CGRect(x: 0, y: 0, width: view.bounds.width, height: CGFloat(request.metrics.suggestionBandHeight))
        let isDark = traitCollection.userInterfaceStyle == .dark || textDocumentProxy.keyboardAppearance == .dark
        let palette = KeyboardPalette(theme: preferences.theme, appearance: isDark ? .dark : .light)
        let showsEmojiPanel = request.state.surface == .emojiPanel
        suggestionBar.isHidden = !preferences.showsSuggestions || showsEmojiPanel || emojiSearchQuery != nil
        voiceBar.frame = suggestionBar.frame
        voiceBar.isHidden = suggestionBar.isHidden
        keyboardView.isHidden = showsEmojiPanel
        emoji.show(panelQuery: session.emojiPanelQuery, searchQuery: emojiSearchQuery, band: suggestionBar.frame, palette: palette, in: view)
        guard request != shownRequest || palette != shownPalette else {
            if showsEmojiPanel || emojiSearchQuery != nil { reportDrawnKeys() }
            return
        }
        shownRequest = request
        shownPalette = palette
        let layout = KeyboardLayout(request)
        // iOS's own panel is taller than its keys as well; lying down, the panel keeps to the keys' height.
        let showsTallPanel = showsEmojiPanel && !isLandscape
        heightConstraint?.constant = CGFloat(showsTallPanel ? max(layout.height, EmojiPanelView.Metrics.heightInPortrait) : layout.height)
        keyboardView.show(layout, palette: palette, cornerRadius: request.metrics.cornerRadius)
        suggestionBar.apply(palette)
        voiceBar.apply(palette)
        reportDrawnKeys()
    }

    private func toggleListening() {
        if voiceCapture.state == .idle {
            dictation = DictationWriter()
            voiceCapture.start(in: view)
        } else {
            voiceCapture.finish()
        }
    }

    private func write(_ heard: (inout DictationWriter, String) -> TextEdit) {
        let edit = heard(&dictation, textDocumentProxy.documentContextBeforeInput ?? "")
        for _ in 0..<edit.deletions { textDocumentProxy.deleteBackward() }
        if !edit.insertion.isEmpty { textDocumentProxy.insertText(edit.insertion) }
    }

    private func favorLikelyLetters() {
        guard let nextLetterOdds = resources.nextLetterOdds, let session, let layout = keyboardView.layout else {
            keyboardView.tapBonuses = nil
            return
        }
        keyboardView.tapBonuses = layout.tapBonuses(favouring: nextLetterOdds.odds(after: session.knownContext.beforeCaret))
    }

    private func show(_ band: BandUpdate) {
        guard areViewsAttached, preferences?.showsSuggestions == true else { return }
        switch band {
        case .show(let content):
            resources.spellChecker?.forgetLatest()
            suggestionBar.show(content)
            reportDrawnKeys()
        case .suggest(let query):
            resources.spellChecker?.ask(query) { [weak self] suggestions in
                self?.suggestionBar.show(.suggestions(suggestions))
                self?.reportDrawnKeys()
            }
        }
    }

    private func reportDrawnKeys() {
        #if targetEnvironment(simulator)
        guard let layout = keyboardView.layout else { return }
        let suggestionBoxes: [DrawnKeysReport.NamedBox] = suggestionBar.isHidden ? [] : suggestionBar.shownSlotFrames.enumerated().map {
            ("suggestion\($0.offset + 1)", suggestionBar.convert($0.element, to: view))
        } + (voiceBar.isHidden ? [] : [("microphone", voiceBar.convert(voiceBar.keyFrame, to: view))])
        DrawnKeysReport.write(keyboardView.isHidden ? [] : layout.keys, suggestionBoxes + emoji.drawnBoxes(in: view), in: view)
        #endif
    }
}