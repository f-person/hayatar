import HayatarKeyboardCore
import SharedDefaults
import SwiftUI
import UIKit

/// Pages sideways through every theme, round and round: after the last comes the first.
struct ThemePager: UIViewRepresentable {
    let defaults: SharedDefaults
    @Binding var shown: Theme

    /// The settings are read here, when the screen opens: SwiftUI builds a link's destination long before.
    func makeUIView(context: Context) -> ThemeCarouselView {
        ThemeCarouselView(preferences: KeyboardPreferences(defaults), showing: shown)
    }

    func updateUIView(_ carousel: ThemeCarouselView, context: Context) {
        carousel.onShow = { shown = $0 }
        if carousel.shown != shown {
            carousel.show(shown)
        }
    }
}

/// Pages narrower than the screen, so the edges of the previous and the next theme show beside the one in the middle
/// and say that there is more to swipe to. It holds the pages around the one shown and moves them along the ring
/// of themes whenever a swipe comes to rest.
final class ThemeCarouselView: UIView, UIScrollViewDelegate {
    var onShow: ((Theme) -> Void)?
    private(set) var shown: Theme

    private let preferences: KeyboardPreferences
    private let scrollView = UIScrollView()
    private var pages: [(theme: Theme, view: ThemePageView)] = []
    private var laidOutSize = CGSize.zero
    /// Pages kept on each side of the one shown: a second swipe can start before the first has come to rest.
    private static let pagesEachSide = 2
    private static let gap: CGFloat = 10
    private static let peek: CGFloat = 14

    init(preferences: KeyboardPreferences, showing theme: Theme) {
        self.preferences = preferences
        shown = theme
        super.init(frame: .zero)
        scrollView.isPagingEnabled = true
        scrollView.clipsToBounds = false
        scrollView.showsHorizontalScrollIndicator = false
        scrollView.showsVerticalScrollIndicator = false
        scrollView.scrollsToTop = false
        scrollView.delegate = self
        addSubview(scrollView)
        show(theme)
    }

    required init?(coder: NSCoder) { fatalError("built in code") }

    func show(_ theme: Theme) {
        pages.forEach { $0.view.removeFromSuperview() }
        shown = theme
        var themes = [theme]
        for _ in 0..<Self.pagesEachSide {
            themes.insert(themes[0].preceding, at: 0)
            themes.append(themes[themes.count - 1].following)
        }
        pages = themes.map(page)
        laidOutSize = .zero
        setNeedsLayout()
    }

    private func page(for theme: Theme) -> (theme: Theme, view: ThemePageView) {
        let view = ThemePageView(preferences: preferences, theme: theme.keyboardTheme)
        scrollView.addSubview(view)
        return (theme, view)
    }

    /// From one page's left edge to the next page's.
    private var pageStride: CGFloat { bounds.width - 2 * Self.peek - Self.gap }
    private var restingOffset: CGFloat { pageStride * CGFloat(Self.pagesEachSide) }

    override func layoutSubviews() {
        super.layoutSubviews()
        guard bounds.size != laidOutSize, pageStride > 0 else { return }
        laidOutSize = bounds.size
        scrollView.frame = CGRect(x: (bounds.width - pageStride) / 2, y: 0, width: pageStride, height: bounds.height)
        scrollView.contentSize = CGSize(width: pageStride * CGFloat(pages.count), height: bounds.height)
        placePages()
        scrollView.contentOffset.x = restingOffset
    }

    private func placePages() {
        for (index, page) in pages.enumerated() {
            page.view.frame = CGRect(
                x: CGFloat(index) * pageStride + Self.gap / 2, y: 0, width: pageStride - Self.gap, height: bounds.height)
        }
    }

    /// The edges beside the middle page lie outside the scroll view; a swipe that starts there turns the page too.
    override func hitTest(_ point: CGPoint, with event: UIEvent?) -> UIView? {
        let hit = super.hitTest(point, with: event)
        return hit === self ? scrollView : hit
    }

    func scrollViewDidScroll(_ scrollView: UIScrollView) {
        guard laidOutSize != .zero else { return }
        let nearest = pages[min(max(Int((scrollView.contentOffset.x / pageStride).rounded()), 0), pages.count - 1)].theme
        if nearest != shown {
            shown = nearest
            onShow?(nearest)
        }
    }

    func scrollViewDidEndDecelerating(_ scrollView: UIScrollView) {
        bringShownPageToTheMiddle()
    }

    func scrollViewDidEndDragging(_ scrollView: UIScrollView, willDecelerate decelerate: Bool) {
        if !decelerate {
            bringShownPageToTheMiddle()
        }
    }

    private func bringShownPageToTheMiddle() {
        guard let shownIndex = pages.firstIndex(where: { $0.theme == shown }) else { return }
        for _ in 0..<abs(shownIndex - Self.pagesEachSide) {
            if shownIndex > Self.pagesEachSide {
                pages.removeFirst().view.removeFromSuperview()
                pages.append(page(for: pages[pages.count - 1].theme.following))
            } else {
                pages.removeLast().view.removeFromSuperview()
                pages.insert(page(for: pages[0].theme.preceding), at: 0)
            }
        }
        placePages()
        scrollView.contentOffset.x = restingOffset
    }
}
