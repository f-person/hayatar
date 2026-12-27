public enum KeyEvent: Hashable, Sendable {
    case pressed(KeyRole, at: FingerPoint)
    /// A finger that is already down slid onto the key: nothing acts until it lifts.
    case slidOnto(KeyRole)
    case released(KeyRole)
    /// The finger lifted where there is no key; only a slide ends this way with something written.
    case liftedOffTheKeys
    /// The finger left the key it pressed without choosing anything.
    case cancelled
    /// One of the pressed key's held alternatives was chosen; its release may still follow.
    case alternativeChosen(String)
    /// A suggestion was tapped: it replaces the word it was made for and a space follows.
    case suggestionChosen(Suggestion)
    /// The finger that is down moved; sent only while `followsFingerTravel`.
    case dragged(to: FingerPoint)
    /// Another finger came down while the first moves the caret: from where the caret is, its travel selects.
    case anotherFingerPressed
    /// The time asked for by the last outcome's `timerAfter` has passed with no other event.
    case timerFired
    /// An emoji was tapped in the panel or among the search's results: it is written into the field's text.
    case emojiChosen(String)
    /// The panel's search field was tapped: the keys return and type the search's query.
    case emojiSearchOpened
    /// The panel's key for the letters was tapped.
    case emojiPanelClosed
    /// The emoji search's field changed its query or its selection itself: a touch moved the caret or selected, its
    /// clear button or its edit menu changed the text.
    case emojiSearchQueryEdited(DocumentContext)
}

public enum KeyFeedback: Hashable, Sendable {
    case input
    case delete
    case modifier
}

public struct KeyOutcome: Hashable, Sendable {
    public var edits: [Edit] = []
    /// Seconds until `.timerFired` is due; any event sent before then calls it off.
    public var timerAfter: Double?
    public var feedback: KeyFeedback?
    public var switchesToNextKeyboard = false
    /// A path to have read as a word; the answer comes back through `receive`.
    public var swipeRequest: SwipeRequest?
    /// What the band is to show from now on; nil leaves it as it is.
    public var band: BandUpdate?
}

public struct TypingConfiguration: Hashable, Sendable {
    public var isAutocapitalizationEnabled: Bool
    public var sentenceEnd: String
    /// Takes a shell that answers `swipeRequest`; when off, a finger that leaves its key slips onto the next.
    public var isSwipeTypingEnabled: Bool

    public init(isAutocapitalizationEnabled: Bool = true, sentenceEnd: String = "։ ", isSwipeTypingEnabled: Bool = false) {
        self.isAutocapitalizationEnabled = isAutocapitalizationEnabled
        self.sentenceEnd = sentenceEnd
        self.isSwipeTypingEnabled = isSwipeTypingEnabled
    }
}

public enum TypingTiming {
    public static let capsLockDoubleTapInterval = 0.35
    public static let sentenceEndDoubleTapInterval = 0.7
    public static let deleteRepeatDelay = 0.5
    public static let deleteRepeatInterval = 0.1
    public static let characterRepeatsBeforeWords = 20
    public static let wordRepeatInterval = 0.3
    public static let heldAlternativesDelay = 0.4
    /// With this delay the space bar looks pressed as long as on iOS 27.2 before the keys blank: 0.39 s in recordings of both.
    public static let caretModeHoldDelay = 0.38
    /// How long the keys stay blank after a finger that never moved lifts.
    public static let caretModeStayAfterStillLift = 0.5
    /// The labels fade out and back in over this long on Core Animation's default curve, the best fit of the recorded fades.
    public static let caretModeFadeDuration = 0.25
}

public struct TypingSession: Sendable {
    public private(set) var page: KeyboardPage
    public private(set) var shift: ShiftState
    public private(set) var field: FieldTraits
    public var configuration: TypingConfiguration

    /// The one thing in progress that a later event may continue.
    private enum Gesture: Hashable {
        /// `path` is the finger's way since it went down, while that may still become a slide.
        case characterDown(String, path: SwipePath?)
        /// The finger left the letters before its path became a slide; lifting here types nothing.
        case offTheLetters(SwipePath)
        case swiping(SwipePath, lastAsked: SwipeRequest.ID)
        case shiftTapped(at: Double)
        case spaceTyped(at: Double)
        case spaceDown(since: Double, lastSpaceAt: Double?, pressedAt: FingerPoint, finger: FingerPoint)
        case movingCaret(CaretDrag, selecting: CaretSelection?)
        /// The finger lifted without having moved; the keys stay blank a moment longer.
        case caretModeStaying
        case deleteRepeating(count: Int)
        case emojiKeyDown
    }

