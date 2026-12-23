public enum KeyEvent: Hashable, Sendable {
    case pressed(KeyRole)
    /// A finger that is already down slid onto the key: nothing acts until it lifts.
    case slidOnto(KeyRole)
    case released(KeyRole)
    /// The finger left the key it pressed without choosing anything.
    case cancelled
    /// One of the pressed key's held alternatives was chosen; its release may still follow.
    case alternativeChosen(String)
    /// A suggestion was tapped: it replaces the word it was made for and a space follows.
    case suggestionChosen(Suggestion)
    /// The finger moved on the key it holds; sent only while `followsFingerTravel`.
    case dragged(FingerTravel)
    /// The time asked for by the last outcome's `timerAfter` has passed with no other event.
    case timerFired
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
}

public struct TypingConfiguration: Hashable, Sendable {
    public var isAutocapitalizationEnabled: Bool
    public var sentenceEnd: String

    public init(isAutocapitalizationEnabled: Bool = true, sentenceEnd: String = "։ ") {
        self.isAutocapitalizationEnabled = isAutocapitalizationEnabled
        self.sentenceEnd = sentenceEnd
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
        case characterDown(String)
        case shiftTapped(at: Double)
        case spaceTyped(at: Double)
        case spaceDown(since: Double, lastSpaceAt: Double?, travel: FingerTravel)
        case movingCaret(CaretDrag)
        /// The finger lifted without having moved; the keys stay blank a moment longer.
        case caretModeStaying
        case deleteRepeating(count: Int)
    }

