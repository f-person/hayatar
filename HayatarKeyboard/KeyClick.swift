import AudioToolbox
import HayatarKeyboardCore
import UIKit

final class KeyClick {
    var playsHaptics = false
    var playsSounds = false
    private let haptic = UIImpactFeedbackGenerator(style: .light)

    func play(_ feedback: KeyFeedback) {
        if playsHaptics {
            haptic.impactOccurred()
            haptic.prepare()
        }
        if playsSounds {
            AudioServicesPlaySystemSound(feedback.systemSound)
        }
    }
}

private extension KeyFeedback {
    /// The system's own keyboard clicks.
    var systemSound: SystemSoundID {
        switch self {
        case .input: return 1104
        case .delete: return 1155
        case .modifier: return 1156
        }
    }
}