    private enum EmojiUse: Hashable {
        /// `query` is what the search was left with when the panel was last reached from it.
        case panel(query: DocumentContext)
        /// The keys type the search's query, which `knownContext` then holds; `document` is the field's text meanwhile
        /// and `documentShift` the shift it had.
        case search(document: DocumentContext, documentShift: ShiftState)
    }

    private var emojiUse: EmojiUse?

    private var gesture: Gesture?
    private var swipeRequests = SwipeRequestCounter()
    /// The slide whose word is still being read, and the text it is to be written into.
    private var awaitedSwipe: (request: SwipeRequest.ID, context: DocumentContext)?
    /// What the keyboard's last edit left in the field for the next one to treat differently; any other edit ends it.
    private enum EditAftermath: Hashable {
        case slide(SwipeAftermath)
        /// A selection the caret's travel made: the field holds it as marked text.
        case markedSelection
    }

    private var editAftermath: EditAftermath?
    /// The text as last read or as the session's own edits left it: enough for an event that arrives many times a second.
    public private(set) var knownContext: DocumentContext

    public init(configuration: TypingConfiguration = TypingConfiguration(), field: FieldTraits, context: DocumentContext) {
        self.configuration = configuration
        self.field = field
        knownContext = context
        page = field.keyboardKind == .numbersAndPunctuation ? .numbers : .letters
        shift = .off
        shift = automaticShift(for: context)
    }

    public var state: KeyboardState {
        let typedField = typedField
        return KeyboardState(
            page: page, shift: shift, keyboardKind: typedField.keyboardKind, returnKey: typedField.returnKey,
            isReturnEnabled: !(typedField.enablesReturnKeyAutomatically && knownContext.isEmpty), surface: surface)
    }

    /// The query of the emoji search while the keys type it, with its caret.
    public var emojiSearchQuery: DocumentContext? {
        if case .search = emojiUse { return knownContext }
        return nil
    }

    /// While the panel shows: the query its search field holds, which a tap on the field goes on with.
    public var emojiPanelQuery: DocumentContext? {
        if case .panel(let query) = emojiUse { return query }
        return nil
    }

    /// The field the keys type into: the document's, or the emoji search's own.
    private var typedField: FieldTraits {
        if case .search = emojiUse { return Self.emojiSearchField }
        return field
    }

    private static let emojiSearchField = FieldTraits(autocapitalization: .none, returnKey: .done)

    private var surface: KeyboardSurface {
        if case .panel = emojiUse { return .emojiPanel }
        switch gesture {
        case .movingCaret, .caretModeStaying: return .caretTrackpad
        case .swiping: return .swipe
        default: return .keys
        }
    }

    /// Whether `.dragged` means anything now: the shell reads the field for every event it sends.
    public var followsFingerTravel: Bool {
        switch gesture {
        case .spaceDown, .movingCaret, .swiping, .offTheLetters, .characterDown(_, path: .some): return true
        default: return false
        }
    }

    /// For a change the keyboard did not make: the caret moved, the app replaced the text.
    @discardableResult
    public mutating func contextChanged(_ context: DocumentContext) -> BandUpdate? {
        if case .search(_, let documentShift) = emojiUse {
            emojiUse = .search(document: context, documentShift: documentShift)
            return nil
        }
        guard context != knownContext else { return nil }
        awaitedSwipe = nil
        let keepsItsMarkedSelection = editAftermath == .markedSelection && context.holdsTheSameSelection(as: knownContext)
        adopt(context)
        if standingAftermath(before: context) == nil, !keepsItsMarkedSelection {
            editAftermath = nil
        }
        return surface == .keys ? bandCatchingUp(with: context) : nil
    }

    /// The dictionary's suggestions for the word before the caret, unless the band still holds a slid word's alternatives.
    private func bandCatchingUp(with context: DocumentContext) -> BandUpdate? {
        standingAftermath(before: context) == nil ? .suggest(SuggestionQuery(context)) : nil
    }

