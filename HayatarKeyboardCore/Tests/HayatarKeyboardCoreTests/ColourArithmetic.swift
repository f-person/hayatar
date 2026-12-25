import Foundation
import HayatarKeyboardCore

extension KeyboardColour {
    /// What this colour shows painted over an opaque one, rounded to whole channel steps as a screenshot has them.
    func composited(over backdrop: UInt32) -> UInt32 {
        zip(channels(rgb), channels(backdrop)).reduce(UInt32(0)) { mixed, pair in
            mixed << 8 | UInt32((alpha * pair.0 + (1 - alpha) * pair.1) * 255 + 0.5)
        }
    }

    func fading(to opacity: Double) -> KeyboardColour {
        KeyboardColour(rgb, alpha: alpha * opacity)
    }
}

extension KeyboardPalette {
    /// What a colour drawn on the keyboard shows where iOS draws `backdrop`: it lies on the palette's background, which
    /// lies on the backdrop.
    func shown(_ colour: KeyboardColour, over backdrop: UInt32) -> UInt32 {
        colour.composited(over: background.composited(over: backdrop))
    }
}

func channels(_ rgb: UInt32) -> [Double] {
    [rgb >> 16, rgb >> 8, rgb].map { Double($0 & 0xFF) / 255 }
}

/// The largest difference of one channel, in 1/255 steps.
func channelDifference(_ first: UInt32, _ second: UInt32) -> Int {
    zip(channels(first), channels(second)).map { Int((abs($0 - $1) * 255).rounded()) }.max()!
}

/// WCAG 2's relative luminance and contrast ratio.
func luminance(_ rgb: UInt32) -> Double {
    let linear = channels(rgb).map { $0 <= 0.04045 ? $0 / 12.92 : pow(($0 + 0.055) / 1.055, 2.4) }
    return 0.2126 * linear[0] + 0.7152 * linear[1] + 0.0722 * linear[2]
}

func contrast(_ first: UInt32, _ second: UInt32) -> Double {
    let (lighter, darker) = (max(luminance(first), luminance(second)), min(luminance(first), luminance(second)))
    return (lighter + 0.05) / (darker + 0.05)
}

func hex(_ rgb: UInt32) -> String { String(format: "#%06X", rgb) }

func twoDecimals(_ value: Double) -> String { String(format: "%.2f", value) }
