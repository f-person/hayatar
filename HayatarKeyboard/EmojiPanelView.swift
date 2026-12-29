import CoreText
import HayatarKeyboardCore
import UIKit

/// The emoji in place of the keys: a search field, the emoji by section in rows that scroll sideways, and a bar
/// with the key for the letters, the sections and delete.
final class EmojiPanelView: UIView, UICollectionViewDataSource, UICollectionViewDelegateFlowLayout {
    var onChoose: ((EmojiPanelItem) -> Void)?
    /// What its search field, its key for the letters and its delete key do, as the typing session takes them.
    var onEvent: ((KeyEvent) -> Void)?
    var onClearRecent: (() -> Void)?
    /// For the script that taps the simulator: `drawnBoxes` gained or lost a box with no change of the keyboard's state.
    var onDrawnBoxesChange: (() -> Void)?

    private var sections: [EmojiPanelSection.Content] = []
    /// Where each section's emoji begin and end in the grid's content; nil for a section without emoji.
    private var sectionSpans: [ClosedRange<CGFloat>?] = []
    private var shownSectionIndex: Int?
    private var palette = KeyboardPalette(theme: .standard, appearance: .light)

    private let searchField = EmojiSearchFieldView(isEdited: false)
    private let titles = UIView()
    private var titleLabels: [UILabel] = []
    private let gridLayout = UICollectionViewFlowLayout()
    private lazy var grid = UICollectionView(frame: .zero, collectionViewLayout: gridLayout)
    private let lettersButton = UIButton(type: .system)
    private let deleteButton = UIButton(type: .system)
    private var sectionButtons: [UIButton] = []
    private let shownSectionDisk = UIView()
    private let sectionStrip = UIView()
    private var skinToneMenu: EmojiSkinToneMenu?
    private var recentMenu: EmojiRecentMenu?
    private var wholeTitleWidths: [CGFloat] = []
    private lazy var painter = EmojiPainter(pointSize: Metrics.emojiPointSize, scale: traitCollection.displayScale)

    /// Points measured on iOS 27.2's emoji keyboard (reference/keyboard/…/armenian/emoji/panel-light.tsv). iOS has
    /// its key for the letters under the keyboard, where an extension cannot draw; here it leads the bar.
    enum Metrics {
        /// From the top of the search field's band to the bottom of the bar, with iOS's five rows.
        static let heightInPortrait = 330.0
        static let searchBandHeight: CGFloat = 53
        static let titleHeight: CGFloat = 30
        /// A title begins this far right of its section's first key, and stays this far from the panel's edge
        /// while its section is under it.
        static let titleRightOfFirstKey: CGFloat = 2
        static let leastTitleLeft: CGFloat = 16
        static let roomBetweenTitles: CGFloat = 8
        /// Where a section's first key comes to rest when its icon is tapped.
        static let firstKeyLeftOfATappedSection: CGFloat = 14
        static let cell = CGSize(width: 46, height: 38.67)
        static let keySide: CGFloat = 32
        static let firstKeyLeft: CGFloat = 10
        static let keyInsetInCell = (cell.width - keySide) / 2
        static let roomBetweenSections: CGFloat = 14
        static let barHeight: CGFloat = 57
        static let barKeysMiddle: CGFloat = 19
        static let deleteKeyWidth: CGFloat = 49.3
        static let lettersKeyWidth: CGFloat = 56
        static let shownSectionDiskSide: CGFloat = 30
        /// Draws a round face 29.33 pt across, as iOS's are.
        static let emojiPointSize: CGFloat = 29.33
    }