    /// `context` is the field's text. While the keys type the emoji search it is used only for a chosen emoji.
    public mutating func handle(_ event: KeyEvent, at time: Double, context: DocumentContext) -> KeyOutcome {
        guard case .search(let document, let documentShift) = emojiUse else { return handleTyping(event, at: time, context: context) }
        var outcome = KeyOutcome()
        switch event {
        case .emojiChosen(let emoji):
            outcome.edits = [.insert(emoji)]
            outcome.feedback = .input
            emojiUse = .search(document: context.applying(outcome.edits), documentShift: documentShift)
        case .released(.returnKey), .emojiPanelClosed:
            endEmojiSearch(leaving: nil)
            outcome.band = bandCatchingUp(with: document)
        case .emojiSearchQueryEdited(let query):
            adopt(query)
        default:
            outcome = handleTyping(event, at: time, context: knownContext)
            outcome.edits = []
            outcome.band = nil
        }
        return outcome
    }

    private mutating func endEmojiSearch(leaving use: EmojiUse?) {
        guard case .search(let document, let documentShift) = emojiUse else { return }
        emojiUse = use
        gesture = nil
        page = .letters
        shift = documentShift
        adopt(document)
    }

    private mutating func handleTyping(_ event: KeyEvent, at time: Double, context: DocumentContext) -> KeyOutcome {
        let surfaceBefore = surface
        var outcome = respond(to: event, at: time, context: context)
        // While the finger moves the caret no word is looked up; the band catches up when the keys return.
        if surface == .caretTrackpad {
            outcome.band = nil
        } else if surfaceBefore == .caretTrackpad {
            outcome.band = bandCatchingUp(with: outcome.edits.isEmpty ? context : knownContext)
        }
        return outcome
    }

