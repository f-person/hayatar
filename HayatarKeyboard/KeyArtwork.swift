import CoreText
import HayatarKeyboardCore
import UIKit

extension UIColor {
    convenience init(_ colour: KeyboardColour) {
        self.init(
            red: CGFloat((colour.rgb >> 16) & 0xFF) / 255, green: CGFloat((colour.rgb >> 8) & 0xFF) / 255,
            blue: CGFloat(colour.rgb & 0xFF) / 255, alpha: CGFloat(colour.alpha))
    }
}

extension UIColor {
    /// iOS delivers no touches on fully transparent parts of a keyboard extension, such as the gaps between keys.
    static let allButClear = UIColor(white: 1, alpha: 0.001)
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

    private struct MarkRequest: Hashable {
        let text: String
        let colour: KeyboardColour
        let inkHeight: Double
    }

    private var pictures: [Request: UIImage] = [:]
    private var markPictures: [MarkRequest: MarkPicture] = [:]
    private var theme: KeyboardTheme?

    /// Pictures outlive appearance changes, which come and go; a theme is changed for good.
    func keepPictures(of newTheme: KeyboardTheme) {
        if newTheme != theme {
            forgetPictures()
        }
        theme = newTheme
    }

    func picture(of face: KeyFace, onKey role: KeyRole, colour: KeyboardColour, placement: GlyphPlacement) -> UIImage? {
        let request = Request(face: face, colour: colour, pointSize: placement.pointSize(of: face, onKey: role))
        if let picture = pictures[request] { return picture }
        let picture = draw(request)
        pictures[request] = picture
        return picture
    }

    /// The mark's text sized so its ink is as tall as `mark.drawn`.
    func picture(of mark: LanguageMark, colour: KeyboardColour) -> MarkPicture? {
        let request = MarkRequest(text: mark.text, colour: colour, inkHeight: mark.drawn.height)
        if let picture = markPictures[request] { return picture }
        let picture = draw(request)
        markPictures[request] = picture
        return picture
    }

    func forgetPictures() {
        pictures = [:]
        markPictures = [:]
    }

    private func draw(_ request: MarkRequest) -> MarkPicture? {
        func line(pointSize: CGFloat) -> CTLine {
            CTLineCreateWithAttributedString(NSAttributedString(string: request.text, attributes: [
                .font: UIFont.systemFont(ofSize: pointSize, weight: .regular),
                NSAttributedString.Key(kCTForegroundColorAttributeName as String): UIColor(request.colour).cgColor,
            ]))
        }
        let referencePointSize: CGFloat = 100
        let referenceInk = CTLineGetImageBounds(line(pointSize: referencePointSize), nil)
        guard referenceInk.height > 0 else { return nil }
        let fitted = line(pointSize: referencePointSize * CGFloat(request.inkHeight) / referenceInk.height)
        let ink = CTLineGetImageBounds(fitted, nil)
        let format = UIGraphicsImageRendererFormat.preferred()
        // CoreText's image bounds leave out the faintest edge pixels, so a pixel of room is kept around them.
        let pixel = 1 / format.scale
        let size = CGSize(
            width: ceil(ink.width * format.scale) / format.scale + 2 * pixel,
            height: ceil(ink.height * format.scale) / format.scale + 2 * pixel)
        let image = UIGraphicsImageRenderer(size: size, format: format).image { rendererContext in
            let context = rendererContext.cgContext
            context.translateBy(x: 0, y: size.height)
            context.scaleBy(x: 1, y: -1)
            context.textMatrix = .identity
            context.textPosition = CGPoint(x: size.width - pixel - ink.maxX, y: pixel - ink.minY)
            CTLineDraw(fitted, context)
        }
        return halfInkedBox(of: image).map { MarkPicture(image: image, halfInkedBox: $0) }
    }

    /// In points, the box of the pixels at least half as opaque as the most opaque one, as iOS's mark was measured.
    private func halfInkedBox(of image: UIImage) -> CGRect? {
        guard let cgImage = image.cgImage else { return nil }
        let width = cgImage.width, height = cgImage.height
        var pixels = [UInt8](repeating: 0, count: width * height * 4)
        let isRead = pixels.withUnsafeMutableBytes { buffer -> Bool in
            guard let context = CGContext(
                data: buffer.baseAddress, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4,
                space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return false }
            context.draw(cgImage, in: CGRect(x: 0, y: 0, width: width, height: height))
            return true
        }
        let alpha = stride(from: 3, to: pixels.count, by: 4).map { Int(pixels[$0]) }
        guard isRead, let mostOpaque = alpha.max(), mostOpaque > 0 else { return nil }
        var left = width, right = 0, top = height, bottom = 0
        for row in 0..<height {
            for column in 0..<width where alpha[row * width + column] * 2 >= mostOpaque {
                left = min(left, column)
                right = max(right, column + 1)
                top = min(top, row)
                bottom = max(bottom, row + 1)
            }
        }
        return CGRect(x: left, y: top, width: right - left, height: bottom - top)
            .applying(CGAffineTransform(scaleX: 1 / image.scale, y: 1 / image.scale))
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

struct MarkPicture {
    let image: UIImage
    /// In the image's points; it lies where `LanguageMark.drawn` does.
    let halfInkedBox: CGRect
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
        case .emoji: return "face.smiling"
        case .returnArrow: return "return"
        case .chevronForward: return "chevron.right"
        case .arrowForward: return "arrow.right"
        case .arrowUp: return "arrow.up"
        case .magnifier: return "magnifyingglass"
        case .checkmark: return "checkmark"
        }
    }
}
