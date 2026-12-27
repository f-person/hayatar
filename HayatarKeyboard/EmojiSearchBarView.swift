import HayatarKeyboardCore
import UIKit

/// In the band's place while the keys type an emoji search: the query, and under it the emoji it finds.
final class EmojiSearchBarView: UIView, UICollectionViewDataSource, UICollectionViewDelegate {
    var onChoose: ((EmojiPanelItem) -> Void)?

    static let nothingFound = "Արդյունք չկա"

    private let field = EmojiSearchFieldView(isEdited: true)
    var onEdit: ((DocumentContext) -> Void)? {
        get { field.onEdit }
        set { field.onEdit = newValue }
    }
    private let resultsLayout = UICollectionViewFlowLayout()
    private lazy var results = UICollectionView(frame: .zero, collectionViewLayout: resultsLayout)
    private let nothingFoundLabel = UILabel()
    private var items: [EmojiPanelItem] = []
    private var query = ""
    private lazy var painter = EmojiPainter(pointSize: EmojiPainter.largestPointSize, scale: traitCollection.displayScale)

    /// Points measured on iOS 27.2 (reference/keyboard/…/armenian/emoji/search-light.tsv). iOS draws a found emoji
    /// 38 pt across; here it is the 32 pt that `EmojiPainter` allows.
    enum Metrics {
        static let height = 97.0
        static let resultsTop: CGFloat = 56
        static let cell = CGSize(width: 53, height: 41)
        static let firstCellLeft: CGFloat = 3
    }

    override init(frame: CGRect) {
        super.init(frame: frame)
        backgroundColor = .allButClear
        addSubview(field)
        resultsLayout.scrollDirection = .horizontal
        resultsLayout.minimumLineSpacing = 0
        resultsLayout.minimumInteritemSpacing = 0
        resultsLayout.itemSize = Metrics.cell
        results.backgroundColor = .clear
        results.showsHorizontalScrollIndicator = false
        results.contentInset = UIEdgeInsets(top: 0, left: Metrics.firstCellLeft, bottom: 0, right: Metrics.firstCellLeft)
        results.dataSource = self
        results.delegate = self
        results.register(EmojiCell.self, forCellWithReuseIdentifier: EmojiCell.reuseIdentifier)
        addSubview(results)
        nothingFoundLabel.text = Self.nothingFound
        nothingFoundLabel.font = .systemFont(ofSize: 20)
        nothingFoundLabel.textAlignment = .center
        nothingFoundLabel.isHidden = true
        addSubview(nothingFoundLabel)
    }

    required init?(coder: NSCoder) { fatalError("built in code") }

    func apply(_ palette: KeyboardPalette) {
        field.apply(palette)
        nothingFoundLabel.textColor = UIColor(palette.emojiNothingFound)
    }

    /// `found` is what the query finds, or the emoji used lately while nothing is typed.
    func show(_ newQuery: DocumentContext, found: [EmojiPanelItem]) {
        query = newQuery.text
        field.show(newQuery)
        nothingFoundLabel.isHidden = !found.isEmpty || query.isEmpty
        guard found != items else { return }
        items = found
        results.reloadData()
        results.contentOffset.x = -results.contentInset.left
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        field.frame = CGRect(
            x: EmojiSearchFieldView.Metrics.left, y: EmojiSearchFieldView.Metrics.top,
            width: bounds.width - 2 * EmojiSearchFieldView.Metrics.left, height: EmojiSearchFieldView.Metrics.height)
        results.frame = CGRect(x: 0, y: Metrics.resultsTop, width: bounds.width, height: Metrics.cell.height)
        nothingFoundLabel.frame = results.frame
    }

    /// For the script that taps the simulator: the first emoji found.
    var drawnBoxes: [DrawnKeysReport.NamedBox] {
        layoutIfNeeded()
        results.layoutIfNeeded()
        return (0..<min(items.count, 8)).compactMap { index in
            results.layoutAttributesForItem(at: IndexPath(item: index, section: 0)).map { ("emoji-result\(index + 1)", results.convert($0.frame, to: self)) }
        }
    }

    func collectionView(_ collectionView: UICollectionView, numberOfItemsInSection section: Int) -> Int { items.count }

    func collectionView(_ collectionView: UICollectionView, cellForItemAt indexPath: IndexPath) -> UICollectionViewCell {
        let cell = collectionView.dequeueReusableCell(withReuseIdentifier: EmojiCell.reuseIdentifier, for: indexPath)
        (cell as? EmojiCell)?.show(items[indexPath.item], painter: painter)
        return cell
    }

    func collectionView(_ collectionView: UICollectionView, didSelectItemAt indexPath: IndexPath) {
        onChoose?(items[indexPath.item])
    }
}
