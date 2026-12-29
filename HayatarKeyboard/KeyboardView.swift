import HayatarKeyboardCore
import UIKit

protocol KeyboardViewDelegate: AnyObject {
    /// `time` is on the clock of `ProcessInfo.systemUptime`: when the finger did it, not when it was handled.
    func keyboardView(_ view: KeyboardView, send event: KeyEvent, at time: TimeInterval)
}

final class KeyboardView: UIView {
    weak var delegate: KeyboardViewDelegate?
    /// How much each key of the shown layout is favoured for a tap between keys; nil goes by position alone.
    var tapBonuses: [Double]?

    private(set) var layout: KeyboardLayout?
    private var palette = KeyboardPalette(theme: .standard, appearance: .light)
    private var cornerRadius: CGFloat = 0
    private var keyLayers: [KeyID: KeyLayer] = [:]
    private let languageMark = LanguageMarkLayer()
    private let artwork: KeyArtwork

    private var activeTouch: UITouch?
    private var activeKeyID: KeyID?
    private var holdTimer: Timer?
    private let preview = KeyPreview()
    private var alternatives: AlternativesMenu?

    init(artwork: KeyArtwork) {
        self.artwork = artwork
        super.init(frame: .zero)
        translatesAutoresizingMaskIntoConstraints = false
        isMultipleTouchEnabled = true
        paintBackground()
        layer.addSublayer(languageMark.layer)
        layer.addSublayer(preview.layer)
        layer.addSublayer(swipeTrail.layer)
    }

    required init?(coder: NSCoder) { fatalError("built in code") }

    func show(_ newLayout: KeyboardLayout, palette newPalette: KeyboardPalette, cornerRadius newCornerRadius: Double) {
        withoutAnimation {
            let paletteChanged = newPalette != palette
            let looksChanged = paletteChanged || CGFloat(newCornerRadius) != cornerRadius || layout?.glyphSizes != newLayout.glyphSizes
            let blanksOrReturnsTheKeys = layout.map { ($0.surface == .caretTrackpad) != (newLayout.surface == .caretTrackpad) } ?? false
            let fadeDuration = blanksOrReturnsTheKeys ? TypingTiming.caretModeFadeDuration : nil
            if paletteChanged {
                palette = newPalette
                paintBackground()
            }
            cornerRadius = CGFloat(newCornerRadius)
            var unusedLayers = keyLayers
            for key in newLayout.keys {
                let keyLayer: KeyLayer
                if let existing = keyLayers[key.id] {
                    keyLayer = existing
                    unusedLayers[key.id] = nil
                } else {
                    keyLayer = KeyLayer()
                    keyLayers[key.id] = keyLayer
                    layer.addSublayer(keyLayer)
                }
                if keyLayer.key != key || looksChanged || fadeDuration != nil {
                    keyLayer.show(
                        key, isPressed: false, on: newLayout.surface, palette: palette, cornerRadius: cornerRadius,
                        glyphSizes: newLayout.glyphSizes, artwork: artwork,
                        fadingOver: fadeDuration)
                }
            }
            for (id, unused) in unusedLayers {
                unused.removeFromSuperlayer()
                keyLayers[id] = nil
            }
            languageMark.show(newLayout.languageMark, colour: palette.languageMark, artwork: artwork, fadingOver: fadeDuration)
            layout = newLayout
            tapBonuses = nil
            if let activeKeyID, newLayout.key(activeKeyID) == nil {
                endContact()
            }
            if newLayout.surface == .swipe {
                holdTimer?.invalidate()
                holdTimer = nil
                // The trail starts where the finger came down, not where the touch became a slide.
                if !isDrawingTrail {
                    isDrawingTrail = true
                    touchPath.forEach { swipeTrail.add($0.point, at: $0.time) }
                }
            } else {
                isDrawingTrail = false
            }
            swipeTrail.apply(palette)
            refreshPressedLook()
        }
    }

    private func paintBackground() {
        backgroundColor = .allButClear
    }