    private mutating func respond(to event: KeyEvent, at time: Double, context: DocumentContext) -> KeyOutcome {
        var outcome = KeyOutcome()
        var context = context
        let continuedGesture = gesture
        if case .movingCaret(let drag, let selection) = continuedGesture {
            moveCaret(drag, selecting: selection, on: event, at: time, in: &context, &outcome)
            return outcome
        }
        if case .swiping(let path, let lastAsked) = continuedGesture {
            swipe(path, lastAsked: lastAsked, on: event, at: time, in: context, &outcome)
            return outcome
        }
        if case .pressed(_, let finger) = event, continuedGesture == .caretModeStaying {
            // Measured on iOS: a finger that comes down while the keys are still blank moves the caret at once and types nothing.
            startMovingCaret(from: finger, at: time, in: &context, &outcome)
            return outcome
        }
        gesture = nil
        if case .pressed = event, case .characterDown(let character, _) = continuedGesture {
            type(character, in: &context, &outcome)
        }
        if case .released(let role) = event, case .characterDown(let character, _) = continuedGesture, role != .character(character) {
            gesture = continuedGesture
        }

        switch event {
        case .pressed(.character(let character), let finger):
            let canSwipe = configuration.isSwipeTypingEnabled && emojiSearchQuery == nil
                && SwipeKey.letter(spelledBy: character, on: page) != nil
            gesture = .characterDown(character, path: canSwipe ? SwipePath(from: finger, at: time) : nil)
            outcome.feedback = .input
        case .slidOnto(let role):
            let path = pathThatMayBecomeASwipe(continuedGesture)
            if case .character(let character) = role {
                gesture = .characterDown(character, path: path)
            } else {
                gesture = path.map(Gesture.offTheLetters)
            }
        case .released(.character(let character)):
            guard case .characterDown(character, _) = continuedGesture else { break }
            type(character, in: &context, &outcome)
        case .alternativeChosen(let text):
            guard case .characterDown = continuedGesture else { break }
            insertTyped(text, in: &context, &outcome)
        case .suggestionChosen(let suggestion):
            guard context.selected.isEmpty, context.wordBeforeCaret == suggestion.replacing else { break }
            let written = suggestion.text + " "
            let replacesTheSwipedWord = standingAftermath(before: context) == .word(suggestion.replacing)
            apply(
                [.deleteBackward(suggestion.replacing.count), .insert(written)], to: &context, &outcome,
                leaving: replacesTheSwipedWord ? .slide(.chosenAlternative(written)) : nil)
            outcome.feedback = .input
        case .pressed(.shift, _):
            if case .shiftTapped(let last) = continuedGesture, time - last <= TypingTiming.capsLockDoubleTapInterval {
                shift = .locked
            } else {
                shift = shift == .off ? .once : .off
                gesture = .shiftTapped(at: time)
            }
            outcome.feedback = .modifier
        case .released(.shift):
            if case .shiftTapped = continuedGesture { gesture = continuedGesture }
        case .pressed(.pageSwitch(let target), _):
            page = target
            outcome.feedback = .modifier
        case .pressed(.delete, _):
            if holdsSelectionAsMarkedText(in: context) {
                let takesTheSpaceBefore = context.isSelectionAWordBetweenSpaces
                apply([.deleteMarkedSelection] + (takesTheSpaceBefore ? [.deleteBackward(1)] : []), to: &context, &outcome)
            } else {
                // Measured on iOS: the first delete after a slide takes the whole word it wrote.
                apply([.deleteBackward(standingAftermath(before: context)?.lengthOfFirstDelete ?? 1)], to: &context, &outcome)
            }
            outcome.timerAfter = TypingTiming.deleteRepeatDelay
            outcome.feedback = .delete
            gesture = .deleteRepeating(count: 0)
        case .timerFired:
            switch continuedGesture {
            case .deleteRepeating(let count):
                if count < TypingTiming.characterRepeatsBeforeWords {
                    apply([.deleteBackward(1)], to: &context, &outcome)
                    outcome.timerAfter = TypingTiming.deleteRepeatInterval
                } else {
                    apply([.deleteBackward(max(1, context.lengthOfDeletableWordBeforeCaret))], to: &context, &outcome)
                    outcome.timerAfter = TypingTiming.wordRepeatInterval
                }
                outcome.feedback = .delete
                gesture = .deleteRepeating(count: count + 1)
            case .spaceDown(_, _, let pressedAt, let finger):
                if finger.distance(from: pressedAt) <= CaretModeMetrics.travelAllowedBeforeStart {
                    startMovingCaret(from: finger, at: time, in: &context, &outcome)
                } else {
                    gesture = continuedGesture
                }
            default:
                break
            }
        case .pressed(.space, let finger):
            var lastSpaceAt: Double?
            if case .spaceTyped(let last) = continuedGesture { lastSpaceAt = last }
            gesture = .spaceDown(since: time, lastSpaceAt: lastSpaceAt, pressedAt: finger, finger: finger)
            outcome.timerAfter = TypingTiming.caretModeHoldDelay
            outcome.feedback = .input
        case .dragged(let finger):
            gesture = continuedGesture
            switch continuedGesture {
            case .spaceDown(let since, let lastSpaceAt, let pressedAt, _):
                gesture = .spaceDown(since: since, lastSpaceAt: lastSpaceAt, pressedAt: pressedAt, finger: finger)
                if time < since + TypingTiming.caretModeHoldDelay {
                    outcome.timerAfter = since + TypingTiming.caretModeHoldDelay - time
                }
            case .characterDown(_, path: .some), .offTheLetters:
                guard var path = pathThatMayBecomeASwipe(continuedGesture) else { break }
                path.extend(to: finger, at: time)
                if path.isASwipe {
                    let request = swipeRequests.request(.preview, path)
                    path.previewWasAsked()
                    outcome.swipeRequest = request
                    gesture = .swiping(path, lastAsked: request.id)
                } else if case .characterDown(let character, _) = continuedGesture {
                    gesture = .characterDown(character, path: path)
                } else {
                    gesture = .offTheLetters(path)
                }
            default:
                break
            }
        case .released(.space):
            var lastSpaceAt: Double?
            if case .spaceDown(_, let last, _, _) = continuedGesture { lastSpaceAt = last }
            if let last = lastSpaceAt, time - last <= TypingTiming.sentenceEndDoubleTapInterval,
               endsSentenceOnSecondSpace(context) {
                apply([.deleteBackward(1), .insert(configuration.sentenceEnd)], to: &context, &outcome)
            } else {
                apply([.insert(" ")], to: &context, &outcome)
                gesture = .spaceTyped(at: time)
            }
            leaveSecondaryPage()
        case .pressed(.returnKey, _), .pressed(.nextKeyboard, _):
            outcome.feedback = .input
        case .released(.returnKey):
            guard state.isReturnEnabled else { break }
            apply([.insert("\n")], to: &context, &outcome)
            leaveSecondaryPage()
        case .released(.nextKeyboard):
            outcome.switchesToNextKeyboard = true
        case .pressed(.emojiPanel, _):
            gesture = .emojiKeyDown
            outcome.feedback = .modifier
        case .released(.emojiPanel):
            guard continuedGesture == .emojiKeyDown else { break }
            let query = emojiSearchQuery ?? DocumentContext()
            endEmojiSearch(leaving: nil)
            emojiUse = .panel(query: query)
            page = .letters
        case .emojiChosen(let emoji):
            apply([.insert(emoji)], to: &context, &outcome)
            outcome.feedback = .input
        case .emojiSearchOpened:
            guard case .panel(let query) = emojiUse else { break }
            emojiUse = .search(document: context, documentShift: shift)
            awaitedSwipe = nil
            shift = .off
            adopt(query)
        case .emojiPanelClosed:
            emojiUse = nil
            outcome.band = bandCatchingUp(with: context)
        case .cancelled:
            gesture = pathThatMayBecomeASwipe(continuedGesture).map(Gesture.offTheLetters)
        case .released(.delete), .released(.pageSwitch), .liftedOffTheKeys, .emojiSearchQueryEdited, .anotherFingerPressed:
            break
        }
        return outcome
    }

