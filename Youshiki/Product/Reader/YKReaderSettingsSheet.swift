import UIKit

/// The in-reader settings sheet: one list of ten rows, the All series / This series scope pills and
/// the series reset. Every row applies live through `YKReaderSettingsStore`.
///
/// Reading mode, page layout, tap zones, bottom toolbar, background color and side padding open a
/// card or an in-sheet page that holds the same section the Settings → Reader screens push.
/// Reading mode, tap zones and background color are one value per scope: the global scope writes the
/// default and the series scope writes the override, so a row never shows two states at once.
///
/// `settings` is accepted for the reader's call site. Every row reads the live value from `store`.
@MainActor
final class YKReaderSettingsSheet: YKSheetController {
    private let store: YKReaderSettingsStore
    private let onMangaOptionsChange: ([String: YKValue]) -> Void
    private let initialTab: Int

    private let titleLabel = UILabel()
    private let backButton: YKIconButton
    private let header = UIStackView()
    private let scopePills: YKPills
    private let scopeLabel = UILabel()
    private let bodyScroll = UIScrollView()
    private let bodyStack = UIStackView()
    private let rootStack = UIStackView()
    private let pageStack = UIStackView()
    private let resetButton: YKSettingsButton

    private var rows: [YKReaderSettingsScreen: YKSettingRow] = [:]
    private var toggleRows: [(row: YKSettingRow, key: String, fallback: Bool)] = []
    private var pageSection: YKReaderSection?
    private var pageScreen: YKReaderSettingsScreen?
    private var didOpenInitialCard = false
    /// Fires with "Title: value" after a card selection; the reader toasts it on dismiss (item 11).
    var onCardSelection: ((String) -> Void)?
    var onSheetDismissed: (() -> Void)?

    /// The priority chain's context: which categories this entry has, its source name, the
    /// category modes and the writer for them.
    struct ModeContext {
        var categories: [(id: String, name: String)] = []
        var categoryValues: [String: Int] = [:]
        var sourceName: String = ""
        var writeCategory: ((String, Int) -> Void)?
    }

