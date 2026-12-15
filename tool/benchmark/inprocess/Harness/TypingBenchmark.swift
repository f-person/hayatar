import UIKit
import Combine
import KeyboardKit

/// Shows the keyboard, re-shows it a few times, then types the text key by key through the keyboard's own
/// action handler at a fixed pace, optionally taking words from the suggestion bar. Prints `BENCH,` lines.
final class TypingBenchmark {
    private let configuration: BenchmarkConfiguration
    private let host: HostViewController
    private var textView: UITextView { host.textView }
    private let characters: [Character]
    private let wordDelimiters = Set("!.?,;:()[]{}<> \n")

    private var controller: MeasuredKeyboardViewController!
    private var cancellables = Set<AnyCancellable>()
    private var displayLink: CADisplayLink?
    private var lastFrameAt: CFTimeInterval = 0
    private var frameGaps: [Double] = []

    private var index = 0
    private var remainingReshows: Int
    private var keyActionCount = 0
    private var pickCount = 0
    private var charactersSavedByPicks = 0
    private var stuckCount = 0
    private var mayFollowInsertedSpace = false
    private var spaceCorrectionCount = 0
    private var typingEndedAt: CFTimeInterval = 0
    private var cpuAtTypingEnd = 0.0
    private var actionsForCurrentCharacter = 0
    private var handlingMilliseconds: [Double] = []
    private var suggestionMilliseconds: [Double] = []
    private var keysWithoutSuggestionUpdate = 0
    private var suggestionUpdateCount = 0
    private var lastKeyAt: CFTimeInterval?
    private var isAwaitingSuggestions = false
    private var peakFootprint = 0.0
    private var footprintBeforeKeyboard = 0.0
    private var footprintWithKeyboard = 0.0
    private var typingStartedAt: CFTimeInterval = 0
    private var cpuAtTypingStart = 0.0

    init(configuration: BenchmarkConfiguration, host: HostViewController) {
        self.configuration = configuration
        self.host = host
        characters = Array(configuration.text)
        remainingReshows = configuration.reshowCount
    }

    func start() {
        guard !characters.isEmpty else { return finish(reason: "no text: set BENCH_TEXT to a readable file") }
        footprintBeforeKeyboard = ProcessMeasurements.footprintMegabytes()
        log("start", "characters=\(characters.count),mode=\(configuration.mode.rawValue),interval_ms=\(Int(configuration.keyInterval * 1000)),"
            + "dictionary=\(configuration.dictionary),suggestions=\(configuration.suggestionsEnabled),layout=\(configuration.layout),"
            + "footprint_mb=\(format(footprintBeforeKeyboard))")
        showKeyboard(label: "first")
    }

    // MARK: - Showing the keyboard

    private func showKeyboard(label: String) {
        let created = MeasuredKeyboardViewController()
        created.onFirstAppearance = { [weak self, weak created] in
            guard let self, let created, let loadedAt = created.loadedAt, let appearedAt = created.appearedAt else { return }
            self.log("show", "\(label),setup_ms=\(self.format((loadedAt - created.createdAt) * 1000)),"
                + "visible_ms=\(self.format((appearedAt - created.createdAt) * 1000)),footprint_mb=\(self.format(ProcessMeasurements.footprintMegabytes()))")
            DispatchQueue.main.asyncAfter(deadline: .now() + 1) { self.keyboardDidSettle() }
        }
        controller = created
        host.attach(created)
    }