    private func pathThatMayBecomeASwipe(_ gesture: Gesture?) -> SwipePath? {
        switch gesture {
        case .characterDown(_, let path): return path
        case .offTheLetters(let path): return path
        default: return nil
        }
    }

    /// While the finger draws a word nothing is typed: its path grows, and the band's candidates are asked for along the way.
    private mutating func swipe(
        _ path: SwipePath, lastAsked: SwipeRequest.ID, on event: KeyEvent, at time: Double, in context: DocumentContext,
        _ outcome: inout KeyOutcome
    ) {
        var path = path
        switch event {
        case .dragged(let finger):
            path.extend(to: finger, at: time)
            var lastAsked = lastAsked
            if path.isDueForPreview {
                let request = swipeRequests.request(.preview, path)
                path.previewWasAsked()
                outcome.swipeRequest = request
                lastAsked = request.id
            }
            gesture = .swiping(path, lastAsked: lastAsked)
        case .released, .liftedOffTheKeys:
            gesture = nil
            guard !path.endsAboveTheKeyboard else {
                outcome.band = .suggest(SuggestionQuery(context))
                break
            }
            let request = swipeRequests.request(.word, path)
            outcome.swipeRequest = request
            awaitedSwipe = (request.id, context)
        case .cancelled:
            gesture = nil
            outcome.band = .suggest(SuggestionQuery(context))
        case .pressed, .slidOnto, .alternativeChosen, .suggestionChosen, .timerFired, .emojiChosen, .emojiSearchOpened,
             .emojiPanelClosed, .emojiSearchQueryEdited, .anotherFingerPressed:
            break
        }
    }

    /// Takes the dictionary's reading of a path that an outcome's `swipeRequest` asked about. It ends no gesture
    /// and calls off no timer: the answer comes when the dictionary is done, whatever the fingers do meanwhile.
    public mutating func receive(_ answer: SwipeAnswer, context: DocumentContext) -> KeyOutcome {
        var outcome = KeyOutcome()
        var context = context
        guard let awaited = awaitedSwipe, awaited.request == answer.request else {
            if case .swiping(_, answer.request) = gesture, let candidates = SuggestionBand(swipeCandidates: answer.words) {
                outcome.band = .show(candidates)
            }
            return outcome
        }
        awaitedSwipe = nil
        let capitals = SwipeCapitals(shift: shiftForASwipedWord(after: context.beforeCaret), field: typedField)
        guard awaited.context == context, let word = SwipedWord(spelling: answer.words, in: context, capitals: capitals) else {
            outcome.band = .suggest(SuggestionQuery(context))
            return outcome
        }
        apply(word.edits, to: &context, &outcome, leaving: .slide(word.aftermath))
        outcome.band = .show(.suggestions(word.alternatives))
        return outcome
    }

    /// Measured on iOS: a slide right after a sentence's end starts the next one with a capital, though the space is
    /// still to come; a field that capitalises words does not get one this way.
    private func shiftForASwipedWord(after beforeCaret: String) -> ShiftState {
        guard shift == .off, typedField.autocapitalization == .sentences, SwipeSpacing.needsSpace(after: beforeCaret) else { return shift }
        return automaticShift(for: DocumentContext(beforeCaret: beforeCaret + " "))
    }

    private func standingAftermath(before context: DocumentContext) -> SwipeAftermath? {
        guard case .slide(let aftermath) = editAftermath, aftermath.stands(before: context) else { return nil }
        return aftermath
    }

