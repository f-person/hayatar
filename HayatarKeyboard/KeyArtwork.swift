import HayatarKeyboardCore
import UIKit

extension UIColor {
    convenience init(_ colour: KeyboardColour) {
        self.init(
            red: CGFloat((colour.rgb >> 16) & 0xFF) / 255, green: CGFloat((colour.rgb >> 8) & 0xFF) / 255,
            blue: CGFloat(colour.rgb & 0xFF) / 255, alpha: CGFloat(colour.alpha))
    }
}

extension KeyRectangle {
    var cgRect: CGRect { CGRect(x: x, y: y, width: width, height: height) }
}

/// Pictures of key faces, drawn once per face, size and colour.
final class KeyArtwork {
    private struct Request: Hashable {
        let face: KeyFace
        let colour: KeyboardColour
        let pointSize: CGFloat
    }

    private var pictures: [Request: UIImage] = [:]

    func picture(of face: KeyFace, onKey role: KeyRole, colour: KeyboardColour, placement: GlyphPlacement) -> UIImage? {
        let request = Request(face: face, colour: colour, pointSize: placement.pointSize(of: face, onKey: role))
        if let picture = pictures[request] { return picture }
        let picture = draw(request)
        pictures[request] = picture
        return picture
    }

    func forgetPictures() {
        pictures = [:]
    }

    private func draw(_ request: Request) -> UIImage? {
        let color = UIColor(request.colour)
        switch request.face {
        case .blank:
            return nil
        case .symbol(let symbol):
            let configuration = UIImage.SymbolConfiguration(pointSize: request.pointSize, weight: .regular)
            guard let symbolImage = UIImage(systemName: symbol.systemName, withConfiguration: configuration)?
                .withTintColor(color, renderingMode: .alwaysOriginal) else { return nil }
            // A tinted symbol keeps its black template pixels in cgImage, so it is drawn out first.
            return UIGraphicsImageRenderer(size: symbolImage.size).image { _ in
                symbolImage.draw(at: .zero)
            }
        case .text(let text):
            let label = NSAttributedString(string: text, attributes: [
                .font: UIFont.systemFont(ofSize: request.pointSize, weight: .regular),
                .foregroundColor: color,
            ])
            let size = label.size()
            return UIGraphicsImageRenderer(size: CGSize(width: ceil(size.width), height: ceil(size.height))).image { _ in
                label.draw(at: .zero)
            }
        }
    }
}

/// Where a glyph is drawn, which sets its size.
enum GlyphPlacement {
    case key(height: Double)
    case preview(keyHeight: Double)
    case alternative
    case hint

    /// Text a key types is drawn at letter size; text naming a page («123», «ԱԲԳ», «#+=») at label size.
    func pointSize(of face: KeyFace, onKey role: KeyRole) -> CGFloat {
        let base: CGFloat
        switch (face, role) {
        case (.text, .character): base = 23
        case (.text, _): base = 16
        case (.symbol, _): base = 18
        case (.blank, _): return 0
        }
        func scaled(toKeyHeight height: Double) -> CGFloat {
            base * max(CGFloat(height / KeyMetrics.phonePortrait.keyHeight), 0.82)
        }
        switch self {
        case .key(let height): return scaled(toKeyHeight: height)
        case .preview(let keyHeight): return scaled(toKeyHeight: keyHeight) * 1.5
        case .alternative: return base
        case .hint: return 10
        }
    }
}

private extension KeySymbol {
    var systemName: String {
        switch self {
        case .shift: return "shift"
        case .shiftOnce: return "shift.fill"
        case .capsLock: return "capslock.fill"
        case .delete: return "delete.left"
        case .nextKeyboard: return "globe"
        case .returnArrow: return "return"
        case .chevronForward: return "chevron.right"
        case .arrowForward: return "arrow.right"
        case .arrowUp: return "arrow.up"
        case .magnifier: return "magnifyingglass"
        case .checkmark: return "checkmark"
        }
    }
}