    /// Forgets the finger on the keys, as when the keyboard goes away under it.
    func endContact() {
        holdTimer?.invalidate()
        holdTimer = nil
        alternatives?.remove()
        alternatives = nil
        activeKeyID = nil
        activeTouch = nil
        refreshPressedLook()
    }

    // MARK: Touches

    /// Where the finger now down has been, kept so that a slide's trail can begin at its first point.
    private var touchPath: [(point: CGPoint, time: TimeInterval)] = []
    private var isDrawingTrail = false
    private let swipeTrail = SwipeTrail()

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        let isMovingCaret = showsCaretTrackpad && activeTouch != nil
        guard !isMovingCaret, let touch = touches.first, let key = key(under: touch) else { return }
        if activeTouch != nil {
            finishContact(at: touch.timestamp)
        }
        activeTouch = touch
        touchPath = [(touch.location(in: self), touch.timestamp)]
        startContact(with: key, sending: .pressed(key.role, at: fingerPoint(of: touch)), at: touch.timestamp)
    }

    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let touch = activeTouch, touches.contains(touch) else { return }
        if let alternatives {
            alternatives.select(atX: touch.location(in: self).x)
            return
        }
        touchPath.append((touch.location(in: self), touch.timestamp))
        // The move itself may turn the touch into a slide, after which the keys under the finger no longer matter.
        delegate?.keyboardView(self, send: .dragged(to: fingerPoint(of: touch)), at: touch.timestamp)
        if isDrawingTrail {
            swipeTrail.add(touch.location(in: self), at: touch.timestamp)
        }
        let key = key(under: touch)
        guard layout?.surface == .keys, activeTouch == touch, key?.id != activeKeyID else { return }
        endContact()
        activeTouch = touch
        if let key {
            startContact(with: key, sending: .slidOnto(key.role), at: touch.timestamp)
        } else {
            delegate?.keyboardView(self, send: .cancelled, at: touch.timestamp)
        }
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let touch = activeTouch, touches.contains(touch) else { return }
        finishContact(at: touch.timestamp)
    }

    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let touch = activeTouch, touches.contains(touch) else { return }
        endContact()
        delegate?.keyboardView(self, send: .cancelled, at: touch.timestamp)
    }

    private var showsCaretTrackpad: Bool { layout?.surface == .caretTrackpad }

    private func fingerPoint(of touch: UITouch) -> FingerPoint {
        let point = touch.location(in: self)
        return FingerPoint(x: Double(point.x), y: Double(point.y))
    }

    private func key(under touch: UITouch) -> PlacedKey? {
        let point = touch.location(in: self)
        return layout?.key(atX: Double(point.x), y: Double(point.y), bonuses: tapBonuses)
    }

    private func startContact(with key: PlacedKey, sending event: KeyEvent, at time: TimeInterval) {
        activeKeyID = key.id
        if !key.heldAlternatives.isEmpty, !showsCaretTrackpad {
            holdTimer = Timer.scheduledTimer(withTimeInterval: TypingTiming.heldAlternativesDelay, repeats: false) { [weak self] _ in
                self?.showAlternatives()
            }
        }
        delegate?.keyboardView(self, send: event, at: time)
        refreshPressedLook()
    }

    /// The finger lifted, or another finger took over, which counts as lifting.
    private func finishContact(at time: TimeInterval) {
        let releasedKey = activeKeyID.flatMap { layout?.key($0) }
        let chosenAlternative = alternatives?.selectedText
        endContact()
        if let chosenAlternative {
            delegate?.keyboardView(self, send: .alternativeChosen(chosenAlternative), at: time)
        } else {
            delegate?.keyboardView(self, send: releasedKey.map { .released($0.role) } ?? .liftedOffTheKeys, at: time)
        }
    }

    // MARK: Pressed look

    private var shownPressedKeyID: KeyID?

    private func refreshPressedLook() {
        withoutAnimation {
            let pressedKeyID = layout?.surface == .keys ? activeKeyID : nil
            if let shownPressedKeyID, shownPressedKeyID != pressedKeyID, !showsCaretTrackpad,
               let layout, let key = layout.key(shownPressedKeyID), let keyLayer = keyLayers[shownPressedKeyID] {
                keyLayer.show(
                    key, isPressed: false, on: .keys, palette: palette, cornerRadius: cornerRadius,
                    glyphSizes: layout.glyphSizes, artwork: artwork)
            }
            shownPressedKeyID = pressedKeyID
            guard let activeKeyID = pressedKeyID, let layout, let key = layout.key(activeKeyID), alternatives == nil else {
                preview.hide()
                return
            }
            if key.showsPreview {
                preview.show(key, in: bounds, palette: palette, glyphSizes: layout.glyphSizes, artwork: artwork)
            } else {
                preview.hide()
                keyLayers[activeKeyID]?.show(
                    key, isPressed: true, on: .keys, palette: palette, cornerRadius: cornerRadius,
                    glyphSizes: layout.glyphSizes, artwork: artwork)
            }
        }
    }

    private func showAlternatives() {
        guard let activeKeyID, let key = layout?.key(activeKeyID), !key.heldAlternatives.isEmpty else { return }
        withoutAnimation {
            alternatives = AlternativesMenu(key: key, in: self, palette: palette, artwork: artwork)
            refreshPressedLook()
        }
    }
}

