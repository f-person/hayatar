import Foundation

/// What the keyboard's processes went through on this device, kept so that a phone can tell why iOS showed its own
/// keyboard: a process that ended under the keyboard, a slow start, or neither.
public struct KeyboardHealth: Codable, Equatable {
    public var since: Date
    public var processStarts = 0
    public var openings = 0
    /// Processes that ended while their keyboard was last known to show: ended for memory, crashed, or the phone
    /// restarted. A process whose app was ended under it and that ended later, unseen, counts as well.
    public var endedWhileShown = 0
    public var lastEndedWhileShown: Date?
    public var memoryWarnings = 0
    public var peakFootprintMegabytes = 0.0
    /// The least iOS would still have let a process take; nil where iOS does not say.
    public var leastAvailableMegabytes: Double?
    /// From a process's start to its first keyboard on screen.
    public var slowestStartSeconds = 0.0
    public var isShowing = false

    public init(since: Date) {
        self.since = since
    }

    public mutating func processStarted(at now: Date) {
        if isShowing {
            endedWhileShown += 1
            lastEndedWhileShown = now
            isShowing = false
        }
        processStarts += 1
    }

    /// `startSeconds` is given for a process's first opening alone.
    public mutating func opened(startSeconds: Double?) {
        openings += 1
        isShowing = true
        if let startSeconds {
            slowestStartSeconds = max(slowestStartSeconds, startSeconds)
        }
    }

    public mutating func closed() {
        isShowing = false
    }

    public mutating func memoryWarned() {
        memoryWarnings += 1
    }

    public mutating func measured(footprintMegabytes: Double, availableMegabytes: Double?) {
        peakFootprintMegabytes = max(peakFootprintMegabytes, footprintMegabytes)
        if let availableMegabytes {
            leastAvailableMegabytes = min(leastAvailableMegabytes ?? availableMegabytes, availableMegabytes)
        }
    }

    private static let storageKey = "keyboardHealth"

    public static func stored(in defaults: UserDefaults) -> KeyboardHealth? {
        defaults.data(forKey: storageKey).flatMap { try? JSONDecoder().decode(KeyboardHealth.self, from: $0) }
    }

    public func store(in defaults: UserDefaults) {
        defaults.set(try? JSONEncoder().encode(self), forKey: Self.storageKey)
    }
}
