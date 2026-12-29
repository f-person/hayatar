import SwiftUI
import UIKit
import SharedDefaults

/// A launch with `-inputStateCaptureKeyboard <english|armenian>` (the language to ask iOS for), optionally narrowed by
/// `-inputStateCaptureOnly <id>` to the state with that id, or to the states whose id starts with it, and turned
/// on its side by `-inputStateCaptureOrientation landscape`. `-inputStateCaptureBackdrop <RRGGBB>` fills the screen
/// behind the keyboard with a colour, and `bars` with eight bars of colour side by side, to show how much of it the
/// keyboard lets through. With `-inputStateCaptureTypingReport 1` every change typed into the field is reported and
/// the field is put back as the state has it, so a script can tap many keys in a row and read what each tap typed.
/// With `-inputStateCaptureSelectionReport 1` every change of the focused field's selection or text is reported with
/// the time it was seen (and the marked text's range, when a keyboard has marked some), so a script can follow a caret or a selection while a touch lasts. With
/// `-inputStateCaptureTouchReport 1` every touch on the app (the keyboard is another process) is reported as it goes
/// down, moves and lifts, which shows what a scripted touch command really sends.
/// `-inputStateCaptureHurriedRounds <count>` goes through the states that many times as fast as fields can take and lose
/// focus, without waiting for a script: a stress test of the keyboard opening and closing.
struct InputStateCaptureRequest {
    let keyboard: InputStateKeyboard
    let states: [InputState]
    let isLandscape: Bool
    /// Side by side, left to right; empty leaves the screen as it is.
    let backdrop: [Color]
    let reportsTyping: Bool
    let reportsSelection: Bool
    let reportsTouches: Bool
    /// 0 waits for the script at every state.
    let hurriedRounds: Int

    /// Lets a script switch keyboard settings before a run: `-inputStateCaptureSuggestions on|off`,
    /// `-inputStateCaptureLikelyLetters on|off`, `-inputStateCaptureSwipeTyping on|off`, `-inputStateCaptureEmojiKey on|off` and
    /// `-inputStateCaptureTheme standard|brown|darkRed|teal|pink|carrot|red|orange|yellow|green|blue|violet`,
    /// `-inputStateCaptureSuggestionBarHeight compact|medium|tall`, `-inputStateCaptureKeySize standard|compact` and
    /// `-inputStateCaptureLayout <a letter layout's stored name>`.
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
        if let layout = arguments.string(forKey: "inputStateCaptureLayout").flatMap(Layout.init(rawValue:)) {
            defaults.layout.value = layout.rawValue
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
            reportsTyping: arguments.bool(forKey: "inputStateCaptureTypingReport"),
            reportsSelection: arguments.bool(forKey: "inputStateCaptureSelectionReport"),
            reportsTouches: arguments.bool(forKey: "inputStateCaptureTouchReport"),
            hurriedRounds: arguments.integer(forKey: "inputStateCaptureHurriedRounds")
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
    case selection(seconds: TimeInterval, range: NSRange, marked: NSRange?, text: String)
    case touch(seconds: TimeInterval, finger: Int, phase: UITouch.Phase, location: CGPoint)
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
            return ["typed", Self.escaped(text)]
        case .selection(let seconds, let range, let marked, let text):
            return ["selection", String(format: "%.3f", seconds), "\(range.location)", "\(range.length)",
                    marked.map { "\($0.location)+\($0.length)" } ?? "", Self.escaped(text)]
        case .touch(let seconds, let finger, let phase, let location):
            return ["touch", String(format: "%.3f", seconds), "\(finger)", Self.name(of: phase), String(format: "%.1f", location.x), String(format: "%.1f", location.y)]
        case .finished:
            return ["finished"]
        case .error(let message):
            return ["error", message]
        }
    }

    private static func name(of phase: UITouch.Phase) -> String {
        switch phase {
        case .began: return "down"
        case .moved, .stationary: return "move"
        case .ended: return "up"
        case .cancelled: return "cancel"
        default: return "other"
        }
    }

    private static func escaped(_ text: String) -> String {
        text.replacingOccurrences(of: "\\", with: "\\\\").replacingOccurrences(of: "\n", with: "\\n")
            .replacingOccurrences(of: "\t", with: "\\t")
    }
}

/// Steps through the requested states on its own so a script can screenshot each one: it reports a
/// state as ready, then waits for the script's Darwin notification before leaving it.
final class InputStateCaptureSession: ObservableObject {
    private static let advanceNotification = "dev.fperson.hayatar.inputStateCapture.advance"
    private static let advanceRelay = Notification.Name(advanceNotification)

    let keyboard: InputStateKeyboard
    @Published private(set) var presentedState: InputState?

    private let stateCount: Int
    private let isLandscape: Bool
    private let reportsTyping: Bool
    private let reportsSelection: Bool
    private let reportsTouches: Bool
    private var touchWatch: TouchWatch?
    private var selectionWatch: SelectionWatch?
    private var pendingStates: ArraySlice<InputState>
    private var keyboardFrame = CGRect.zero
    private var generation = 0
    private var isAwaitingAdvance = false
    private var observers: [NSObjectProtocol] = []