private func withoutAnimation(_ changes: () -> Void) {
    CATransaction.begin()
    CATransaction.setDisableActions(true)
    changes()
    CATransaction.commit()
}

private let caretModeFadePacing = CAMediaTimingFunction(name: .default)

/// Makes the layer changes in `changes` at once, or fades them in over `fadeDuration` as the keys blank or return for
/// caret mode. Call with layer actions switched off.
private func setLook(of layers: [CALayer], fadingOver fadeDuration: Double?, _ changes: () -> Void) {
    guard let fadeDuration else {
        // A fade still running would hold back a look set now, such as a key pressed while the labels return.
        layers.forEach { $0.removeAllAnimations() }
        changes()
        return
    }
    CATransaction.begin()
    CATransaction.setDisableActions(false)
    CATransaction.setAnimationDuration(fadeDuration)
    CATransaction.setAnimationTimingFunction(caretModeFadePacing)
    changes()
    CATransaction.commit()
}

/// Front to back over the keys, which stay at 0.
enum LayerDepth: CGFloat {
    case alternativesMenu = 11
    case keyPreview = 10
    case swipeTrail = 5
    case languageMark = 1
}

private extension PlacedKey {
    var showsPreview: Bool {
        if case .character = role { return true }
        return false
    }
}

private extension CALayer {
    /// Shows the picture at its own size; the caller places the layer.
    func show(_ picture: UIImage?) {
        contents = picture?.cgImage
        contentsScale = picture?.scale ?? 1
        bounds = CGRect(origin: .zero, size: picture?.size ?? .zero)
    }

    func lookLikePopup(_ palette: KeyboardPalette) {
        cornerRadius = 12
        backgroundColor = UIColor(palette.popupFace).cgColor
        shadowColor = UIColor(palette.popupShadow).cgColor
        shadowOpacity = 0.25
        shadowRadius = 6
        shadowOffset = CGSize(width: 0, height: 2)
    }
}

private extension CGRect {
    func keptAcross(_ container: CGRect) -> CGRect {
        var kept = self
        kept.origin.x = min(max(minX, 2), container.width - width - 2)
        return kept
    }
}

private final class KeyLayer: CALayer {
    private(set) var key: PlacedKey?
    private let glyphLayer = CALayer()
    private let hintLayer = CALayer()

    override init() {
        super.init()
        addSublayer(glyphLayer)
        hintLayer.opacity = Self.hintOpacity
        addSublayer(hintLayer)
    }

    override init(layer: Any) { super.init(layer: layer) }

    required init?(coder: NSCoder) { fatalError("built in code") }