    private func keyboardDidSettle() {
        guard remainingReshows > 0 else { return hold("before_typing") { self.beginTyping() } }
        remainingReshows -= 1
        host.detach(controller)
        controller = nil
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) {
            self.showKeyboard(label: "reshow")
        }
    }

    /// Stays idle for the configured time so that external memory tools can inspect a quiet process.
    private func hold(_ moment: String, then continuation: @escaping () -> Void) {
        guard configuration.holdSeconds > 0 else { return continuation() }
        log("hold", moment)
        DispatchQueue.main.asyncAfter(deadline: .now() + configuration.holdSeconds, execute: continuation)
    }

    // MARK: - Typing

    private func beginTyping() {
        footprintWithKeyboard = ProcessMeasurements.footprintMegabytes()
        peakFootprint = footprintWithKeyboard
        controller.autocompleteContext.$suggestions
            .dropFirst()
            .sink { [weak self] _ in self?.suggestionsDidUpdate() }
            .store(in: &cancellables)
        let link = CADisplayLink(target: self, selector: #selector(frameDidFire(_:)))
        link.add(to: .main, forMode: .common)
        displayLink = link
        typingStartedAt = CACurrentMediaTime()
        cpuAtTypingStart = ProcessMeasurements.cpuSeconds()
        step()
    }

    private func step() {
        if isAwaitingSuggestions { keysWithoutSuggestionUpdate += 1; isAwaitingSuggestions = false }
        if mayFollowInsertedSpace, correctsInsertedSpace() { return scheduleNextStep() }
        guard index < characters.count else { return typingDidEnd() }
        if configuration.mode == .pick, takeSuggestionIfOffered() { return scheduleNextStep() }

        let character = characters[index]
        let (action, completesCharacter) = nextAction(toType: character)
        actionsForCurrentCharacter += 1
        let mustGiveUp = !completesCharacter && actionsForCurrentCharacter > 3
        perform(mustGiveUp ? .character(String(character)) : action)
        if completesCharacter || mustGiveUp {
            if mustGiveUp { stuckCount += 1 }
            index += 1
            actionsForCurrentCharacter = 0
        }
        scheduleNextStep()
    }

    private func typingDidEnd() {
        typingEndedAt = CACurrentMediaTime()
        cpuAtTypingEnd = ProcessMeasurements.cpuSeconds()
        displayLink?.invalidate()
        DispatchQueue.main.asyncAfter(deadline: .now() + 1) {
            self.hold("after_typing") { self.finish(reason: nil) }
        }
    }

    /// KeyboardKit adds a space after a picked word, and puts it back after a delimiter such as a comma.
    /// A person does not type that space again, and deletes it before a mark KeyboardKit does not know, such as "։".
    /// Returns whether a key was pressed.
    private func correctsInsertedSpace() -> Bool {
        guard textView.text.hasSuffix(String(characters[max(0, index - 6)..<index]) + " ") else {
            mayFollowInsertedSpace = false
            return false
        }
        if index < characters.count, characters[index] == " " {
            index += 1
            charactersSavedByPicks += 1
            mayFollowInsertedSpace = false
            return false
        }
        if index < characters.count, wordDelimiters.contains(characters[index]) { return false }
        perform(.backspace)
        spaceCorrectionCount += 1
        mayFollowInsertedSpace = false
        return true
    }

    private func scheduleNextStep() {
        if keyActionCount % 10 == 0 { peakFootprint = max(peakFootprint, ProcessMeasurements.footprintMegabytes()) }
        if keyActionCount % 50 == 0 { log("footprint", "key_actions=\(keyActionCount),mb=\(format(ProcessMeasurements.footprintMegabytes()))") }
        DispatchQueue.main.asyncAfter(deadline: .now() + configuration.keyInterval) { self.step() }
    }

    /// The key a person would press next to get `character`, given the page the keyboard shows right now.
    private func nextAction(toType character: Character) -> (KeyboardAction, completesCharacter: Bool) {
        let keyboardType = controller.keyboardContext.keyboardType
        switch character {
        case " ": return (.space, true)
        case "\n": return (.primary(.return), true)
        case ",", "։": return (.character(String(character)), true)
        case _ where character.isLetter:
            guard case .alphabetic(let casing) = keyboardType else { return (.keyboardType(.alphabetic(.auto)), false) }
            let showsUppercase = casing == .uppercased || casing == .capsLocked
            if showsUppercase != character.isUppercase { return (.shift(currentCasing: casing), false) }
            return (.character(String(character)), true)
        default:
            if keyboardType != .numeric { return (.keyboardType(.numeric), false) }
            return (.character(String(character)), true)
        }
    }

    private func perform(_ action: KeyboardAction) {
        let handler = controller.keyboardActionHandler
        let startedAt = CACurrentMediaTime()
        handler.handle(.press, on: action)
        handler.handle(.release, on: action)
        handlingMilliseconds.append((CACurrentMediaTime() - startedAt) * 1000)
        keyActionCount += 1
        lastKeyAt = startedAt
        isAwaitingSuggestions = true
    }

    private func takeSuggestionIfOffered() -> Bool {
        guard index > 0, characters[index - 1].isLetter else { return false }
        var start = index
        while start > 0, !wordDelimiters.contains(characters[start - 1]) { start -= 1 }
        var end = index
        while end < characters.count, !wordDelimiters.contains(characters[end]) { end += 1 }
        while end > index, !characters[end - 1].isLetter { end -= 1 }
        guard end > index else { return false }
        let word = String(characters[start..<end])
        let offered = controller.autocompleteContext.suggestions.prefix(configuration.maximumSuggestionRank)
        guard let suggestion = offered.first(where: { $0.text == word }) else { return false }

        let startedAt = CACurrentMediaTime()
        controller.insertAutocompleteSuggestion(suggestion)
        handlingMilliseconds.append((CACurrentMediaTime() - startedAt) * 1000)
        keyActionCount += 1
        pickCount += 1
        mayFollowInsertedSpace = true
        charactersSavedByPicks += end - index
        index = end
        if index < characters.count, characters[index] == " " { index += 1; charactersSavedByPicks += 1 }
        return true
    }

    private func suggestionsDidUpdate() {
        suggestionUpdateCount += 1
        guard isAwaitingSuggestions, let lastKeyAt else { return }
        suggestionMilliseconds.append((CACurrentMediaTime() - lastKeyAt) * 1000)
        isAwaitingSuggestions = false
    }

    @objc private func frameDidFire(_ link: CADisplayLink) {
        if lastFrameAt > 0 { frameGaps.append((link.timestamp - lastFrameAt) * 1000) }
        lastFrameAt = link.timestamp
    }

    // MARK: - Result

    private func finish(reason: String?) {
        displayLink?.invalidate()
        if let reason {
            log("failed", reason)
            exit(1)
        }
        let duration = typingEndedAt - typingStartedAt
        let cpu = cpuAtTypingEnd - cpuAtTypingStart
        let produced = textView.text ?? ""
        let mismatch = zip(produced, configuration.text).enumerated().first { $0.element.0 != $0.element.1 }?.offset
        let footprintAtEnd = ProcessMeasurements.footprintMegabytes()
        peakFootprint = max(peakFootprint, footprintAtEnd)

        log("typing", "key_actions=\(keyActionCount),picks=\(pickCount),characters_saved=\(charactersSavedByPicks),stuck=\(stuckCount),space_corrections=\(spaceCorrectionCount),"
            + "seconds=\(format(duration)),cpu_seconds=\(format(cpu)),cpu_ms_per_key=\(format(cpu * 1000 / Double(max(keyActionCount, 1))))")
        log("handling_ms", distribution(handlingMilliseconds))
        log("suggestion_ms", distribution(suggestionMilliseconds) + ",updates=\(suggestionUpdateCount),keys_without_update=\(keysWithoutSuggestionUpdate)")
        log("frames", "count=\(frameGaps.count),over_25ms=\(frameGaps.filter { $0 > 25 }.count),over_50ms=\(frameGaps.filter { $0 > 50 }.count),"
            + "over_100ms=\(frameGaps.filter { $0 > 100 }.count),longest_ms=\(format(frameGaps.max() ?? 0))")
        log("memory", "before_keyboard_mb=\(format(footprintBeforeKeyboard)),with_keyboard_mb=\(format(footprintWithKeyboard)),"
            + "peak_mb=\(format(peakFootprint)),end_mb=\(format(footprintAtEnd))")
        log("text", "matches=\(produced == configuration.text),produced_length=\(produced.count),expected_length=\(configuration.text.count),"
            + "first_mismatch=\(mismatch.map(String.init) ?? "none")")
        if let mismatch {
            let expected = Array(configuration.text), actual = Array(produced)
            let from = max(0, mismatch - 15)
            log("mismatch", "expected=\(String(expected[from..<min(expected.count, mismatch + 15)]))|produced=\(String(actual[from..<min(actual.count, mismatch + 15)]))")
        }
        log("done", "ok")
        exit(0)
    }

    private func distribution(_ values: [Double]) -> String {
        guard !values.isEmpty else { return "count=0" }
        let sorted = values.sorted()
        func percentile(_ fraction: Double) -> String { format(sorted[min(sorted.count - 1, Int(fraction * Double(sorted.count)))]) }
        let mean = sorted.reduce(0, +) / Double(sorted.count)
        return "count=\(sorted.count),mean=\(format(mean)),p50=\(percentile(0.5)),p90=\(percentile(0.9)),p99=\(percentile(0.99)),max=\(format(sorted[sorted.count - 1]))"
    }

    private func format(_ value: Double) -> String { String(format: "%.1f", value) }

    private func log(_ event: String, _ fields: String) {
        print("BENCH,\(event),\(fields)")
        fflush(stdout)
    }
}

enum ProcessMeasurements {
    static func footprintMegabytes() -> Double {
        var info = task_vm_info_data_t()
        var count = mach_msg_type_number_t(MemoryLayout<task_vm_info_data_t>.size / MemoryLayout<integer_t>.size)
        let result = withUnsafeMutablePointer(to: &info) { pointer in
            pointer.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
                task_info(mach_task_self_, task_flavor_t(TASK_VM_INFO), $0, &count)
            }
        }
        return result == KERN_SUCCESS ? Double(info.phys_footprint) / 1_048_576 : -1
    }

    static func cpuSeconds() -> Double {
        var usage = rusage()
        getrusage(RUSAGE_SELF, &usage)
        let user = Double(usage.ru_utime.tv_sec) + Double(usage.ru_utime.tv_usec) / 1_000_000
        let system = Double(usage.ru_stime.tv_sec) + Double(usage.ru_stime.tv_usec) / 1_000_000
        return user + system
    }
}