    private var gesture: Gesture?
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
        KeyboardState(
            page: page, shift: shift, keyboardKind: field.keyboardKind, returnKey: field.returnKey,
            isReturnEnabled: !(field.enablesReturnKeyAutomatically && knownContext.isEmpty), surface: surface)
    }

    private var surface: KeyboardSurface {
        switch gesture {
        case .movingCaret, .caretModeStaying: return .caretTrackpad
        default: return .keys
        }
    }

    /// Whether `.dragged` means anything now: the shell reads the field for every event it sends.
    public var followsFingerTravel: Bool {
        switch gesture {
        case .spaceDown, .movingCaret: return true
        default: return false
        }
    }

    /// For a change the keyboard did not make: the caret moved, the app replaced the text.
    public mutating func contextChanged(_ context: DocumentContext) {
        guard context != knownContext else { return }
        adopt(context)
    }

    public mutating func handle(_ event: KeyEvent, at time: Double, context: DocumentContext) -> KeyOutcome {
        var outcome = KeyOutcome()
        var context = context
        let continuedGesture = gesture
        if case .movingCaret(let drag) = continuedGesture {
            moveCaret(drag, on: event, at: time, in: &context, &outcome)
            return outcome
        }
        if case .pressed = event, continuedGesture == .caretModeStaying {
            // Measured on iOS: a finger that comes down while the keys are still blank moves the caret at once and types nothing.
            gesture = .movingCaret(CaretDrag(from: .zero, at: time))
            return outcome
        }
        gesture = nil
        if case .pressed = event, case .characterDown(let character) = continuedGesture {
            apply([.insert(shift.typedText(character, on: page))], to: &context, &outcome)
        }
        if case .released(let role) = event, case .characterDown(let character) = continuedGesture, role != .character(character) {
            gesture = continuedGesture
        }

        switch event {
        case .pressed(.character(let character)):
            gesture = .characterDown(character)
            outcome.feedback = .input
        case .slidOnto(.character(let character)):
            gesture = .characterDown(character)
        case .slidOnto:
            break
        case .released(.character(let character)):
            guard continuedGesture == .characterDown(character) else { break }
            apply([.insert(shift.typedText(character, on: page))], to: &context, &outcome)
        case .alternativeChosen(let text):
            guard case .characterDown = continuedGesture else { break }
            apply([.insert(text)], to: &context, &outcome)
        case .suggestionChosen(let suggestion):
            guard context.selected.isEmpty, context.wordBeforeCaret == suggestion.replacing else { break }
            apply([.deleteBackward(suggestion.replacing.count), .insert(suggestion.text + " ")], to: &context, &outcome)
            outcome.feedback = .input
        case .pressed(.shift):
            if case .shiftTapped(let last) = continuedGesture, time - last <= TypingTiming.capsLockDoubleTapInterval {
                shift = .locked
            } else {
                shift = shift == .off ? .once : .off
                gesture = .shiftTapped(at: time)
            }
            outcome.feedback = .modifier
        case .released(.shift):
            if case .shiftTapped = continuedGesture { gesture = continuedGesture }
        case .pressed(.pageSwitch(let target)):
            page = target
            outcome.feedback = .modifier
        case .pressed(.delete):
            apply([.deleteBackward(1)], to: &context, &outcome)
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
            case .spaceDown(_, _, let travel):
                if travel.length <= CaretModeMetrics.travelAllowedBeforeStart {
                    gesture = .movingCaret(CaretDrag(from: travel, at: time))
                } else {
                    gesture = continuedGesture
                }
            default:
                break
            }
        case .pressed(.space):
            var lastSpaceAt: Double?
            if case .spaceTyped(let last) = continuedGesture { lastSpaceAt = last }
            gesture = .spaceDown(since: time, lastSpaceAt: lastSpaceAt, travel: .zero)
            outcome.timerAfter = TypingTiming.caretModeHoldDelay
            outcome.feedback = .input
        case .dragged(let travel):
            gesture = continuedGesture
            guard case .spaceDown(let since, let lastSpaceAt, _) = continuedGesture else { break }
            gesture = .spaceDown(since: since, lastSpaceAt: lastSpaceAt, travel: travel)
            if time < since + TypingTiming.caretModeHoldDelay {
                outcome.timerAfter = since + TypingTiming.caretModeHoldDelay - time
            }
        case .released(.space):
            var lastSpaceAt: Double?
            if case .spaceDown(_, let last, _) = continuedGesture { lastSpaceAt = last }
            if let last = lastSpaceAt, time - last <= TypingTiming.sentenceEndDoubleTapInterval,
               endsSentenceOnSecondSpace(context) {
                apply([.deleteBackward(1), .insert(configuration.sentenceEnd)], to: &context, &outcome)
            } else {
                apply([.insert(" ")], to: &context, &outcome)
                gesture = .spaceTyped(at: time)
            }
            leaveSecondaryPage()
        case .pressed(.returnKey), .pressed(.nextKeyboard):
            outcome.feedback = .input
        case .released(.returnKey):
            guard state.isReturnEnabled else { break }
            apply([.insert("\n")], to: &context, &outcome)
            leaveSecondaryPage()
        case .released(.nextKeyboard):
            outcome.switchesToNextKeyboard = true
        case .released(.delete), .released(.pageSwitch), .cancelled:
            break
        }
        return outcome
    }

    /// While the finger moves the caret every key is blank: only that finger's travel and its lift count.
    private mutating func moveCaret(
        _ drag: CaretDrag, on event: KeyEvent, at time: Double, in context: inout DocumentContext, _ outcome: inout KeyOutcome
    ) {
        switch event {
        case .dragged(let travel):
            var drag = drag
            let characters = drag.charactersToMove(for: travel, at: time)
            gesture = .movingCaret(drag)
            if characters != 0 {
                apply([.moveCaret(by: characters)], to: &context, &outcome)
            }
        case .released, .cancelled:
            if drag.returnsTheKeysAtOnce {
                gesture = nil
            } else {
                gesture = .caretModeStaying
                outcome.timerAfter = TypingTiming.caretModeStayAfterStillLift
            }
        case .pressed, .slidOnto, .alternativeChosen, .suggestionChosen, .timerFired:
            break
        }
    }

    private mutating func apply(_ edits: [Edit], to context: inout DocumentContext, _ outcome: inout KeyOutcome) {
        outcome.edits += edits
        context = context.applying(edits)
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
        return field.autocapitalization.wantsCapital(after: context.beforeCaret) ? .once : .off
    }

    private mutating func leaveSecondaryPage() {
        if field.keyboardKind != .numbersAndPunctuation {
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
