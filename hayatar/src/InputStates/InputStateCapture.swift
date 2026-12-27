import SwiftUI
import UIKit
import SharedDefaults

/// A launch with `-inputStateCaptureKeyboard <english|armenian>` (the language to ask iOS for), optionally narrowed by
/// `-inputStateCaptureOnly <id>` to the state with that id, or to the states whose id starts with it, and turned
/// on its side by `-inputStateCaptureOrientation landscape`. `-inputStateCaptureBackdrop <RRGGBB>` fills the screen
/// behind the keyboard with a colour, and `bars` with eight bars of colour side by side, to show how much of it the
/// keyboard lets through. With `-inputStateCaptureTypingReport 1` every change typed into the field is reported and
/// the field is put back as the state has it, so a script can tap many keys in a row and read what each tap typed.
struct InputStateCaptureRequest {
    let keyboard: InputStateKeyboard
    let states: [InputState]
    let isLandscape: Bool
    /// Side by side, left to right; empty leaves the screen as it is.
    let backdrop: [Color]
    let reportsTyping: Bool

    /// Lets a script switch keyboard settings before a run: `-inputStateCaptureSuggestions on|off`,
    /// `-inputStateCaptureLikelyLetters on|off`, `-inputStateCaptureSwipeTyping on|off`, `-inputStateCaptureEmojiKey on|off` and
    /// `-inputStateCaptureTheme standard|brown|darkRed|teal|pink|carrot`,
    /// `-inputStateCaptureSuggestionBarHeight compact|medium|tall` and `-inputStateCaptureKeySize standard|compact`.
    static func applySettingsLaunchArguments() {
        let arguments = UserDefaults.standard
        let defaults = SharedDefaults(canAccessCloud: false)
        if let choice = arguments.string(forKey: "inputStateCaptureSuggestions") {
            defaults.enableSuggestions.value = choice == "on"
        }
        if let choice = arguments.string(forKey: "inputStateCaptureLikelyLetters") {
            defaults.favorLikelyLetters.value = choice == "on"
        }
        if let choice = arguments.string(forKey: "inputStateCaptureSwipeTyping") {
            defaults.enableSwipeTyping.value = choice == "on"
        }
        if let choice = arguments.string(forKey: "inputStateCaptureEmojiKey") {
            defaults.showEmojiKey.value = choice == "on"
        }
        if let dictionary = arguments.string(forKey: "inputStateCaptureDictionary").flatMap(SpellCheckDictionary.init(rawValue:)) {
            defaults.spellCheckDictionary.value = dictionary.rawValue
        }
        if let theme = arguments.string(forKey: "inputStateCaptureTheme").flatMap(Theme.init(rawValue:)) {
            defaults.keyboardTheme.value = theme.rawValue
        }
        if let height = arguments.string(forKey: "inputStateCaptureSuggestionBarHeight").flatMap(SuggestionBarHeight.init(rawValue:)) {
            defaults.suggestionBarHeight.value = height.rawValue
        }
        if let keySize = arguments.string(forKey: "inputStateCaptureKeySize").flatMap(KeySizePreference.init(rawValue:)) {
            defaults.keySize.value = keySize.rawValue
        }
    }

    static var fromLaunchArguments: InputStateCaptureRequest? {
        let arguments = UserDefaults.standard
        guard let keyboard = arguments.string(forKey: "inputStateCaptureKeyboard").flatMap(InputStateKeyboard.init(rawValue:)),
              keyboard != .lastUsed else { return nil }
        let idFilter = arguments.string(forKey: "inputStateCaptureOnly") ?? ""
        let exactMatches = InputStateCatalog.states.filter { $0.id.rawValue == idFilter }
        return InputStateCaptureRequest(
            keyboard: keyboard,
            states: exactMatches.isEmpty ? InputStateCatalog.states.filter { $0.id.rawValue.hasPrefix(idFilter) } : exactMatches,
            isLandscape: arguments.string(forKey: "inputStateCaptureOrientation") == "landscape",
            backdrop: backdrop(named: arguments.string(forKey: "inputStateCaptureBackdrop")),
            reportsTyping: arguments.bool(forKey: "inputStateCaptureTypingReport")
        )
    }