    /// Call with layer actions switched off; `fadingOver` animates the change between keys and the blank trackpad alone.
    func show(
        _ key: PlacedKey, isPressed: Bool, on surface: KeyboardSurface, palette: KeyboardPalette,
        cornerRadius newCornerRadius: CGFloat, glyphSizes: GlyphSizes, artwork: KeyArtwork, fadingOver fadeDuration: Double? = nil
    ) {
        self.key = key
        frame = key.drawn.cgRect
        cornerRadius = newCornerRadius
        let faceColor: KeyboardColour
        let glyphColor: KeyboardColour
        switch (key.style, key.isEnabled) {
        case (.accent, true): (faceColor, glyphColor) = (palette.accentFace, palette.accentGlyph)
        case (.accent, false): (faceColor, glyphColor) = (palette.disabledAccentFace, palette.accentGlyph)
        case (.standard, _) where key.role == .returnKey && !isPressed: (faceColor, glyphColor) = (palette.plainReturnFace, palette.plainReturnGlyph)
        case (.standard, _): (faceColor, glyphColor) = (isPressed ? palette.pressedFace : palette.keyFace, palette.glyph)
        }
        glyphLayer.show(artwork.picture(of: key.face, onKey: key.role, colour: glyphColor, placement: .key(glyphSizes)))
        glyphLayer.position = CGPoint(x: bounds.midX, y: bounds.midY)
        hintLayer.show(key.hint.flatMap { artwork.picture(of: .text($0), onKey: key.role, colour: glyphColor, placement: .hint) })
        hintLayer.position = CGPoint(x: bounds.maxX - 3 - hintLayer.bounds.width / 2, y: 1 + hintLayer.bounds.height / 2)

        let isBlank = surface == .caretTrackpad
        setLook(of: [self, glyphLayer, hintLayer], fadingOver: fadeDuration) {
            backgroundColor = UIColor(isBlank ? palette.trackpadKeyFace : faceColor).cgColor
            opacity = isPressed && key.style == .accent ? 0.7 : 1
            glyphLayer.opacity = isBlank ? 0 : key.isEnabled ? 1 : Float(KeyboardPalette.disabledGlyphOpacity)
            hintLayer.opacity = isBlank ? 0 : Self.hintOpacity
            if let fadeDuration, isBlank {
                // iOS drops the space bar's pressed look at once, then fades every key together.
                let fadeFromRest = CABasicAnimation(keyPath: "backgroundColor")
                fadeFromRest.fromValue = UIColor(faceColor).cgColor
                fadeFromRest.duration = fadeDuration
                fadeFromRest.timingFunction = caretModeFadePacing
                add(fadeFromRest, forKey: "backgroundColor")
            }
        }
    }

    private static let hintOpacity = Float(KeyboardPalette.hintOpacity)
}

/// The letter for the keyboard's language in the space bar's corner.
private final class LanguageMarkLayer {
    let layer = CALayer()
    private var drawn: (mark: LanguageMark, colour: KeyboardColour)?

    init() {
        layer.zPosition = LayerDepth.languageMark.rawValue
    }

    /// Call with layer actions switched off. Nil hides the mark; `fadingOver` fades it out or in with the keys' labels.
    func show(_ mark: LanguageMark?, colour: KeyboardColour, artwork: KeyArtwork, fadingOver fadeDuration: Double?) {
        if let mark, drawn?.mark != mark || drawn?.colour != colour, let picture = artwork.picture(of: mark, colour: colour) {
            layer.show(picture.image)
            layer.frame.origin = CGPoint(x: mark.drawn.maxX - picture.halfInkedBox.maxX, y: mark.drawn.maxY - picture.halfInkedBox.maxY)
            drawn = (mark, colour)
        }
        let opacity: Float = mark == nil ? 0 : 1
        guard layer.opacity != opacity else { return }
        setLook(of: [layer], fadingOver: fadeDuration) { layer.opacity = opacity }
    }
}

/// The enlarged copy of a letter above the finger that presses it.
private final class KeyPreview {
    static let margin: CGFloat = 2
    let layer = CALayer()
    private let glyphLayer = CALayer()

    init() {
        layer.isHidden = true
        layer.zPosition = LayerDepth.keyPreview.rawValue
        layer.addSublayer(glyphLayer)
    }