    private let isHurried: Bool
    private let hiddenSeconds: TimeInterval
    private let settleSeconds: TimeInterval
    private let firstSettleSeconds: TimeInterval
    private let keyboardTimeoutSeconds = 4.0
    private let rotationSeconds = 2.0

    init(request: InputStateCaptureRequest) {
        keyboard = request.keyboard
        isLandscape = request.isLandscape
        reportsTyping = request.reportsTyping
        reportsSelection = request.reportsSelection
        reportsTouches = request.reportsTouches
        isHurried = request.hurriedRounds > 0
        hiddenSeconds = isHurried ? 0.4 : 0.8
        settleSeconds = isHurried ? 0.1 : 1.2
        firstSettleSeconds = isHurried ? 1 : 5
        pendingStates = ArraySlice(Array(repeating: request.states, count: max(request.hurriedRounds, 1)).joined())
        stateCount = pendingStates.count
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
        if reportsSelection {
            selectionWatch = SelectionWatch { [weak self] seconds, range, marked, text in
                self?.emit(.selection(seconds: seconds, range: range, marked: marked, text: text))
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
        pendingStates.count == stateCount - 1 ? firstSettleSeconds : settleSeconds
    }

    private func reportReady() {
        guard let state = presentedState, !isAwaitingAdvance else { return }
        isAwaitingAdvance = true
        watchTouches()
        let isKeyboardVisible = keyboardFrame.height > 0 && keyboardFrame.minY < UIScreen.main.bounds.height
        emit(.ready(state.id, keyboardFrame: isKeyboardVisible ? keyboardFrame : nil))
        if isHurried {
            after(settleSeconds) { $0.advance() }
        }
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

    private func watchTouches() {
        guard reportsTouches, touchWatch == nil, let window = UIWindow.keyWindowOfTheApp else { return }
        let watch = TouchWatch { [weak self] seconds, finger, phase, location in
            self?.emit(.touch(seconds: seconds, finger: finger, phase: phase, location: location))
        }
        window.addGestureRecognizer(watch)
        touchWatch = watch
    }

    private func emit(_ line: CaptureLine) {
        print((["CAPTURE"] + line.fields).joined(separator: "\t"))
        fflush(stdout)
    }
}

private extension UIWindow {
    static var keyWindowOfTheApp: UIWindow? {
        UIApplication.shared.connectedScenes.compactMap { ($0 as? UIWindowScene)?.keyWindow }.first
    }
}

/// Reports the focused field's selection, marked text and text whenever one of them is seen to have changed.
private final class SelectionWatch {
    private let report: (TimeInterval, NSRange, NSRange?, String) -> Void
    private var reported: (range: NSRange, marked: NSRange?, text: String)?
    private var frames: CADisplayLink?

    init(report: @escaping (TimeInterval, NSRange, NSRange?, String) -> Void) {
        self.report = report
        frames = CADisplayLink(target: self, selector: #selector(reportIfChanged))
        frames?.add(to: .main, forMode: .common)
    }

    deinit { frames?.invalidate() }

    @objc private func reportIfChanged(_ frames: CADisplayLink) {
        guard let window = UIWindow.keyWindowOfTheApp, let field = Self.focusedField(in: window), let selected = field.selectedTextRange,
              let wholeText = field.textRange(from: field.beginningOfDocument, to: field.endOfDocument) else { return }
        func offsets(_ range: UITextRange) -> NSRange {
            NSRange(location: field.offset(from: field.beginningOfDocument, to: range.start), length: field.offset(from: range.start, to: range.end))
        }
        let range = offsets(selected)
        let marked = field.markedTextRange.map(offsets)
        let text = field.text(in: wholeText) ?? ""
        guard reported?.range != range || reported?.marked != marked || reported?.text != text else { return }
        reported = (range, marked, text)
        report(frames.timestamp, range, marked, text)
    }

    private static func focusedField(in view: UIView) -> UITextInput? {
        if view.isFirstResponder, let field = view as? UITextInput { return field }
        for subview in view.subviews {
            if let field = focusedField(in: subview) { return field }
        }
        return nil
    }
}

/// Reports every touch on its window and takes none of them from the views below.
private final class TouchWatch: UIGestureRecognizer {
    private let report: (TimeInterval, Int, UITouch.Phase, CGPoint) -> Void
    private var fingers: [UITouch] = []

    init(report: @escaping (TimeInterval, Int, UITouch.Phase, CGPoint) -> Void) {
        self.report = report
        super.init(target: nil, action: nil)
        cancelsTouchesInView = false
        delaysTouchesBegan = false
        delaysTouchesEnded = false
    }

    private func report(_ touches: Set<UITouch>, with event: UIEvent) {
        for touch in touches {
            if !fingers.contains(touch) { fingers.append(touch) }
            report(touch.timestamp, fingers.firstIndex(of: touch)! + 1, touch.phase, touch.location(in: nil))
        }
        guard event.allTouches?.allSatisfy({ $0.phase == .ended || $0.phase == .cancelled }) ?? true else { return }
        fingers.removeAll()
        state = .failed
    }

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent) { report(touches, with: event) }
    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent) { report(touches, with: event) }
    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent) { report(touches, with: event) }
    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent) { report(touches, with: event) }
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