    private mutating func type(_ character: String, in context: inout DocumentContext, _ outcome: inout KeyOutcome) {
        insertTyped(shift.typedText(character, on: page), in: &context, &outcome)
    }

    private mutating func insertTyped(_ text: String, in context: inout DocumentContext, _ outcome: inout KeyOutcome) {
        let needsSpace = standingAftermath(before: context)?.partsWhatIsTypedNext == true && SwipeSpacing.startsAWord(text)
        apply([.insert((needsSpace ? " " : "") + text)], to: &context, &outcome)
    }

    /// Measured on iOS: a selection gives way to a caret at its start the moment the keys blank.
    private mutating func startMovingCaret(
        from finger: FingerPoint, at time: Double, in context: inout DocumentContext, _ outcome: inout KeyOutcome
    ) {
        gesture = .movingCaret(CaretDrag(from: finger, at: time), selecting: nil)
        guard !context.selected.isEmpty else { return }
        // A caret moved off marked text takes that text out of the field, so the text is typed back first.
        let edits: [Edit] = holdsSelectionAsMarkedText(in: context)
            ? [.insert(context.selected), .moveCaret(by: -context.selected.count)] : [.moveCaret(by: 0)]
        apply(edits, to: &context, &outcome)
    }

    private func holdsSelectionAsMarkedText(in context: DocumentContext) -> Bool {
        editAftermath == .markedSelection && !context.selected.isEmpty
    }

    /// While the finger moves the caret every key is blank: that finger's travel and its lift count, and another
    /// finger coming down, after which the travel selects.
    private mutating func moveCaret(
        _ drag: CaretDrag, selecting selection: CaretSelection?, on event: KeyEvent, at time: Double,
        in context: inout DocumentContext, _ outcome: inout KeyOutcome
    ) {
        switch event {
        case .dragged(let finger):
            var drag = drag
            var selection = selection
            let characters = drag.charactersToMove(for: finger, at: time)
            let growth = selection?.growth(forCaretMoveBy: characters, in: context)
            gesture = .movingCaret(drag, selecting: selection)
            if let growth {
                if growth != 0 {
                    apply([.extendSelection(by: growth)], to: &context, &outcome, leaving: .markedSelection)
                }
            } else if characters != 0 {
                apply([.moveCaret(by: characters)], to: &context, &outcome)
            }
        case .anotherFingerPressed:
            guard selection == nil else { break }
            gesture = .movingCaret(drag, selecting: CaretSelection())
            adopt(context)
        case .released, .liftedOffTheKeys, .cancelled:
            if drag.returnsTheKeysAtOnce {
                gesture = nil
            } else {
                gesture = .caretModeStaying
                outcome.timerAfter = TypingTiming.caretModeStayAfterStillLift
            }
        case .pressed, .slidOnto, .alternativeChosen, .suggestionChosen, .timerFired, .emojiChosen, .emojiSearchOpened,
             .emojiPanelClosed, .emojiSearchQueryEdited:
            break
        }
    }

    /// Every edit goes through here: it ends what a slide left behind, unless `aftermath` says this edit is a slide's.
    private mutating func apply(
        _ edits: [Edit], to context: inout DocumentContext, _ outcome: inout KeyOutcome, leaving aftermath: EditAftermath? = nil
    ) {
        outcome.edits += edits
        context = context.applying(edits)
        awaitedSwipe = nil
        editAftermath = aftermath
        outcome.band = .suggest(SuggestionQuery(context))
        adopt(context)
    }

    private mutating func adopt(_ context: DocumentContext) {
        knownContext = context
        if shift != .locked {
            shift = automaticShift(for: context)
        }
    }

    private func automaticShift(for context: DocumentContext) -> ShiftState {
        guard configuration.isAutocapitalizationEnabled else { return .off }
        return typedField.autocapitalization.wantsCapital(after: context.beforeCaret) ? .once : .off
    }

    private mutating func leaveSecondaryPage() {
        if typedField.keyboardKind != .numbersAndPunctuation {
            page = .letters
        }
    }

    private static let closingMarks: Set<Character> = [")", "]", "}", "»", "\"", "”", "’"]

    private func endsSentenceOnSecondSpace(_ context: DocumentContext) -> Bool {
        guard context.selected.isEmpty, context.beforeCaret.last == " " else { return false }
        guard let beforeSpace = context.beforeCaret.dropLast().last else { return false }
        return beforeSpace.isLetter || beforeSpace.isNumber || Self.closingMarks.contains(beforeSpace)
    }
}