    func show(_ key: PlacedKey, in container: CGRect, palette: KeyboardPalette, glyphSizes: GlyphSizes, artwork: KeyArtwork) {
        let drawn = key.drawn.cgRect
        let fullSize = CGSize(width: drawn.width + 22, height: drawn.height + 14)
        let top = max(Self.margin, drawn.minY - fullSize.height - 4)
        var bottom = drawn.minY - 4
        if bottom - top < fullSize.height {
            // An extension cannot draw above its own view: over the top row the popup comes down onto the upper
            // part of its key, which the finger covers anyway.
            bottom = min(top + fullSize.height, drawn.minY + drawn.height * 0.45)
        }
        let size = CGSize(width: fullSize.width, height: bottom - top)
        layer.frame = CGRect(x: drawn.midX - size.width / 2, y: top, width: size.width, height: size.height).keptAcross(container)
        layer.lookLikePopup(palette)
        let glyphScale = max(0.75, Double(size.height / fullSize.height))
        glyphLayer.show(artwork.picture(
            of: key.face, onKey: key.role, colour: palette.glyph, placement: .preview(glyphSizes.scaled(by: glyphScale))))
        glyphLayer.position = CGPoint(x: size.width / 2, y: size.height / 2)
        layer.isHidden = false
    }

    func hide() {
        layer.isHidden = true
    }
}

/// The row of choices above a held key; the finger's horizontal position picks one.
private final class AlternativesMenu {
    private let container = CALayer()
    private var cells: [(background: CALayer, glyph: CALayer, selectedGlyph: CALayer)] = []
    private let texts: [String]
    private var selectedIndex = 0
    private let palette: KeyboardPalette

    var selectedText: String { texts[selectedIndex] }

    init(key: PlacedKey, in view: UIView, palette: KeyboardPalette, artwork: KeyArtwork) {
        texts = key.heldAlternatives
        self.palette = palette
        let drawn = key.drawn.cgRect
        let cellSize = CGSize(width: max(drawn.width, 34), height: drawn.height + 6)
        let width = cellSize.width * CGFloat(texts.count) + 8
        container.frame = CGRect(
            x: drawn.midX - cellSize.width / 2 - 4, y: max(KeyPreview.margin, drawn.minY - cellSize.height - 12), width: width,
            height: cellSize.height + 8)
            .keptAcross(view.bounds)
        container.zPosition = LayerDepth.alternativesMenu.rawValue
        container.lookLikePopup(palette)
        for (index, text) in texts.enumerated() {
            let background = CALayer()
            background.frame = CGRect(x: 4 + CGFloat(index) * cellSize.width, y: 4, width: cellSize.width, height: cellSize.height)
            background.cornerRadius = 8
            let glyphs = [palette.glyph, palette.selectedGlyph].map { colour -> CALayer in
                let glyph = CALayer()
                glyph.show(artwork.picture(of: .text(text), onKey: key.role, colour: colour, placement: .alternative))
                glyph.position = CGPoint(x: cellSize.width / 2, y: cellSize.height / 2)
                background.addSublayer(glyph)
                return glyph
            }
            container.addSublayer(background)
            cells.append((background, glyphs[0], glyphs[1]))
        }
        view.layer.addSublayer(container)
        highlight()
    }

    func select(atX x: CGFloat) {
        let nearest = cells.indices.min { abs(cellMidX($0) - x) < abs(cellMidX($1) - x) } ?? 0
        guard nearest != selectedIndex else { return }
        selectedIndex = nearest
        withoutAnimation(highlight)
    }

    func remove() {
        container.removeFromSuperlayer()
    }

    private func cellMidX(_ index: Int) -> CGFloat {
        container.frame.minX + cells[index].background.frame.midX
    }

    private func highlight() {
        for (index, cell) in cells.enumerated() {
            let isSelected = index == selectedIndex
            cell.background.backgroundColor = isSelected ? UIColor(palette.selectedFace).cgColor : nil
            cell.glyph.isHidden = isSelected
            cell.selectedGlyph.isHidden = !isSelected
        }
    }
}