    private static let colourBars: [UInt32] = [0xFFFFFF, 0x000000, 0xFF3B30, 0xFFCC00, 0x34C759, 0x00C7FF, 0x007AFF, 0xAF52DE]

    private static func backdrop(named name: String?) -> [Color] {
        let colours = name == "bars" ? colourBars : name.flatMap { UInt32($0, radix: 16) }.map { [$0] } ?? []
        return colours.map { rgb in
            Color(red: Double(rgb >> 16 & 0xFF) / 255, green: Double(rgb >> 8 & 0xFF) / 255, blue: Double(rgb & 0xFF) / 255)
        }
    }
}

/// What the app tells the capture script, one tab-separated line on standard output each.
private enum CaptureLine {
    case screen(CGRect)
    case state(InputState)
    case ready(InputState.ID, keyboardFrame: CGRect?)
    case typed(String)
    case finished
    case error(String)

    var fields: [String] {
        switch self {
        case .screen(let bounds):
            return ["screen", "\(Int(bounds.width))", "\(Int(bounds.height))"]
        case .state(let state):
            return ["state", state.id.rawValue, state.section.rawValue, state.section.title, state.title, state.occurrence,
                    state.host.name, state.traits.summary(separator: "; "), state.document.summary]
        case .ready(let id, let keyboardFrame):
            return ["ready", id.rawValue, keyboardFrame.map { "\(Int($0.minY))" } ?? "", keyboardFrame.map { "\(Int($0.height))" } ?? ""]
        case .typed(let text):
            let escaped = text.replacingOccurrences(of: "\\", with: "\\\\").replacingOccurrences(of: "\n", with: "\\n")
                .replacingOccurrences(of: "\t", with: "\\t")
            return ["typed", escaped]
        case .finished:
            return ["finished"]
        case .error(let message):
            return ["error", message]
        }
    }
}

/// Steps through the requested states on its own so a script can screenshot each one: it reports a
/// state as ready, then waits for the script's Darwin notification before leaving it.
final class InputStateCaptureSession: ObservableObject {
    private static let advanceNotification = "dev.fperson.hayatar.inputStateCapture.advance"
    private static let advanceRelay = Notification.Name(advanceNotification)

    let keyboard: InputStateKeyboard
    @Published private(set) var presentedState: InputState?

    private let states: [InputState]
    private let isLandscape: Bool
    private let reportsTyping: Bool
    private var pendingStates: ArraySlice<InputState>
    private var keyboardFrame = CGRect.zero
    private var generation = 0
    private var isAwaitingAdvance = false
    private var observers: [NSObjectProtocol] = []

    private let hiddenSeconds = 0.8
    private let settleSeconds = 1.2
    private let firstSettleSeconds = 5.0
    private let keyboardTimeoutSeconds = 4.0
    private let rotationSeconds = 2.0

    init(request: InputStateCaptureRequest) {
        keyboard = request.keyboard
        states = request.states
        isLandscape = request.isLandscape
        reportsTyping = request.reportsTyping
        pendingStates = request.states[...]
    }

