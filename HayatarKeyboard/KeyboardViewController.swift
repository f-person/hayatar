import HayatarKeyboardCore
import SharedDefaults
import UIKit

final class KeyboardViewController: UIInputViewController, KeyboardViewDelegate {
    private lazy var localDefaults = SharedDefaults(canAccessCloud: false)
    private var startsCounted = 0
    private let startQueue = DispatchQueue(label: "dev.fperson.hayatar.start", qos: .userInitiated)
    private var preferences: KeyboardPreferences?
    private var session: TypingSession?
    private var sessionDocument: UUID?
    private var shownRequest: LayoutRequest?
    private var shownPalette: KeyboardPalette?
    private let keyboardView = KeyboardView()
    private let suggestionBar = SuggestionBarView()
    private var spellChecker: SpellChecker?
    private var nextLetterOdds: NextLetterOdds?
    private let click = KeyClick()
    private var heightConstraint: NSLayoutConstraint?
    private var gestureTimer: Timer?
    private lazy var emoji = EmojiPresenter(
        loadingOn: startQueue,
        send: { [weak self] event in self?.send(event, at: ProcessInfo.processInfo.systemUptime) },
        contentChanged: { [weak self] in
            self?.showKeys()
            self?.reportDrawnKeys()
        })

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

    /// The keys are drawn from the settings on this device at once; the settings kept in iCloud (asking for
    /// them takes a third of a second) and the dictionary follow from a background queue.
    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        startsCounted += 1
        let start = startsCounted
        apply(KeyboardPreferences(localDefaults))
        guard hasFullAccess else { return }
        startQueue.async { [weak self] in
            let synced = KeyboardPreferences(SharedDefaults(canAccessCloud: true))
            DispatchQueue.main.async {
                guard let self, start == self.startsCounted, synced != self.preferences else { return }
                self.apply(synced)
            }
        }
    }

    private func apply(_ preferences: KeyboardPreferences) {
        // Pictures outlive appearance changes, which come and go; a theme is changed for good.
        if preferences.theme != self.preferences?.theme {
            keyboardView.forgetPictures()
        }
        self.preferences = preferences
        click.playsHaptics = preferences.playsHaptics && hasFullAccess
        click.playsSounds = preferences.playsSounds && hasFullAccess
        let neededDictionary = preferences.showsSuggestions || preferences.wantsSwipeTyping ? preferences.dictionary : nil
        if spellChecker?.dictionaryChoice != neededDictionary || spellChecker?.yevSpelling != preferences.yevSpelling {
            spellChecker = nil
        }
        if !preferences.favorsLikelyLetters {
            nextLetterOdds = nil
        }
        spellChecker?.forgetLatest()
        show(.show(.suggestions([])))
        suggestionBar.isHidden = !preferences.showsSuggestions
        session = nil
        followField()
        loadDictionaryAndOdds(for: preferences, neededDictionary: neededDictionary)
    }

    private func loadDictionaryAndOdds(for preferences: KeyboardPreferences, neededDictionary: SpellCheckDictionary?) {
        let needsChecker = spellChecker == nil && neededDictionary != nil
        let needsOdds = nextLetterOdds == nil && preferences.favorsLikelyLetters
        guard needsChecker || needsOdds else { return }
        let start = startsCounted
        startQueue.async { [weak self] in
            let checker = needsChecker ? neededDictionary.flatMap { SpellChecker(dictionary: $0, yevSpelling: preferences.yevSpelling) } : nil
            assert(checker != nil || !needsChecker, "the chosen dictionary did not open")
            let odds = needsOdds
                ? Bundle(for: KeyboardViewController.self).url(forResource: "hy-letter-triples", withExtension: "tsv")
                    .flatMap { try? String(contentsOf: $0, encoding: .utf8) }.map(NextLetterOdds.init(triplesTable:))
                : nil
            DispatchQueue.main.async {
                guard let self, start == self.startsCounted, preferences == self.preferences else { return }
                if let checker {
                    self.spellChecker = checker
                    self.session?.configuration.isSwipeTypingEnabled = preferences.wantsSwipeTyping && checker.canReadSwipes
                    self.show(.suggest(SuggestionQuery(self.textDocumentProxy.documentContext)))
                }
                if let odds {
                    self.nextLetterOdds = odds
                    self.favorLikelyLetters()
                }
            }
        }
    }

    private static let bandHeightWithoutSuggestions = 6.0

    override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)
        gestureTimer?.invalidate()
        gestureTimer = nil
        keyboardView.endContact()
        emoji.discardViews()
    }

    override func didReceiveMemoryWarning() {
        super.didReceiveMemoryWarning()
        emoji.discardWhatIsNotShown()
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
        guard var session else { return }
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
            spellChecker?.read(request, over: layout.swipeKeys) { [weak self] answer in self?.receive(answer) }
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
            typing.isSwipeTypingEnabled = preferences.wantsSwipeTyping && spellChecker?.canReadSwipes == true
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
        guard let preferences, let session, view.bounds.width > 0 else { return }
        let screen = view.window?.screen ?? UIScreen.main
        let isLandscape = screen.bounds.width > screen.bounds.height
        var metrics = KeyMetrics.phone(isLandscape: isLandscape, keySize: preferences.keySize)
        let emojiSearchQuery = session.emojiSearchQuery
        let bandHeight = emojiSearchQuery != nil ? EmojiSearchBarView.Metrics.height
            : preferences.showsSuggestions ? preferences.suggestionBarHeight.points : Self.bandHeightWithoutSuggestions
        metrics = metrics.withBand(height: bandHeight)
        suggestionBar.frame = CGRect(x: 0, y: 0, width: view.bounds.width, height: CGFloat(metrics.suggestionBandHeight))
        let request = LayoutRequest(
            width: Double(view.bounds.width),
            sideInset: Double(max(view.safeAreaInsets.left, view.safeAreaInsets.right)),
            scale: Double(screen.scale),
            metrics: metrics,
            settings: preferences.settings,
            state: session.state,
            showsNextKeyboardKey: needsInputModeSwitchKey)
        let isDark = traitCollection.userInterfaceStyle == .dark || textDocumentProxy.keyboardAppearance == .dark
        let palette = KeyboardPalette(theme: preferences.theme, appearance: isDark ? .dark : .light)
        let showsEmojiPanel = request.state.surface == .emojiPanel
        suggestionBar.isHidden = !preferences.showsSuggestions || showsEmojiPanel || emojiSearchQuery != nil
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
        reportDrawnKeys()
    }

    private func favorLikelyLetters() {
        guard let nextLetterOdds, let session, let layout = keyboardView.layout else {
            keyboardView.tapBonuses = nil
            return
        }
        keyboardView.tapBonuses = layout.tapBonuses(favouring: nextLetterOdds.odds(after: session.knownContext.beforeCaret))
    }

    private func show(_ band: BandUpdate) {
        guard preferences?.showsSuggestions == true else { return }
        switch band {
        case .show(let content):
            spellChecker?.forgetLatest()
            suggestionBar.show(content)
            reportDrawnKeys()
        case .suggest(let query):
            spellChecker?.ask(query) { [weak self] suggestions in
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
        }
        DrawnKeysReport.write(keyboardView.isHidden ? [] : layout.keys, suggestionBoxes + emoji.drawnBoxes(in: view), in: view)
        #endif
    }
}