    init(
        preferences: YKPreferences,
        manga: YKManga,
        settings: YKReaderSettings,
        mangaOptions: [String: YKValue],
        initialTab: Int,
        modeContext: ModeContext = ModeContext(),
        onMangaOptionsChange: @escaping ([String: YKValue]) -> Void
    ) {
        store = YKReaderSettingsStore(
            preferences: preferences,
            manga: manga,
            mangaOptions: mangaOptions,
            scope: .allSeries
        )
        store.categoryTargets = modeContext.categories
        store.sourceName = modeContext.sourceName
        store.writeCategoryMode = modeContext.writeCategory
        let values = modeContext.categoryValues
        store.categoryModeValue = { values[$0] }
        self.onMangaOptionsChange = onMangaOptionsChange
        self.initialTab = initialTab
        scopePills = YKPills(titles: [YKRText("All series"), YKRText("This series")], selectedIndex: 0)
        backButton = YKIconButton(
            symbol: "chevron.left",
            label: YKRText("Back to reader settings"),
            identifier: "readerSettings.back"
        ) {}
        resetButton = YKSettingsButton(title: YKRText("Reset custom settings"), emphasis: .destructive)
        super.init(nibName: nil, bundle: nil)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    override func viewDidLoad() {
        super.viewDidLoad()
        detent = .full
        title = YKRText("Reader settings")

        // MARK: Header

        titleLabel.text = YKRText("Reader settings")
        titleLabel.font = YKFont.title(24, .semibold)
        titleLabel.adjustsFontForContentSizeCategory = true
        titleLabel.textColor = YKTokens.textPrimary
        titleLabel.numberOfLines = 0
        titleLabel.accessibilityTraits = .header
        backButton.addAction(UIAction { [weak self] _ in self?.closePage() }, for: .touchUpInside)
        header.addArrangedSubview(titleLabel)
        header.axis = .horizontal
        header.alignment = .center
        header.spacing = YKSpace.sm
        stack.addArrangedSubview(header)

        // MARK: Scope

        scopePills.onSelect = { [weak self] index in
            guard let self else { return }
            self.store.scope = index == 0 ? .allSeries : .thisSeries
            self.refreshAll()
            // A page builds its rows from the scope it opened in, so it reopens in the new one.
            if let page = self.pageScreen { self.showPage(page) }
        }
        stack.addArrangedSubview(scopePills)

        scopeLabel.font = YKFont.caption(13)
        scopeLabel.adjustsFontForContentSizeCategory = true
        scopeLabel.textColor = YKTokens.textSecondary
        scopeLabel.numberOfLines = 0
        stack.addArrangedSubview(scopeLabel)

        // MARK: Rows

        rootStack.axis = .vertical
        rootStack.spacing = YKSpace.sm
        rootStack.addArrangedSubview(valueRow(.readingMode, symbol: "book", title: YKRText("Reading mode")))
        rootStack.addArrangedSubview(valueRow(.pageLayout, symbol: "rectangle.split.2x1", title: YKRText("Page layout")))
        rootStack.addArrangedSubview(valueRow(.tapZones, symbol: "hand.tap", title: YKRText("Tap zones")))
        rootStack.addArrangedSubview(valueRow(.bottomToolbar, symbol: "menubar.rectangle", title: YKRText("Bottom toolbar")))
        rootStack.addArrangedSubview(valueRow(.background, symbol: "circle.lefthalf.filled", title: YKRText("Background color")))
        rootStack.addArrangedSubview(toggleRow(
            title: YKRText("Auto webtoon mode"),
            subtitle: YKRText("Use Webtoon when the tags name a long strip"),
            key: YKReaderKey.autoWebtoonMode,
            fallback: false,
            identifier: "readerSettings.autoWebtoon",
            symbol: "wand.and.stars"
        ))
        rootStack.addArrangedSubview(valueRow(.sidePadding, symbol: "arrow.left.and.right", title: YKRText("Side padding")))
        rootStack.addArrangedSubview(toggleRow(
            title: YKRText("Skip duplicate chapters"),
            subtitle: nil,
            key: YKReaderKey.skipDupe,
            fallback: false,
            identifier: "readerSettings.skipDupe",
            symbol: "doc.on.doc"
        ))
        rootStack.addArrangedSubview(toggleRow(
            title: YKRText("Image saved and shared with watermark"),
            subtitle: nil,
            key: YKReaderKey.imageWatermark,
            fallback: false,
            identifier: "readerSettings.watermark",
            symbol: "photo"
        ))
        rootStack.addArrangedSubview(valueRow(.advanced, symbol: "slider.horizontal.3", title: YKRText("Advanced")))

        // MARK: Page host

        pageStack.axis = .vertical
        pageStack.spacing = YKSpace.base

        // MARK: Series reset

        resetButton.layer.cornerRadius = 24
        resetButton.accessibilityHint = YKRText("Clears the values saved for this series.")
        resetButton.addAction(UIAction { [weak self] _ in self?.confirmSeriesReset() }, for: .touchUpInside)

        // MARK: Footer

        let done = YKSettingsButton(title: YKRText("Done", key: "action_done"), emphasis: .filled)
        done.addAction(UIAction { [weak self] _ in self?.dismissSheet() }, for: .touchUpInside)
        setFooter([done])

        // MARK: Row body

        // The row body is its own scroll view, pinned between the scope header and the Done footer.
        // The sheet's own scroll view only holds the fixed header, so it never scrolls.
        bodyScroll.disableOverscroll()
        bodyScroll.contentInsetAdjustmentBehavior = .never
        bodyScroll.scrollsToTop = false
        bodyScroll.contentInset.bottom = YKSpace.md
        bodyScroll.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(bodyScroll)

        bodyStack.axis = .vertical
        bodyStack.spacing = YKSpace.sm
        bodyStack.translatesAutoresizingMaskIntoConstraints = false
        bodyScroll.addSubview(bodyStack)
        bodyStack.addArrangedSubview(rootStack)
        bodyStack.addArrangedSubview(pageStack)
        NSLayoutConstraint.activate([
            bodyScroll.topAnchor.constraint(equalTo: scopeLabel.bottomAnchor, constant: YKSpace.base),
            bodyScroll.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: YKSpace.screen),
            bodyScroll.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -YKSpace.screen),
            bodyScroll.bottomAnchor.constraint(equalTo: done.topAnchor, constant: -YKSpace.md),
            bodyStack.topAnchor.constraint(equalTo: bodyScroll.contentLayoutGuide.topAnchor),
            bodyStack.leadingAnchor.constraint(equalTo: bodyScroll.contentLayoutGuide.leadingAnchor),
            bodyStack.trailingAnchor.constraint(equalTo: bodyScroll.contentLayoutGuide.trailingAnchor),
            bodyStack.bottomAnchor.constraint(equalTo: bodyScroll.contentLayoutGuide.bottomAnchor),
            bodyStack.widthAnchor.constraint(equalTo: bodyScroll.frameLayoutGuide.widthAnchor),
        ])