    func start() {
        guard observers.isEmpty else { return }
        guard keyboard.inputMode != nil else {
            emit(.error("the \(keyboard.name) keyboard is not enabled in Settings > General > Keyboard > Keyboards"))
            return
        }
        InputStateCatalog.states.forEach { emit(.state($0)) }

        let center = NotificationCenter.default
        observers = [
            center.addObserver(forName: UIResponder.keyboardDidChangeFrameNotification, object: nil, queue: .main) { [weak self] notification in
                self?.keyboardFrame = notification.userInfo?[UIResponder.keyboardFrameEndUserInfoKey] as? CGRect ?? .zero
            },
            center.addObserver(forName: UIResponder.keyboardDidShowNotification, object: nil, queue: .main) { [weak self] _ in
                self?.keyboardDidShow()
            },
            center.addObserver(forName: Self.advanceRelay, object: nil, queue: .main) { [weak self] _ in
                self?.advance()
            },
        ]
        if reportsTyping {
            for name in [UITextView.textDidChangeNotification, UITextField.textDidChangeNotification] {
                observers.append(center.addObserver(forName: name, object: nil, queue: .main) { [weak self] notification in
                    self?.reportTypingAndRestore(notification.object)
                })
            }
        }
        CFNotificationCenterAddObserver(
            CFNotificationCenterGetDarwinNotifyCenter(), nil,
            { _, _, _, _, _ in NotificationCenter.default.post(name: InputStateCaptureSession.advanceRelay, object: nil) },
            Self.advanceNotification as CFString, nil, .deliverImmediately
        )
        guard isLandscape else {
            beginPresenting()
            return
        }
        if #available(iOS 16.0, *) {
            UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first?
                .requestGeometryUpdate(.iOS(interfaceOrientations: .landscapeRight))
        }
        after(rotationSeconds) { $0.beginPresenting() }
    }

    private func beginPresenting() {
        emit(.screen(UIScreen.main.bounds))
        presentNext()
    }

    private func presentNext() {
        guard let next = pendingStates.popFirst() else {
            emit(.finished)
            return
        }
        generation += 1
        keyboardFrame = .zero
        presentedState = next
        after(currentSettleSeconds + keyboardTimeoutSeconds) { $0.reportReady() }
    }

    private func keyboardDidShow() {
        after(currentSettleSeconds) { $0.reportReady() }
    }

    /// The first state also waits for the keyboard extension to launch and load its dictionary.
    private var currentSettleSeconds: TimeInterval {
        pendingStates.count == states.count - 1 ? firstSettleSeconds : settleSeconds
    }

    private func reportReady() {
        guard let state = presentedState, !isAwaitingAdvance else { return }
        isAwaitingAdvance = true
        let isKeyboardVisible = keyboardFrame.height > 0 && keyboardFrame.minY < UIScreen.main.bounds.height
        emit(.ready(state.id, keyboardFrame: isKeyboardVisible ? keyboardFrame : nil))
    }

    private func advance() {
        guard isAwaitingAdvance else { return }
        isAwaitingAdvance = false
        generation += 1
        presentedState = nil
        after(hiddenSeconds) { $0.presentNext() }
    }

    /// Runs `action` unless the session has presented or dismissed a state in the meantime.
    private func after(_ seconds: TimeInterval, _ action: @escaping (InputStateCaptureSession) -> Void) {
        let scheduledGeneration = generation
        DispatchQueue.main.asyncAfter(deadline: .now() + seconds) { [weak self] in
            guard let self, self.generation == scheduledGeneration else { return }
            action(self)
        }
    }

    private var isRestoringField = false

    private func reportTypingAndRestore(_ field: Any?) {
        // Putting the text back counts as a change of its own.
        guard !isRestoringField, let field = field as? UITextInput, let document = presentedState?.document,
              let wholeText = field.textRange(from: field.beginningOfDocument, to: field.endOfDocument) else { return }
        emit(.typed(field.text(in: wholeText) ?? ""))
        isRestoringField = true
        defer { isRestoringField = false }
        field.replace(wholeText, withText: document.beforeCaret + document.selected + document.afterCaret)
        if let selectionStart = field.position(from: field.beginningOfDocument, offset: document.beforeCaret.utf16.count),
           let selectionEnd = field.position(from: selectionStart, offset: document.selected.utf16.count) {
            field.selectedTextRange = field.textRange(from: selectionStart, to: selectionEnd)
        }
    }

    private func emit(_ line: CaptureLine) {
        print((["CAPTURE"] + line.fields).joined(separator: "\t"))
        fflush(stdout)
    }
}

struct InputStateCaptureView: View {
    @StateObject private var session: InputStateCaptureSession
    private let backdrop: [Color]

    init(request: InputStateCaptureRequest) {
        backdrop = request.backdrop
        _session = StateObject(wrappedValue: InputStateCaptureSession(request: request))
    }

    var body: some View {
        VStack(alignment: .leading) {
            if let state = session.presentedState {
                Text("\(state.section.title) · \(session.keyboard.name)")
                    .font(.caption)
                    .foregroundColor(.secondary)
                InputStateRow(state: state, keyboard: session.keyboard, focusesOnAppear: true)
                    .id(state.id)
            }
            Spacer()
        }
        .padding()
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(HStack(spacing: 0) { ForEach(backdrop.indices, id: \.self) { backdrop[$0] } }.ignoresSafeArea())
        .onAppear { session.start() }
    }
}
