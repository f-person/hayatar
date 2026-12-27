import HayatarKeyboardCore
import UIKit

/// Everything of the emoji that the keyboard holds beside its keys: the emoji themselves once the panel has been
/// opened, the person's habits with them, the panel and the search's bar while either shows.
final class EmojiPresenter {
    private enum Library {
        case notRead
        case beingRead
        case read(EmojiLibrary)
        case unreadable
    }

    private var library = Library.notRead
    private lazy var habits = EmojiHabits.stored()
    private var panel: EmojiPanelView?
    /// Where the panel was when it was last closed: iOS opens its panel where it was left.
    private var panelScrollOffset: CGFloat?
    private var searchBar: EmojiSearchBarView?
    private var found: (query: String, items: [EmojiPanelItem])?
    private let loadingQueue: DispatchQueue
    private let send: (KeyEvent) -> Void
    private let contentChanged: () -> Void

    /// `contentChanged` is called when the emoji arrive after the panel or the search already shows.
    init(loadingOn loadingQueue: DispatchQueue, send: @escaping (KeyEvent) -> Void, contentChanged: @escaping () -> Void) {
        self.loadingQueue = loadingQueue
        self.send = send
        self.contentChanged = contentChanged
    }

    /// `panelQuery` is non-nil while the panel shows and holds what its search was left with; `band` is where the
    /// suggestions otherwise are, in `view`.
    func show(panelQuery: DocumentContext?, searchQuery: DocumentContext?, band: CGRect, palette: KeyboardPalette, in view: UIView) {
        if panelQuery != nil || searchQuery != nil {
            readLibraryIfNeeded()
        }
        showPanel(panelQuery, palette: palette, in: view)
        showSearch(searchQuery, band: band, palette: palette, in: view)
    }

    func discardViews() {
        discardPanel()
        searchBar?.removeFromSuperview()
        searchBar = nil
        found = nil
    }

    func discardWhatIsNotShown() {
        guard panel == nil, searchBar == nil else { return }
        if case .read = library {
            library = .notRead
        }
    }

    /// For the script that taps the simulator.
    func drawnBoxes(in view: UIView) -> [DrawnKeysReport.NamedBox] {
        if let panel {
            return panel.drawnBoxes.map { ($0.name, panel.convert($0.box, to: view)) }
        }
        return searchBar.map { bar in bar.drawnBoxes.map { ($0.name, bar.convert($0.box, to: view)) } } ?? []
    }

    private var readLibrary: EmojiLibrary? {
        if case .read(let library) = library { return library }
        return nil
    }

    private func showPanel(_ query: DocumentContext?, palette: KeyboardPalette, in view: UIView) {
        guard let query else {
            discardPanel()
            return
        }
        let shownPanel = panel ?? EmojiPanelView()
        shownPanel.frame = view.bounds
        shownPanel.apply(palette)
        if panel == nil {
            shownPanel.onChoose = { [weak self] item in self?.choose(item) }
            shownPanel.onEvent = send
            shownPanel.onDrawnBoxesChange = contentChanged
            shownPanel.onClearRecent = { [weak self] in self?.forgetRecent() }
            view.addSubview(shownPanel)
            panel = shownPanel
            shownPanel.show(readLibrary?.sections(habits) ?? [], scrollOffset: readLibrary == nil ? nil : panelScrollOffset)
        }
        shownPanel.show(query: query)
    }

    /// A closed panel gives its cells and their pictures back; opening it builds them anew.
    private func discardPanel() {
        if let panel, readLibrary != nil {
            panelScrollOffset = panel.scrollOffset
        }
        panel?.removeFromSuperview()
        panel = nil
    }

    private func showSearch(_ query: DocumentContext?, band: CGRect, palette: KeyboardPalette, in view: UIView) {
        guard let query else {
            searchBar?.removeFromSuperview()
            searchBar = nil
            found = nil
            return
        }
        let bar = searchBar ?? EmojiSearchBarView()
        if searchBar == nil {
            bar.onEdit = { [weak self] query in self?.send(.emojiSearchQueryEdited(query)) }
            bar.onChoose = { [weak self] item in self?.choose(item) }
            view.addSubview(bar)
            searchBar = bar
        }
        bar.frame = band
        bar.apply(palette)
        if found?.query != query.text, let library = readLibrary {
            found = (query.text, library.found(query.text, habits))
        }
        bar.show(query, found: found?.items ?? [])
    }

    private func readLibraryIfNeeded() {
        guard case .notRead = library else { return }
        library = .beingRead
        loadingQueue.async { [weak self] in
            let read = EmojiLibrary(bundle: Bundle(for: EmojiPresenter.self))
            assert(read != nil, "the emoji table did not open")
            DispatchQueue.main.async {
                guard let self, case .beingRead = self.library else { return }
                self.library = read.map(Library.read) ?? .unreadable
                guard let read else { return }
                self.panel?.show(read.sections(self.habits), scrollOffset: self.panelScrollOffset)
                self.contentChanged()
            }
        }
    }

    private func forgetRecent() {
        habits.forgetRecent()
        habits.store()
        found = nil
        guard let library = readLibrary else { return }
        panel?.show(library.sections(habits), scrollOffset: nil)
    }

    private func choose(_ item: EmojiPanelItem) {
        habits.record(item.form, of: item.emoji)
        habits.store()
        // Nothing typed shows the emoji used lately, which this one has just joined.
        if found?.query.isEmpty == true {
            found = nil
        }
        send(.emojiChosen(item.form))
    }
}