        store.onChange = { [weak self] in
            guard let self else { return }
            self.onMangaOptionsChange(self.store.mangaOptions)
            self.refreshAll()
        }
        refreshAll()
    }

    /// The reader's reading-mode button opens the mode card at once; its settings button opens the
    /// list. The mode card is the per-series card, so the short path also selects This series: that
    /// is the only scope that can offer Default. Run it after the presentation settles so the card is
    /// not lost in the transition.
    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        guard !didOpenInitialCard else { return }
        didOpenInitialCard = true
        guard initialTab == 0, presentedViewController == nil else { return }
        store.scope = .thisSeries
        scopePills.selectedIndex = 1
        refreshAll()
        open(.readingMode)
    }

    // MARK: - Rows

    private func valueRow(_ screen: YKReaderSettingsScreen, symbol: String, title: String) -> YKSettingRow {
        let row = YKSettingRow(
            symbol: symbol,
            title: title,
            subtitle: nil,
            accessory: .value,
            identifier: "readerSettings.\(screen)"
        )
        row.onActivate = { [weak self] in self?.open(screen) }
        rows[screen] = row
        return row
    }

    private func toggleRow(
        title: String,
        subtitle: String?,
        key: String,
        fallback: Bool,
        identifier: String,
        symbol: String
    ) -> YKSettingRow {
        let row = YKSettingRow(
            symbol: symbol,
            title: title,
            subtitle: subtitle,
            accessory: .toggle,
            identifier: identifier
        )
        row.setOn(store.overrides.bool(key, default: fallback))
        row.onActivate = { [weak self, weak row] in
            guard let self, let row else { return }
            self.store.set(row.isOn, key)
        }
        toggleRows.append((row, key, fallback))
        return row
    }

    private func refreshAll() {
        scopeLabel.text = store.scope == .allSeries
            ? YKRText("Changes apply to all series.")
            : YKRText("Changes apply to this series only.")
        rows[.readingMode]?.setDetail(store.readingModeValue)
        rows[.pageLayout]?.setDetail(store.pageLayoutValue)
        rows[.tapZones]?.setDetail(store.tapZonesValue)
        rows[.bottomToolbar]?.setDetail(store.bottomToolbarValue)
        rows[.background]?.setDetail(store.backgroundValue)
        rows[.sidePadding]?.setDetail(store.sidePaddingValue)
        rows[.advanced]?.setDetail(nil)
        // A toggle row reads its own key through the scope, so a scope change moves every switch.
        for toggle in toggleRows {
            toggle.row.setOn(store.overrides.bool(toggle.key, default: toggle.fallback))
        }
        // The series reset belongs to the list, so a page never shows it.
        let showReset = store.hasSeriesOverrides && pageScreen == nil
        if showReset, resetButton.superview == nil {
            bodyStack.addArrangedSubview(resetButton)
        } else if !showReset, resetButton.superview != nil {
            resetButton.removeFromSuperview()
        }
        pageSection?.refresh()
    }

    // MARK: - Cards and pages

    private func open(_ screen: YKReaderSettingsScreen) {
        switch screen {
        case .tapZones, .bottomToolbar, .advanced:
            showPage(screen)
        case .readingMode, .pageLayout, .background, .sidePadding:
            let section = YKReaderSection.make(screen, store: store)
            YKReaderSettingsCards.show(section, title: screen.title, store: store) { [weak self] in
                guard let self else { return }
                self.onCardSelection?("\(screen.title): \(cardValueText(screen))")
            }
        }
    }

    private func cardValueText(_ screen: YKReaderSettingsScreen) -> String {
        switch screen {
        case .readingMode: store.readingModeValue
        case .pageLayout: store.pageLayoutValue
        case .background: store.backgroundValue
        case .sidePadding: store.sidePaddingValue
        default: screen.title
        }
    }

    override func sheetDidDismiss() {
        super.sheetDidDismiss()
        onSheetDismissed?()
    }

    /// Page swaps crossfade/slide over `YKMotion.quick` (item 11). Reduce Motion swaps instantly.
    private func animateSwap(direction: CGFloat, incoming: UIView, _ swap: () -> Void) {
        guard !YKMotion.reduceMotion else { swap(); return }
        incoming.alpha = 0
        incoming.transform = CGAffineTransform(translationX: 12 * direction, y: 0)
        UIView.transition(with: bodyStack, duration: YKMotion.quick,
                          options: [.transitionCrossDissolve, .beginFromCurrentState], animations: swap)
        UIView.animate(withDuration: YKMotion.quick, delay: 0, options: [.beginFromCurrentState, .curveEaseOut]) {
            incoming.alpha = 1
            incoming.transform = .identity
        }
    }

    private func showPage(_ screen: YKReaderSettingsScreen) {
        clearPage()
        let section = YKReaderSection.make(screen, store: store)
        pageSection = section
        pageScreen = screen
        animateSwap(direction: 1, incoming: section.view) {
            self.rootStack.removeFromSuperview()
            self.pageStack.addArrangedSubview(section.view)
        }
        header.insertArrangedSubview(backButton, at: 0)
        titleLabel.text = screen.title
        refreshAll()
        scrollBodyToTop()
        contentDidChange()
    }

    private func closePage() {
        clearPage()
        animateSwap(direction: -1, incoming: rootStack) {
            if self.rootStack.superview == nil { self.bodyStack.insertArrangedSubview(self.rootStack, at: 0) }
        }
        titleLabel.text = YKRText("Reader settings")
        refreshAll()
        scrollBodyToTop()
        contentDidChange()
    }

    private func clearPage() {
        pageSection = nil
        pageScreen = nil
        for view in pageStack.arrangedSubviews {
            pageStack.removeArrangedSubview(view)
            view.removeFromSuperview()
        }
        backButton.removeFromSuperview()
    }

    private func scrollBodyToTop() {
        bodyScroll.setContentOffset(
            CGPoint(x: 0, y: -bodyScroll.adjustedContentInset.top), animated: false)
    }

    // MARK: - Series reset

    private func confirmSeriesReset() {
        let count = YKReaderKey.perSeriesKeys.filter { store.mangaOptions[$0] != nil }.count
        let title = store.manga?.title ?? ""
        YKAlert.present(
            title: YKRText("Reset this series?"),
            message: YKRText("This clears \(count) reader settings saved for \(title). The global values apply again."),
            actions: [
                YKAlertAction(YKRText("Cancel"), style: .cancel),
                YKAlertAction(YKRText("Reset"), style: .destructive) { [weak self] in
                    self?.store.clearSeriesOverrides()
                },
            ],
            from: resetButton
        )
    }
}