    override init(frame: CGRect) {
        super.init(frame: frame)
        backgroundColor = .allButClear

        searchField.addGestureRecognizer(UITapGestureRecognizer(target: self, action: #selector(openSearch)))
        addSubview(searchField)

        titles.clipsToBounds = true
        titles.isUserInteractionEnabled = false
        addSubview(titles)
        for section in EmojiPanelSection.all {
            let label = UILabel()
            label.font = .systemFont(ofSize: 12.5, weight: .semibold)
            label.text = section.title
            label.lineBreakMode = .byTruncatingTail
            label.sizeToFit()
            wholeTitleWidths.append(label.bounds.width)
            titleLabels.append(label)
            titles.addSubview(label)
        }

        gridLayout.scrollDirection = .horizontal
        gridLayout.minimumLineSpacing = 0
        gridLayout.minimumInteritemSpacing = 0
        gridLayout.itemSize = Metrics.cell
        grid.backgroundColor = .clear
        grid.showsHorizontalScrollIndicator = false
        grid.contentInset = UIEdgeInsets(top: 0, left: Metrics.firstKeyLeft - Metrics.keyInsetInCell, bottom: 0, right: 0)
        grid.dataSource = self
        grid.delegate = self
        grid.register(EmojiCell.self, forCellWithReuseIdentifier: EmojiCell.reuseIdentifier)
        let hold = UILongPressGestureRecognizer(target: self, action: #selector(held))
        hold.minimumPressDuration = TypingTiming.heldAlternativesDelay
        grid.addGestureRecognizer(hold)
        addSubview(grid)

        shownSectionDisk.layer.cornerRadius = Metrics.shownSectionDiskSide / 2
        shownSectionDisk.isUserInteractionEnabled = false
        addSubview(shownSectionDisk)
        lettersButton.setTitle("ԱԲԳ", for: .normal)
        lettersButton.titleLabel?.font = .systemFont(ofSize: 16)
        lettersButton.addTarget(self, action: #selector(close), for: .touchUpInside)
        addSubview(lettersButton)
        let symbolSize = UIImage.SymbolConfiguration(pointSize: 15, weight: .regular)
        for (index, section) in EmojiPanelSection.all.enumerated() {
            let button = UIButton(type: .system)
            button.setImage(UIImage(systemName: section.symbolName, withConfiguration: symbolSize), for: .normal)
            button.accessibilityLabel = section.title
            button.isUserInteractionEnabled = false
            sectionButtons.append(button)
            addSubview(button)
        }
        let slide = UILongPressGestureRecognizer(target: self, action: #selector(fingerOnSections))
        slide.minimumPressDuration = 0
        slide.allowableMovement = .greatestFiniteMagnitude
        sectionStrip.addGestureRecognizer(slide)
        addSubview(sectionStrip)
        deleteButton.setImage(UIImage(systemName: "delete.left", withConfiguration: UIImage.SymbolConfiguration(pointSize: 18, weight: .regular)), for: .normal)
        deleteButton.addTarget(self, action: #selector(deleteDown), for: .touchDown)
        deleteButton.addTarget(self, action: #selector(deleteUp), for: [.touchUpInside, .touchUpOutside, .touchCancel])
        addSubview(deleteButton)
        apply(palette)
    }

    required init?(coder: NSCoder) { fatalError("built in code") }

    /// `scrollOffset` is where an earlier panel was left, as `scrollOffset` gave it; nil starts at the first emoji.
    func show(_ newSections: [EmojiPanelSection.Content], scrollOffset: CGFloat?) {
        sections = newSections
        shownSectionIndex = nil
        grid.reloadData()
        setNeedsLayout()
        layoutIfNeeded()
        if let scrollOffset {
            grid.contentOffset.x = min(scrollOffset, furthestScrollOffset)
            followScroll()
        } else {
            scroll(toSection: sections.firstIndex { !$0.items.isEmpty } ?? 0)
        }
    }

    var scrollOffset: CGFloat { grid.contentOffset.x }

    /// What the search was left with, shown in the field; empty shows the field's placeholder.
    func show(query: DocumentContext) {
        searchField.show(query)
    }

    func apply(_ newPalette: KeyboardPalette) {
        palette = newPalette
        searchField.apply(palette)
        titleLabels.forEach { $0.textColor = UIColor(palette.emojiSectionTitle) }
        lettersButton.tintColor = UIColor(palette.emojiBarKey)
        deleteButton.tintColor = UIColor(palette.emojiBarKey)
        shownSectionDisk.backgroundColor = UIColor(palette.emojiShownSectionDisk)
        tintSectionButtons()
    }

    private func tintSectionButtons() {
        for (index, button) in sectionButtons.enumerated() {
            button.tintColor = UIColor(index == shownSectionIndex ? palette.emojiShownSectionIcon : palette.emojiSectionIcon)
        }
    }

    // MARK: Layout

    override func layoutSubviews() {
        super.layoutSubviews()
        searchField.frame = CGRect(
            x: EmojiSearchFieldView.Metrics.left, y: EmojiSearchFieldView.Metrics.top,
            width: bounds.width - 2 * EmojiSearchFieldView.Metrics.left, height: EmojiSearchFieldView.Metrics.height)
        titles.frame = CGRect(x: 0, y: Metrics.searchBandHeight, width: bounds.width, height: Metrics.titleHeight)
        let barTop = bounds.height - Metrics.barHeight
        let rowsTop = titles.frame.maxY - (Metrics.cell.height - Metrics.keySide) / 2
        let rows = max(1, floor((barTop - rowsTop + 0.5) / Metrics.cell.height))
        grid.frame = CGRect(x: 0, y: rowsTop, width: bounds.width, height: rows * Metrics.cell.height)

        let barMiddle = barTop + Metrics.barKeysMiddle
        func barKey(from left: CGFloat, width: CGFloat) -> CGRect {
            CGRect(x: left, y: barMiddle - 20, width: width, height: 40)
        }
        lettersButton.frame = barKey(from: 0, width: Metrics.lettersKeyWidth)
        deleteButton.frame = barKey(from: bounds.width - Metrics.deleteKeyWidth, width: Metrics.deleteKeyWidth)
        let sectionWidth = (deleteButton.frame.minX - lettersButton.frame.maxX) / CGFloat(max(1, sectionButtons.count))
        for (index, button) in sectionButtons.enumerated() {
            button.frame = barKey(from: lettersButton.frame.maxX + CGFloat(index) * sectionWidth, width: sectionWidth)
        }
        sectionStrip.frame = barKey(from: lettersButton.frame.maxX, width: deleteButton.frame.minX - lettersButton.frame.maxX)
        grid.layoutIfNeeded()
        sectionSpans = sections.indices.map { index in
            guard let first = grid.layoutAttributesForItem(at: IndexPath(item: 0, section: index)),
                  let last = grid.layoutAttributesForItem(at: IndexPath(item: sections[index].items.count - 1, section: index)),
                  !sections[index].items.isEmpty else { return nil }
            return first.frame.minX...last.frame.maxX
        }
        for (index, span) in sectionSpans.enumerated() {
            guard let span, titleLabels.indices.contains(index) else { continue }
            let keysWidth = span.upperBound - span.lowerBound - 2 * Metrics.keyInsetInCell
            titleLabels[index].bounds.size.width = min(wholeTitleWidths[index], keysWidth - Metrics.titleRightOfFirstKey)
        }
        shownSectionIndex = nil
        followScroll()
    }

    private var furthestScrollOffset: CGFloat {
        max(-grid.contentInset.left, grid.contentSize.width - grid.bounds.width)
    }

    private func scroll(toSection index: Int) {
        guard sectionSpans.indices.contains(index), let span = sectionSpans[index] else { return }
        let offset = span.lowerBound + Metrics.keyInsetInCell - Metrics.firstKeyLeftOfATappedSection
        grid.contentOffset.x = min(max(offset, -grid.contentInset.left), furthestScrollOffset)
        followScroll()
    }

    /// As iOS: every section has its title over its first key; the title of the section under the panel's left
    /// edge stays at that edge until the section's end pushes it out.
    private func followScroll() {
        let offset = grid.contentOffset.x
        for (index, label) in titleLabels.enumerated() {
            guard sectionSpans.indices.contains(index), let span = sectionSpans[index] else {
                label.isHidden = true
                continue
            }
            let overFirstKey = span.lowerBound + Metrics.keyInsetInCell + Metrics.titleRightOfFirstKey - offset
            let beforeSectionEnd = span.upperBound - offset - Metrics.roomBetweenTitles - label.bounds.width
            label.isHidden = false
            // Recorded: 12 pt with the panel at its start, where the first key rests at 10 pt; 16 pt once scrolled.
            let isOverItsFirstKey = overFirstKey >= Metrics.firstKeyLeft + Metrics.titleRightOfFirstKey
            label.frame.origin = CGPoint(
                x: isOverItsFirstKey ? overFirstKey : min(Metrics.leastTitleLeft, beforeSectionEnd),
                y: (Metrics.titleHeight - label.bounds.height) / 2)
        }
        let leftEdge = offset + grid.contentInset.left + Metrics.cell.width / 2
        let index = sectionSpans.lastIndex { $0.map { $0.lowerBound <= leftEdge } ?? false } ?? sectionSpans.firstIndex { $0 != nil }
        guard index != shownSectionIndex else { return }
        shownSectionIndex = index
        shownSectionDisk.isHidden = index == nil
        if let index, sectionButtons.indices.contains(index) {
            shownSectionDisk.bounds.size = CGSize(width: Metrics.shownSectionDiskSide, height: Metrics.shownSectionDiskSide)
            shownSectionDisk.center = sectionButtons[index].center
        }
        tintSectionButtons()
    }

    /// For the script that taps the simulator: the search field, the bar's keys and the first emoji in view.
    var drawnBoxes: [DrawnKeysReport.NamedBox] {
        layoutIfNeeded()
        let cells = grid.indexPathsForVisibleItems.compactMap { grid.layoutAttributesForItem(at: $0)?.frame }
            .sorted { ($0.minX, $0.minY) < ($1.minX, $1.minY) }.prefix(10)
        return [("emoji-search", searchField.frame), ("emoji-letters", lettersButton.frame), ("emoji-delete", deleteButton.frame)]
            + (recentMenu.map { [("emoji-clear-recent", $0.clearBox)] } ?? [])
            + sectionButtons.enumerated().map { ("emoji-category\($0.offset + 1)", $0.element.frame) }
            + cells.enumerated().map { ("emoji-cell\($0.offset + 1)", grid.convert($0.element, to: self)) }
    }

    // MARK: Grid

    func numberOfSections(in collectionView: UICollectionView) -> Int { sections.count }

    func collectionView(_ collectionView: UICollectionView, numberOfItemsInSection section: Int) -> Int {
        sections[section].items.count
    }

    func collectionView(_ collectionView: UICollectionView, cellForItemAt indexPath: IndexPath) -> UICollectionViewCell {
        let cell = collectionView.dequeueReusableCell(withReuseIdentifier: EmojiCell.reuseIdentifier, for: indexPath)
        (cell as? EmojiCell)?.show(sections[indexPath.section].items[indexPath.item], painter: painter)
        return cell
    }

    func collectionView(_ collectionView: UICollectionView, layout: UICollectionViewLayout, insetForSectionAt section: Int) -> UIEdgeInsets {
        UIEdgeInsets(top: 0, left: 0, bottom: 0, right: sections[section].items.isEmpty ? 0 : Metrics.roomBetweenSections)
    }

    func collectionView(_ collectionView: UICollectionView, didSelectItemAt indexPath: IndexPath) {
        onChoose?(sections[indexPath.section].items[indexPath.item])
    }

    func scrollViewDidScroll(_ scrollView: UIScrollView) {
        followScroll()
    }

    // MARK: Actions

    @objc private func openSearch() { onEvent?(.emojiSearchOpened) }

    @objc private func close() { onEvent?(.emojiPanelClosed) }

    /// As iOS: a touch on a section's picture shows that section, and a finger sliding along the pictures shows each
    /// section it comes over.
    @objc private func fingerOnSections(_ recognizer: UILongPressGestureRecognizer) {
        guard recognizer.state == .began || recognizer.state == .changed, !sectionButtons.isEmpty else { return }
        let sectionWidth = sectionStrip.bounds.width / CGFloat(sectionButtons.count)
        let index = min(max(Int(recognizer.location(in: sectionStrip).x / sectionWidth), 0), sectionButtons.count - 1)
        guard recognizer.state == .began || index != sectionUnderFinger else { return }
        sectionUnderFinger = index
        scroll(toSection: index)
    }

    private var sectionUnderFinger: Int?

    private var isDeleteDown = false

    @objc private func deleteDown() {
        isDeleteDown = true
        onEvent?(.pressed(.delete, at: .zero))
    }

    @objc private func deleteUp() {
        guard isDeleteDown else { return }
        isDeleteDown = false
        onEvent?(.released(.delete))
    }

    /// As on iOS: holding an emoji that has skin tones opens their menu, which stays when the finger lifts off it.
    @objc private func held(_ recognizer: UILongPressGestureRecognizer) {
        switch recognizer.state {
        case .began:
            let place = recognizer.location(in: grid)
            let recent = sections.firstIndex { $0.section == .recent }
            let isAmongRecent = recent.flatMap { sectionSpans[$0] }?.contains(place.x) == true
            guard let indexPath = grid.indexPathForItem(at: place), let cell = grid.cellForItem(at: indexPath),
                  case let item = sections[indexPath.section].items[indexPath.item], !item.emoji.skinTones.isEmpty else {
                if isAmongRecent { showRecentMenu(.aboveFinger(recognizer.location(in: self))) }
                return
            }
            let key = convert(cell.bounds, from: cell)
            let menu = EmojiSkinToneMenu(item: item, over: key, in: bounds, palette: palette, painter: painter)
            menu.onChoose = { [weak self] chosen in self?.chooseSkinTone(chosen, for: item) }
            skinToneMenu?.removeFromSuperview()
            skinToneMenu = menu
            addSubview(menu)
            if isAmongRecent { showRecentMenu(.belowKeyWithSkinTones(key)) }
        case .changed:
            skinToneMenu?.fingerMoved(to: recognizer.location(in: skinToneMenu))
        case .ended:
            skinToneMenu?.fingerLifted(at: recognizer.location(in: skinToneMenu))
        default:
            break
        }
    }

    private func showRecentMenu(_ place: EmojiRecentMenu.Place) {
        let menu = EmojiRecentMenu(place, in: bounds, palette: palette)
        menu.onClose = { [weak self] clearsRecent in
            self?.skinToneMenu?.removeFromSuperview()
            self?.skinToneMenu = nil
            self?.closeRecentMenu()
            if clearsRecent { self?.onClearRecent?() }
        }
        recentMenu?.removeFromSuperview()
        recentMenu = menu
        addSubview(menu)
        onDrawnBoxesChange?()
    }

    private func closeRecentMenu() {
        guard let recentMenu else { return }
        recentMenu.removeFromSuperview()
        self.recentMenu = nil
        onDrawnBoxesChange?()
    }

    /// Nil closes the menu with nothing chosen.
    private func chooseSkinTone(_ chosen: EmojiPanelItem?, for item: EmojiPanelItem) {
        skinToneMenu?.removeFromSuperview()
        skinToneMenu = nil
        closeRecentMenu()
        guard let chosen else { return }
        onChoose?(chosen)
        for sectionIndex in sections.indices where sections[sectionIndex].section != .recent {
            guard let itemIndex = sections[sectionIndex].items.firstIndex(of: item) else { continue }
            sections[sectionIndex].items[itemIndex] = chosen
            grid.reloadItems(at: [IndexPath(item: itemIndex, section: sectionIndex)])
        }
    }
}

final class EmojiCell: UICollectionViewCell {
    static let reuseIdentifier = "emoji"
    private let picture = CALayer()

    override init(frame: CGRect) {
        super.init(frame: frame)
        picture.contentsGravity = .center
        contentView.layer.addSublayer(picture)
        isAccessibilityElement = true
        accessibilityTraits = .keyboardKey
    }

    required init?(coder: NSCoder) { fatalError("built in code") }

    func show(_ item: EmojiPanelItem, painter: EmojiPainter) {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        let image = painter.picture(of: item.form)
        picture.contents = image?.cgImage
        picture.contentsScale = image?.scale ?? 1
        picture.frame = contentView.bounds
        CATransaction.commit()
        accessibilityLabel = item.emoji.name
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        picture.frame = contentView.bounds
        CATransaction.commit()
    }
}

/// Draws emoji for the cells that show them, with a font of its own that it renews as it goes.
///
/// Measured on the simulator: a font keeps a decoded picture of every emoji it has drawn, about 47 KB each at 32 pt,
/// for as long as the font lives, and the system's own emoji font lives as long as the keyboard: a look through
/// every emoji left 121 MB. With a font read apart from the system's and renewed, the same look stays at 32 MB.
final class EmojiPainter {
    /// The emoji font holds pictures of 96 pixels and, next, of 160, and scales down from the next one up: at three
    /// pixels a point anything above 32 pt costs 2.8 times the memory.
    static let largestPointSize: CGFloat = 32

    private var font: CTFont?
    private var picturesDrawnWithFont = 0
    private let pointSize: CGFloat
    private let scale: CGFloat

    private static let picturesBeforeANewFont = 150

    init(pointSize: CGFloat, scale: CGFloat) {
        self.pointSize = min(pointSize, Self.largestPointSize)
        self.scale = scale
    }

    func picture(of emoji: String) -> UIImage? {
        if picturesDrawnWithFont >= Self.picturesBeforeANewFont {
            picturesDrawnWithFont = 0
            font = nil
        }
        picturesDrawnWithFont += 1
        let font = font ?? Self.privateFont(pointSize: pointSize)
        self.font = font
        // The line holds the font; left to the run loop's pool it would outlive the font's renewal.
        return autoreleasepool { draw(emoji, with: font) }
    }

    /// Read from the system font's file, so that the pictures it keeps go when it does.
    private static func privateFont(pointSize: CGFloat) -> CTFont {
        let shared = CTFontCreateWithName("AppleColorEmoji" as CFString, pointSize, nil)
        guard let file = CTFontCopyAttribute(shared, kCTFontURLAttribute) as? URL,
              let provider = CGDataProvider(url: file as CFURL), let graphicsFont = CGFont(provider) else { return shared }
        return CTFontCreateWithGraphicsFont(graphicsFont, pointSize, nil, nil)
    }

    private func draw(_ emoji: String, with font: CTFont) -> UIImage? {
        let line = CTLineCreateWithAttributedString(
            NSAttributedString(string: emoji, attributes: [NSAttributedString.Key(kCTFontAttributeName as String): font]))
        var ascent: CGFloat = 0
        var descent: CGFloat = 0
        let width = CGFloat(CTLineGetTypographicBounds(line, &ascent, &descent, nil))
        let size = CGSize(width: ceil(width), height: ceil(ascent + descent))
        guard size.width > 0, size.height > 0 else { return nil }
        let format = UIGraphicsImageRendererFormat()
        format.scale = scale
        return UIGraphicsImageRenderer(size: size, format: format).image { rendererContext in
            let context = rendererContext.cgContext
            context.translateBy(x: 0, y: size.height)
            context.scaleBy(x: 1, y: -1)
            context.textMatrix = .identity
            context.textPosition = CGPoint(x: (size.width - width) / 2, y: descent)
            CTLineDraw(line, context)
        }
    }
}

/// The emoji search's field, a text field of iOS. In the panel it shows what the search was left with and a tap on
/// it opens the search. In the search's bar it is the field being edited: it shows what the keys type, and reports
/// what its own touches, clear button and edit menu change.
final class EmojiSearchFieldView: UIView, UITextFieldDelegate {
    static let placeholder = "Փնտրել"

    /// The query after the field changed it itself.
    var onEdit: ((DocumentContext) -> Void)?

    /// Points measured on iOS 27.2 (reference/keyboard/…/armenian/emoji/panel-light.tsv).
    enum Metrics {
        static let left: CGFloat = 9
        static let top: CGFloat = 10
        static let height: CGFloat = 40
        static let cornerRadius: CGFloat = 13
        static let magnifierLeft: CGFloat = 20
        static let magnifierSide: CGFloat = 16.33
        static let textLeft: CGFloat = 46
        static let textRight: CGFloat = 6
    }

    private let magnifier = UIImageView(image: UIImage(systemName: "magnifyingglass", withConfiguration: UIImage.SymbolConfiguration(pointSize: 15, weight: .regular)))
    private let text = EmojiQueryTextField()
    private let isEdited: Bool
    private var palette = KeyboardPalette(theme: .standard, appearance: .light)
    private var query = DocumentContext()
    private var isShowingQuery = false

    init(isEdited: Bool) {
        self.isEdited = isEdited
        super.init(frame: .zero)
        layer.cornerRadius = Metrics.cornerRadius
        layer.cornerCurve = .continuous
        magnifier.contentMode = .center
        addSubview(magnifier)
        text.font = .systemFont(ofSize: 17)
        text.autocorrectionType = .no
        text.spellCheckingType = .no
        text.autocapitalizationType = .none
        // The keyboard is already up: the field asks iOS for none of its own.
        text.inputView = UIView()
        text.isUserInteractionEnabled = isEdited
        text.clearButtonMode = isEdited ? .whileEditing : .never
        text.delegate = self
        text.addTarget(self, action: #selector(fieldChanged), for: .editingChanged)
        addSubview(text)
        isAccessibilityElement = !isEdited
        accessibilityTraits = .searchField
        accessibilityLabel = Self.placeholder
        apply(palette)
    }

    required init?(coder: NSCoder) { fatalError("built in code") }

    func apply(_ newPalette: KeyboardPalette) {
        palette = newPalette
        backgroundColor = UIColor(palette.emojiSearchField)
        magnifier.tintColor = UIColor(palette.emojiSearchPlaceholder)
        text.textColor = UIColor(palette.emojiSearchText)
        text.tintColor = UIColor(palette.emojiSearchCaret)
        text.attributedPlaceholder = NSAttributedString(
            string: Self.placeholder, attributes: [.foregroundColor: UIColor(palette.emojiSearchPlaceholder)])
    }

    func show(_ newQuery: DocumentContext) {
        query = newQuery
        accessibilityValue = query.text
        isShowingQuery = true
        defer { isShowingQuery = false }
        if text.text != query.text {
            text.text = query.text
        }
        guard isEdited, editedQuery != query,
              let start = text.position(from: text.beginningOfDocument, offset: query.beforeCaret.utf16.count),
              let end = text.position(from: start, offset: query.selected.utf16.count) else { return }
        text.selectedTextRange = text.textRange(from: start, to: end)
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        magnifier.frame = CGRect(x: Metrics.magnifierLeft, y: 0, width: Metrics.magnifierSide, height: bounds.height)
        text.frame = CGRect(x: Metrics.textLeft, y: 0, width: bounds.width - Metrics.textLeft - Metrics.textRight, height: bounds.height)
    }

    override func didMoveToWindow() {
        super.didMoveToWindow()
        guard isEdited, window != nil else { return }
        text.becomeFirstResponder()
        show(query)
    }

    func textFieldDidChangeSelection(_ textField: UITextField) {
        fieldChanged()
    }

    @objc private func fieldChanged() {
        guard !isShowingQuery else { return }
        let edited = editedQuery
        guard edited != query else { return }
        query = edited
        onEdit?(edited)
    }

    private var editedQuery: DocumentContext {
        let whole = (text.text ?? "") as NSString
        guard let selection = text.selectedTextRange else { return DocumentContext(beforeCaret: whole as String) }
        let start = text.offset(from: text.beginningOfDocument, to: selection.start)
        let end = text.offset(from: text.beginningOfDocument, to: selection.end)
        return DocumentContext(
            beforeCaret: whole.substring(to: start), selected: whole.substring(with: NSRange(location: start, length: end - start)),
            afterCaret: whole.substring(from: end))
    }
}

/// Its edit menu offers what a query can use; iOS's other entries open screens a keyboard cannot show.
private final class EmojiQueryTextField: UITextField {
    override func canPerformAction(_ action: Selector, withSender sender: Any?) -> Bool {
        let offered = [#selector(cut(_:)), #selector(copy(_:)), #selector(paste(_:)), #selector(select(_:)), #selector(selectAll(_:))]
        return offered.contains(action) && super.canPerformAction(action, withSender: sender)
    }
}

/// «Մաքրել» in a bubble at a held place among the emoji used lately. Like the skin tones' menu it stays when the
/// finger lifts: a tap on it clears them, a tap anywhere else closes it. Alone it covers its superview to take those
/// taps; under a held emoji's skin tones it leaves them to that menu, which closes both.
final class EmojiRecentMenu: UIView {
    static let clear = "Մաքրել"

    var onClose: ((_ clearsRecent: Bool) -> Void)?

    enum Place {
        case aboveFinger(CGPoint)
        /// The key's box; its skin tones show above it.
        case belowKeyWithSkinTones(CGRect)
    }

    private let takesTapsElsewhere: Bool

    private let bubble = UIView()

    private enum Metrics {
        static let height: CGFloat = 44
        static let sidePadding: CGFloat = 18
        static let aboveFinger: CGFloat = 28
        static let belowKey: CGFloat = 8
    }

    init(_ place: Place, in container: CGRect, palette: KeyboardPalette) {
        let middle: CGFloat, top: CGFloat
        switch place {
        case .aboveFinger(let finger):
            takesTapsElsewhere = true
            (middle, top) = (finger.x, finger.y - Metrics.aboveFinger - Metrics.height)
        case .belowKeyWithSkinTones(let key):
            takesTapsElsewhere = false
            (middle, top) = (key.midX, key.maxY + Metrics.belowKey)
        }
        super.init(frame: container)
        backgroundColor = .allButClear
        let label = UILabel()
        label.text = Self.clear
        label.font = .systemFont(ofSize: 17)
        label.textColor = UIColor(palette.glyph)
        label.sizeToFit()
        let width = label.bounds.width + 2 * Metrics.sidePadding
        bubble.frame = CGRect(
            x: min(max(middle - width / 2, 4), container.width - width - 4),
            y: min(max(2, top), container.height - Metrics.height - 2), width: width, height: Metrics.height)
        bubble.backgroundColor = UIColor(palette.popupFace)
        bubble.layer.cornerRadius = 12
        bubble.layer.shadowColor = UIColor(palette.popupShadow).cgColor
        bubble.layer.shadowOpacity = 0.25
        bubble.layer.shadowRadius = 6
        bubble.layer.shadowOffset = CGSize(width: 0, height: 2)
        bubble.isAccessibilityElement = true
        bubble.accessibilityTraits = .button
        bubble.accessibilityLabel = Self.clear
        addSubview(bubble)
        label.center = CGPoint(x: width / 2, y: Metrics.height / 2)
        bubble.addSubview(label)
        addGestureRecognizer(UITapGestureRecognizer(target: self, action: #selector(tapped)))
    }

    required init?(coder: NSCoder) { fatalError("built in code") }

    var clearBox: CGRect { bubble.frame }

    override func point(inside point: CGPoint, with event: UIEvent?) -> Bool {
        takesTapsElsewhere || bubble.frame.contains(point)
    }

    @objc private func tapped(_ recognizer: UITapGestureRecognizer) {
        onClose?(bubble.frame.contains(recognizer.location(in: self)))
    }
}

/// The plain emoji and its skin tones in a bar above a held emoji. As on iOS it stays when the finger lifts off
/// it: a tap on a tone then chooses it, a tap anywhere else closes it. It covers its superview to take those taps.
final class EmojiSkinToneMenu: UIView {
    /// The chosen form, or nil when the menu was closed without one.
    var onChoose: ((EmojiPanelItem?) -> Void)?

    private let item: EmojiPanelItem
    private let forms: [String]
    private let bar = UIView()
    private let options: [UIImageView]
    private let highlight = UIView()
    private var highlightedIndex: Int?

    /// Points measured on iOS 27.2 (reference/keyboard/…/armenian/emoji/tones-menu-light.tsv).
    private enum Metrics {
        static let optionPitch: CGFloat = 44
        static let barHeight: CGFloat = 57.33
        static let barAboveKey: CGFloat = 16.67
        static let sidePadding: CGFloat = 11.5
        static let highlightSide: CGFloat = 38
    }

    init(item: EmojiPanelItem, over cell: CGRect, in container: CGRect, palette: KeyboardPalette, painter: EmojiPainter) {
        self.item = item
        forms = [item.emoji.text] + item.emoji.skinTones
        options = forms.map { form in
            let option = UIImageView(image: painter.picture(of: form))
            option.contentMode = .center
            return option
        }
        highlightedIndex = forms.firstIndex(of: item.form)
        super.init(frame: container)
        backgroundColor = .allButClear

        let width = Metrics.optionPitch * CGFloat(forms.count) + 2 * Metrics.sidePadding
        bar.frame = CGRect(
            x: min(max(cell.midX - width / 2, 2), container.width - width - 2),
            y: max(2, cell.minY - Metrics.barAboveKey - Metrics.barHeight), width: width, height: Metrics.barHeight)
        bar.backgroundColor = UIColor(palette.popupFace)
        bar.layer.cornerRadius = 12
        bar.layer.shadowColor = UIColor(palette.popupShadow).cgColor
        bar.layer.shadowOpacity = 0.25
        bar.layer.shadowRadius = 6
        bar.layer.shadowOffset = CGSize(width: 0, height: 2)
        addSubview(bar)
        highlight.backgroundColor = UIColor(palette.selectedFace)
        highlight.layer.cornerRadius = 8
        bar.addSubview(highlight)
        for (index, option) in options.enumerated() {
            option.frame = CGRect(x: Metrics.sidePadding + CGFloat(index) * Metrics.optionPitch, y: 0, width: Metrics.optionPitch, height: Metrics.barHeight)
            bar.addSubview(option)
        }
        showHighlight()
        addGestureRecognizer(UITapGestureRecognizer(target: self, action: #selector(tapped)))
    }

    required init?(coder: NSCoder) { fatalError("built in code") }

    /// The finger that opened the menu, still down, at `point` in the menu.
    func fingerMoved(to point: CGPoint) {
        guard let index = optionIndex(at: point), index != highlightedIndex else { return }
        highlightedIndex = index
        showHighlight()
    }

    /// The finger that opened the menu lifted: on a tone it chooses it, elsewhere the menu stays.
    func fingerLifted(at point: CGPoint) {
        guard let index = optionIndex(at: point) else { return }
        onChoose?(EmojiPanelItem(emoji: item.emoji, form: forms[index]))
    }

    @objc private func tapped(_ recognizer: UITapGestureRecognizer) {
        onChoose?(optionIndex(at: recognizer.location(in: self)).map { EmojiPanelItem(emoji: item.emoji, form: forms[$0]) })
    }

    private func optionIndex(at point: CGPoint) -> Int? {
        guard bar.frame.contains(point) else { return nil }
        return options.indices.min { abs(bar.frame.minX + options[$0].frame.midX - point.x) < abs(bar.frame.minX + options[$1].frame.midX - point.x) }
    }

    private func showHighlight() {
        highlight.isHidden = highlightedIndex == nil
        guard let highlightedIndex else { return }
        highlight.bounds.size = CGSize(width: Metrics.highlightSide, height: Metrics.highlightSide)
        highlight.center = options[highlightedIndex].center
    }
}
