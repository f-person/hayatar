import HayatarKeyboardCore
import UIKit

/// Pages sideways through a ring of pages, round and round: after the last comes the first. Pages are narrower than
/// the screen, so the edges of the previous and the next one show beside the one in the middle and say that there is
/// more to swipe to. It holds the pages of a `PageWindow` and moves them along the ring whenever a swipe comes to rest.
final class PageCarouselView: UIView, UIScrollViewDelegate {
    var onShow: ((Int) -> Void)?
    /// The ring's page in the middle of the screen.
    private(set) var shownPage: Int

    private var heldPages: PageWindow
    private var makePage: (Int) -> UIView
    private let scrollView = UIScrollView()
    /// One view per slot of the heldPages, from the left.
    private var pageViews: [UIView] = []
    private var shownSlot: Int
    private var laidOutSize = CGSize.zero
    private static let pagesEachSide = 2
    private static let gap: CGFloat = 10
    private static let peek: CGFloat = 14

    /// `makePage` builds one of the ring's pages, 0 to `pageCount` less one.
    init(pageCount: Int, showing page: Int, makePage: @escaping (Int) -> UIView) {
        heldPages = PageWindow(ring: PageRing(pageCount: pageCount), showing: page, pagesEachSide: Self.pagesEachSide)
        self.makePage = makePage
        shownPage = page
        shownSlot = heldPages.middleSlot
        super.init(frame: .zero)
        scrollView.isPagingEnabled = true
        scrollView.clipsToBounds = false
        scrollView.showsHorizontalScrollIndicator = false
        scrollView.showsVerticalScrollIndicator = false
        scrollView.scrollsToTop = false
        scrollView.delegate = self
        addSubview(scrollView)
        show(page)
    }

    required init?(coder: NSCoder) { fatalError("built in code") }

    func show(_ page: Int) {
        pageViews.forEach { $0.removeFromSuperview() }
        heldPages = PageWindow(ring: heldPages.ring, showing: page, pagesEachSide: Self.pagesEachSide)
        shownPage = page
        shownSlot = heldPages.middleSlot
        pageViews = heldPages.pages.map(pageView)
        laidOutSize = .zero
        setNeedsLayout()
    }

    /// For pages that would now come out different; the page shown stays.
    func remakePages(with makePage: @escaping (Int) -> UIView) {
        self.makePage = makePage
        show(shownPage)
    }

    private func pageView(for page: Int) -> UIView {
        let view = makePage(page)
        scrollView.addSubview(view)
        return view
    }

    /// From one page's left edge to the next page's.
    private var pageStride: CGFloat { bounds.width - 2 * Self.peek - Self.gap }
    private var restingOffset: CGFloat { pageStride * CGFloat(heldPages.middleSlot) }

    override func layoutSubviews() {
        super.layoutSubviews()
        guard bounds.size != laidOutSize, pageStride > 0 else { return }
        laidOutSize = bounds.size
        scrollView.frame = CGRect(x: (bounds.width - pageStride) / 2, y: 0, width: pageStride, height: bounds.height)
        scrollView.contentSize = CGSize(width: pageStride * CGFloat(pageViews.count), height: bounds.height)
        placePages()
        scrollView.contentOffset.x = restingOffset
    }

    private func placePages() {
        for (slot, view) in pageViews.enumerated() {
            view.frame = CGRect(x: CGFloat(slot) * pageStride + Self.gap / 2, y: 0, width: pageStride - Self.gap, height: bounds.height)
        }
    }

    /// The edges beside the middle page lie outside the scroll view; a swipe that starts there turns the page too.
    override func hitTest(_ point: CGPoint, with event: UIEvent?) -> UIView? {
        let hit = super.hitTest(point, with: event)
        return hit === self ? scrollView : hit
    }

    func scrollViewDidScroll(_ scrollView: UIScrollView) {
        guard laidOutSize != .zero else { return }
        shownSlot = min(max(Int((scrollView.contentOffset.x / pageStride).rounded()), 0), pageViews.count - 1)
        let nearest = heldPages.pages[shownSlot]
        if nearest != shownPage {
            shownPage = nearest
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
        let moved = heldPages.bringToTheMiddle(slot: shownSlot)
        let slotCount = pageViews.count
        for step in 0..<abs(moved) {
            if moved > 0 {
                pageViews.removeFirst().removeFromSuperview()
                pageViews.append(pageView(for: heldPages.pages[slotCount - moved + step]))
            } else {
                pageViews.removeLast().removeFromSuperview()
                pageViews.insert(pageView(for: heldPages.pages[-moved - 1 - step]), at: 0)
            }
        }
        shownSlot = heldPages.middleSlot
        placePages()
        scrollView.contentOffset.x = restingOffset
    }
}
