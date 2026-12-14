import UIKit

/// The per-manga tracking sheet. It shows each Mihon tracker, its real account state and the bound
/// record, and it edits only the fields the tracker supports.
@MainActor
final class YKTrackingViewController: YKSheetController {
    private let context: YKAppContext
    private let manga: YKManga
    private var service: YKTrackingService { context.tracking }

    private let headerError = YKTrackingErrorLabel()
    private var blocks: [YKTrackerID: YKTrackerBlockView] = [:]
    private var sources: [YKSource] = []

    init(context: YKAppContext, manga: YKManga) {
        self.context = context
        self.manga = manga
        super.init(nibName: nil, bundle: nil)
        detent = .full
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    override func viewDidLoad() {
        super.viewDidLoad()
        buildHeader()
        stack.spacing = YKSpace.base
        for kind in YKTrackerID.displayOrder {
            let block = YKTrackerBlockView(kind: kind)
            configureCallbacks(block)
            blocks[kind] = block
            stack.addArrangedSubview(block)
            let line = UIView()
            line.backgroundColor = YKTokens.border
            line.heightAnchor.constraint(equalToConstant: 1).isActive = true
            stack.addArrangedSubview(line)
        }
        stack.addArrangedSubview(YKTrackingBodyLabel(YKTrackerText.trackingInfo))
        stack.addArrangedSubview(headerError)
        Task { await load() }
    }

    private func buildHeader() {
        let title = UILabel()
        title.text = YKTrackerText.tracking
        title.font = YKFont.title(24, .bold)
        title.adjustsFontForContentSizeCategory = true
        title.textColor = YKTokens.text
        title.accessibilityTraits = .header
        let subtitle = UILabel()
        subtitle.text = manga.title
        subtitle.font = YKFont.caption(13)
        subtitle.adjustsFontForContentSizeCategory = true
        subtitle.textColor = YKTokens.muted
        subtitle.numberOfLines = 2
        let texts = UIStackView(arrangedSubviews: [title, subtitle])
        texts.axis = .vertical
        texts.spacing = 2
        let refresh = YKIconButton(
            symbol: "arrow.clockwise", label: YKTrackerText.refresh, identifier: "tracking.refresh"
        ) { [weak self] in
            self?.refreshAll()
        }
        let row = UIStackView(arrangedSubviews: [texts, refresh])
        row.axis = .horizontal
        row.alignment = .center
        row.spacing = YKSpace.md
        stack.addArrangedSubview(row)
    }

    private func configureCallbacks(_ block: YKTrackerBlockView) {
        block.onAuthenticate = { [weak self, weak block] in
            guard let self, let block else { return }
            Task { await self.authenticate(block.kind) }
        }
        block.onStatus = { [weak self, weak block] anchor in
            guard let self, let block else { return }
            self.presentStatusMenu(block.kind, anchor: anchor)
        }
        block.onChapters = { [weak self, weak block] anchor in
            guard let self, let block else { return }
            self.presentChapterEditor(block.kind, anchor: anchor)
        }
        block.onScore = { [weak self, weak block] anchor in
            guard let self, let block else { return }
            self.presentScoreMenu(block.kind, anchor: anchor)
        }
        block.onStartDate = { [weak self, weak block] anchor in
            guard let self, let block else { return }
            self.presentDateEditor(block.kind, start: true, anchor: anchor)
        }
        block.onFinishDate = { [weak self, weak block] anchor in
            guard let self, let block else { return }
            self.presentDateEditor(block.kind, start: false, anchor: anchor)
        }
        block.onPrivate = { [weak self, weak block] isPrivate in
            guard let self, let block else { return }
            self.run(block.kind, operation: { track in
                try await self.service.setPrivate(isPrivate, for: track)
            })
        }
        block.onMenu = { [weak self, weak block] anchor in
            guard let self, let block else { return }
            self.presentMenu(block.kind, anchor: anchor)
        }
    }

    // MARK: - Load

    private func load() async {
        sources = (try? await YKEngineAPI.sources(paths: context.paths)) ?? []
        let tracks = (try? await service.tracks(mangaID: manga.id)) ?? []
        for kind in YKTrackerID.displayOrder {
            guard let block = blocks[kind] else { continue }
            let account = await service.account(kind)
            block.configure(
                account: account, track: tracks.first { $0.trackerID == kind.rawValue },
                descriptor: descriptor(kind), isVisible: isVisible(kind))
            block.isHidden = !isVisible(kind)
        }
        headerError.isHidden = true
    }

    private func reload(_ kind: YKTrackerID) async {
        guard let block = blocks[kind] else { return }
        let account = await service.account(kind)
        let tracks = (try? await service.tracks(mangaID: manga.id)) ?? []
        block.configure(
            account: account, track: tracks.first { $0.trackerID == kind.rawValue },
            descriptor: descriptor(kind), isVisible: isVisible(kind))
        block.isHidden = !isVisible(kind)
    }

    private func descriptor(_ kind: YKTrackerID) -> YKTrackerDescriptor {
        service.trackers().first { $0.kind == kind }
            ?? YKTrackerDescriptor(kind: kind, scoreFormat: .none)
    }

    private func isVisible(_ kind: YKTrackerID) -> Bool {
        guard kind.isEnhanced else { return true }
        return sources.contains {
            $0.id == manga.sourceID && kind.accepts(sourceName: $0.name, packageName: $0.packageName)
        }
    }

    private func refreshAll() {
        Task {
            do {
                _ = try await service.refreshTracks(mangaID: manga.id)
                await load()
            } catch {
                show(error.localizedDescription)
            }
        }
    }

    private func show(_ message: String) {
        headerError.text = message
        headerError.isHidden = false
        blocks.values.forEach { $0.clearError() }
    }

    // MARK: - Actions

    private func authenticate(_ kind: YKTrackerID) async {
        let account = await service.account(kind)
        if account.isConnected {
            confirmLogout(kind)
            return
        }
        if kind == .kavita {
            Task { await connectKavita() }
            return
        }
        let sheet = YKTrackingLoginSheet(context: context, kind: kind)
        sheet.onResult = { [weak self] success in
            guard success, let self else { return }
            Task { await self.reload(kind) }
        }
        YKSheetController.present(sheet, from: self)
    }

    private func confirmLogout(_ kind: YKTrackerID) {
        YKAlert.present(
            title: "\(YKTrackerText.logout) \(kind.name)?",
            message: nil,
            actions: [
                YKAlertAction(YKTrackerText.cancel, style: .cancel),
                YKAlertAction(YKTrackerText.logout, style: .destructive) { [weak self] in
                    guard let self else { return }
                    Task {
                        do {
                            try await self.service.logout(kind: kind)
                            await self.reload(kind)
                        } catch {
                            self.blocks[kind]?.showError(error.localizedDescription)
                        }
                    }
                },
            ],
            from: view)
    }

    private func connectKavita() async {
        do {
            try await service.connectEnhanced(kind: .kavita)
            await reload(.kavita)
        } catch YKTrackingError.configurationRequired(_, _) {
            presentKavitaSetup()
        } catch {
            blocks[.kavita]?.showError(error.localizedDescription)
        }
    }

    private func presentKavitaSetup() {
        let sheet = YKTrackingServerSheet(kind: .kavita)
        sheet.onResult = { [weak self] config in
            guard let self, let config else { return }
            Task {
                do {
                    try await self.service.connectEnhanced(
                        kind: .kavita, serverURL: config.serverURL, apiKey: config.apiKey)
                    await self.reload(.kavita)
                } catch {
                    self.blocks[.kavita]?.showError(error.localizedDescription)
                }
            }
        }
        YKSheetController.present(sheet, from: self)
    }

    private func presentStatusMenu(_ kind: YKTrackerID, anchor: UIView) {
        guard let track = currentTrack(kind) else { return }
        let descriptor = descriptor(kind)
        let items = descriptor.statuses.map { status in
            YKMenuItem(
                YKTrackerText.status(status), isChecked: track.status == status.value
            ) { [weak self] in
                guard let self else { return }
                self.run(kind, operation: { track in
                    try await self.service.setStatus(status.value, for: track)
                })
            }
        }
        YKMenu.present(items, from: anchor)
    }

    private func presentChapterEditor(_ kind: YKTrackerID, anchor: UIView) {
        guard let track = currentTrack(kind) else { return }
        let maximum = track.totalChapters > 0 ? Double(track.totalChapters)
            : YKTrackingPolicy.maximumChapterInput
        let sheet = YKTrackingNumberSheet(
            title: YKTrackerText.chapters, initial: track.lastChapterRead, maximum: maximum)
        sheet.onResult = { [weak self] value in
            guard let self, let value else { return }
            self.run(kind, operation: { track in
                try await self.service.setProgress(value, for: track)
            })
        }
        YKSheetController.present(sheet, from: self)
    }

    private func presentScoreMenu(_ kind: YKTrackerID, anchor: UIView) {
        guard let track = currentTrack(kind) else { return }
        let format = descriptor(kind).scoreFormat
        let selected = format.index(of: track.score)
        let items = format.choices.enumerated().map { index, title in
            YKMenuItem(title, isChecked: index == selected) { [weak self] in
                guard let self else { return }
                self.run(kind, operation: { track in
                    try await self.service.setScore(index: index, for: track)
                })
            }
        }
        YKMenu.present(items, from: anchor)
    }

    private func presentDateEditor(_ kind: YKTrackerID, start: Bool, anchor: UIView) {
        guard let track = currentTrack(kind) else { return }
        let initial = start ? track.startDate : track.finishDate
        let sheet = YKTrackingDateSheet(
            title: start ? YKTrackerText.startDate : YKTrackerText.finishDate,
            initial: initial, canRemove: initial != nil)
        sheet.onResult = { [weak self] choice in
            guard let self, let choice else { return }
            self.run(kind, operation: { track in
                switch choice {
                case .set(let date):
                    if start { return try await self.service.setStartDate(date, for: track) }
                    return try await self.service.setFinishDate(date, for: track)
                case .remove:
                    if start { return try await self.service.setStartDate(nil, for: track) }
                    return try await self.service.setFinishDate(nil, for: track)
                }
            })
        }
        YKSheetController.present(sheet, from: self)
    }

    private func presentMenu(_ kind: YKTrackerID, anchor: UIView) {
        guard let track = currentTrack(kind) else { return }
        var items: [YKMenuItem] = []
        if !kind.isEnhanced {
            items.append(YKMenuItem(YKTrackerText.newSearch, icon: UIImage(systemName: "magnifyingglass")) {
                [weak self] in
                self?.presentSearch(kind)
            })
        }
        items.append(YKMenuItem(YKTrackerText.refresh, icon: UIImage(systemName: "arrow.clockwise")) {
            [weak self] in
            guard let self else { return }
            Task {
                do {
                    _ = try await self.service.refresh(track: track)
                    await self.reload(kind)
                } catch {
                    self.blocks[kind]?.showError(error.localizedDescription)
                }
            }
        })
        if !track.remoteURL.isEmpty, let url = URL(string: track.remoteURL) {
            items.append(YKMenuItem(
                YKTrackerText.openInBrowser, icon: UIImage(systemName: "safari")
            ) {
                UIApplication.shared.open(url)
            })
        }
        items.append(YKMenuItem(
            YKTrackerText.remove, icon: UIImage(systemName: "trash"), isDestructive: true
        ) { [weak self] in
            self?.confirmUnbind(kind)
        })
        YKMenu.present(items, from: anchor)
    }

    private func presentSearch(_ kind: YKTrackerID) {
        let sheet = YKTrackingSearchViewController(context: context, manga: manga, kind: kind)
        sheet.onBound = { [weak self] _ in
            guard let self else { return }
            Task { await self.reload(kind) }
        }
        YKSheetController.present(sheet, from: self)
    }

    private func confirmUnbind(_ kind: YKTrackerID) {
        guard let track = currentTrack(kind) else { return }
        let sheet = YKUntrackSheet(trackerName: kind.name, canDeleteRemote: kind.canDeleteRemote) {
            [weak self] alsoDelete in
            guard let self else { return }
            Task {
                do {
                    try await self.service.unbind(track, alsoDelete: alsoDelete)
                } catch {
                    guard alsoDelete else {
                        self.blocks[kind]?.showError(error.localizedDescription)
                        return
                    }
                    // Mihon unregisters the local binding even when the remote delete fails: the
                    // remote entry stays and the error names why.
                    try? await self.service.unbind(track, alsoDelete: false)
                    self.show(error.localizedDescription)
                }
                await self.reload(kind)
            }
        }
        YKSheetController.present(sheet, from: self)
    }

    private func currentTrack(_ kind: YKTrackerID) -> YKTrack? {
        blocks[kind]?.track
    }

    private func run(
        _ kind: YKTrackerID, operation: @escaping @MainActor (YKTrack) async throws -> YKTrack
    ) {
        guard let track = currentTrack(kind) else { return }
        blocks[kind]?.clearError()
        Task {
            do {
                _ = try await operation(track)
                await reload(kind)
            } catch {
                self.blocks[kind]?.showError(error.localizedDescription)
            }
        }
    }
}

// MARK: - One tracker block

@MainActor
final class YKTrackerBlockView: UIView {
    let kind: YKTrackerID
    private(set) var track: YKTrack?

    var onAuthenticate: (@MainActor () -> Void)?
    var onStatus: (@MainActor (UIView) -> Void)?
    var onChapters: (@MainActor (UIView) -> Void)?
    var onScore: (@MainActor (UIView) -> Void)?
    var onStartDate: (@MainActor (UIView) -> Void)?
    var onFinishDate: (@MainActor (UIView) -> Void)?
    var onPrivate: (@MainActor (Bool) -> Void)?
    var onMenu: (@MainActor (UIView) -> Void)?

    private let root = UIStackView()
    private let actionButton = YKTrackingButton(title: "")
    private let errorLabel = YKTrackingErrorLabel()
    private var statusRow: YKTrackingValueRow?
    private var chapterRow: YKTrackingValueRow?
    private var scoreRow: YKTrackingValueRow?
    private var startRow: YKTrackingValueRow?
    private var finishRow: YKTrackingValueRow?

    init(kind: YKTrackerID) {
        self.kind = kind
        super.init(frame: .zero)
        root.axis = .vertical
        root.spacing = YKSpace.sm
        root.translatesAutoresizingMaskIntoConstraints = false
        addSubview(root)
        NSLayoutConstraint.activate([
            root.leadingAnchor.constraint(equalTo: leadingAnchor),
            root.trailingAnchor.constraint(equalTo: trailingAnchor),
            root.topAnchor.constraint(equalTo: topAnchor, constant: YKSpace.sm),
            root.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -YKSpace.sm),
        ])
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    func configure(
        account: YKTrackerAccount, track: YKTrack?, descriptor: YKTrackerDescriptor, isVisible: Bool
    ) {
        self.track = track
        root.arrangedSubviews.forEach { $0.removeFromSuperview() }

        let name = UILabel()
        name.text = kind.name
        name.font = YKFont.body(17, .semibold)
        name.adjustsFontForContentSizeCategory = true
        name.textColor = YKTokens.text
        name.accessibilityTraits = .header
        let detail = UILabel()
        detail.text = account.detail ?? (account.isConnected
            ? YKTrackerText.connected : YKTrackerText.notConnected)
        detail.font = YKFont.caption(13)
        detail.adjustsFontForContentSizeCategory = true
        detail.textColor = account.error == nil ? YKTokens.muted : YKTokens.destructive
        detail.numberOfLines = 2
        let texts = UIStackView(arrangedSubviews: [name, detail])
        texts.axis = .vertical
        texts.spacing = 2

        actionButton.setTitle(account.isConnected ? YKTrackerText.logout : YKTrackerText.login)
        actionButton.accessibilityHint = nil
        actionButton.onTap = { [weak self] in self?.onAuthenticate?() }

        var topViews: [UIView] = [texts, actionButton]
        if track != nil {
            let more = YKIconButton(
                symbol: "ellipsis", label: "More", identifier: "tracking.more"
            ) { [weak self] in guard let self else { return }; self.onMenu?(self.kindView) }
            topViews.append(more)
        }
        let top = UIStackView(arrangedSubviews: topViews)
        top.axis = .horizontal
        top.alignment = .center
        top.spacing = YKSpace.md
        root.addArrangedSubview(top)

        if let track {
            let values = UIStackView()
            values.axis = .vertical
            values.spacing = 0

            let status = YKTrackingValueRow(
                title: YKTrackerText.statusLabel,
                value: YKTrackerText.status(value: track.status, kind: kind))
            status.onTap = { [weak self] in guard let self else { return }; self.onStatus?(self.kindView) }
            statusRow = status
            values.addArrangedSubview(status)

            let chapters = YKTrackingValueRow(
                title: YKTrackerText.chapters,
                value: chapterText(track))
            chapters.onTap = { [weak self] in guard let self else { return }; self.onChapters?(self.kindView) }
            chapterRow = chapters
            values.addArrangedSubview(chapters)

            if descriptor.supportsReadingDates {
                let start = YKTrackingValueRow(
                    title: YKTrackerText.startDate, value: dateText(track.startDate))
                start.onTap = { [weak self] in guard let self else { return }; self.onStartDate?(self.kindView) }
                startRow = start
                values.addArrangedSubview(start)
                let finish = YKTrackingValueRow(
                    title: YKTrackerText.finishDate, value: dateText(track.finishDate))
                finish.onTap = { [weak self] in
                    guard let self else { return }
                    self.onFinishDate?(self.kindView)
                }
                finishRow = finish
                values.addArrangedSubview(finish)
            }

            if !descriptor.scoreChoices.isEmpty {
                let score = YKTrackingValueRow(
                    title: YKTrackerText.score,
                    value: track.score > 0 ? descriptor.scoreFormat.display(track.score) : "–")
                score.onTap = { [weak self] in guard let self else { return }; self.onScore?(self.kindView) }
                scoreRow = score
                values.addArrangedSubview(score)
            }

            if descriptor.supportsPrivateTracking {
                let toggle = YKTrackingToggleRow(
                    title: track.isPrivate ? YKTrackerText.privateOn : YKTrackerText.privateOff,
                    isOn: track.isPrivate
                ) { [weak self] value in
                    self?.onPrivate?(value)
                }
                values.addArrangedSubview(toggle)
            }
            root.addArrangedSubview(values)
        }

        if let error = account.error {
            errorLabel.text = error
            errorLabel.isHidden = false
        } else {
            errorLabel.text = nil
            errorLabel.isHidden = true
        }
        root.addArrangedSubview(errorLabel)
        isHidden = !isVisible
    }

    func showError(_ message: String) {
        errorLabel.text = message
        errorLabel.isHidden = false
    }

    func clearError() {
        errorLabel.text = nil
        errorLabel.isHidden = true
    }

    private var kindView: UIView { self }

    private func chapterText(_ track: YKTrack) -> String {
        if track.totalChapters > 0 {
            return "\(Int(track.lastChapterRead)) / \(track.totalChapters)"
        }
        return String(Int(track.lastChapterRead))
    }

    private func dateText(_ date: Date?) -> String {
        guard let date else { return "–" }
        let formatter = DateFormatter()
        formatter.dateStyle = .medium
        formatter.timeStyle = .none
        formatter.locale = YKLocalization.locale
        return formatter.string(from: date)
    }
}

// MARK: - Number sheet

@MainActor
final class YKTrackingNumberSheet: YKResultSheetController<Double> {
    private let field = YKTrackingField(placeholder: "0")
    private let maximum: Double
    private let heading: String

    init(title: String, initial: Double, maximum: Double) {
        self.maximum = maximum
        self.heading = title
        super.init(nibName: nil, bundle: nil)
        detent = .fit
        field.text = initial > 0 ? String(Int(initial)) : ""
        field.keyboardType = .decimalPad
        field.accessibilityLabel = title
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    override func viewDidLoad() {
        super.viewDidLoad()
        let titleLabel = UILabel()
        titleLabel.text = heading
        titleLabel.font = YKFont.title(20, .semibold)
        titleLabel.adjustsFontForContentSizeCategory = true
        titleLabel.textColor = YKTokens.text
        titleLabel.accessibilityTraits = .header
        stack.addArrangedSubview(titleLabel)
        stack.addArrangedSubview(field)
        let save = YKTrackingButton(title: YKTrackerText.save, role: .filled) { [weak self] in
            self?.save()
        }
        setFooter([save])
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        field.becomeFirstResponder()
    }

    private func save() {
        let text = (field.text ?? "").replacingOccurrences(of: ",", with: ".")
        guard let value = Double(text), value >= 0 else {
            field.layer.borderColor = YKTokens.destructive.cgColor
            return
        }
        finish(min(value, maximum))
    }
}

// MARK: - Date sheet

enum YKTrackingDateChoice: Sendable {
    case set(Date)
    case remove
}

@MainActor
final class YKTrackingDateSheet: YKResultSheetController<YKTrackingDateChoice> {
    private let picker = UIDatePicker()
    private let titleText: String
    private let initial: Date?
    private let canRemove: Bool

    init(title: String, initial: Date?, canRemove: Bool) {
        self.titleText = title
        self.initial = initial
        self.canRemove = canRemove
        super.init(nibName: nil, bundle: nil)
        detent = .fit
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    override func viewDidLoad() {
        super.viewDidLoad()
        let title = UILabel()
        title.text = titleText
        title.font = YKFont.title(20, .semibold)
        title.adjustsFontForContentSizeCategory = true
        title.textColor = YKTokens.text
        title.accessibilityTraits = .header
        stack.addArrangedSubview(title)

        // OS-owned date entry. The wheel keeps the app's sheet chrome and needs no custom calendar.
        picker.datePickerMode = .date
        picker.preferredDatePickerStyle = .wheels
        picker.date = initial ?? Date()
        picker.tintColor = YKTokens.accent
        picker.accessibilityLabel = titleText
        stack.addArrangedSubview(picker)

        var footer: [UIView] = []
        if canRemove {
            footer.append(YKTrackingButton(title: YKTrackerText.remove, role: .destructive) { [weak self] in
                self?.finish(.remove)
            })
        }
        footer.append(YKTrackingButton(title: YKTrackerText.save, role: .filled) { [weak self] in
            guard let self else { return }
            self.finish(.set(self.picker.date))
        })
        setFooter(footer)
    }
}

// MARK: - Kavita server sheet

@MainActor
final class YKTrackingServerSheet: YKResultSheetController<YKTrackerServerInput> {
    private let kind: YKTrackerID
    private let serverField = YKTrackingField(placeholder: YKTrackerText.serverURL)
    private let keyField = YKTrackingField(placeholder: YKTrackerText.apiKey, secure: true)

    init(kind: YKTrackerID, serverURL: String? = nil) {
        self.kind = kind
        super.init(nibName: nil, bundle: nil)
        detent = .fit
        serverField.text = serverURL
        serverField.keyboardType = .URL
        serverField.textContentType = .URL
        keyField.textContentType = .password
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    override func viewDidLoad() {
        super.viewDidLoad()
        let title = UILabel()
        title.text = kind.name
        title.font = YKFont.title(20, .semibold)
        title.textColor = YKTokens.text
        title.accessibilityTraits = .header
        stack.addArrangedSubview(title)
        stack.addArrangedSubview(YKTrackingBodyLabel(
            "Use the server URL and API key from the Kavita source settings. Both stay in Keychain."))
        stack.addArrangedSubview(serverField)
        stack.addArrangedSubview(keyField)
        let save = YKTrackingButton(title: YKTrackerText.save, role: .filled) { [weak self] in
            guard let self else { return }
            self.finish(YKTrackerServerInput(
                serverURL: self.serverField.text ?? "", apiKey: self.keyField.text ?? ""))
        }
        setFooter([save])
    }
}

struct YKTrackerServerInput: Sendable {
    let serverURL: String
    let apiKey: String
}

/// Mihon `TrackInfoDialog`: the local unlink, with the optional remote delete that only some trackers
/// support (Mihon `DeletableTracker`).
@MainActor
private final class YKUntrackSheet: YKSheetController {
    private let trackerName: String
    private let canDeleteRemote: Bool
    private let onConfirm: @MainActor (Bool) -> Void
    private var alsoDelete = false

    init(
        trackerName: String, canDeleteRemote: Bool,
        onConfirm: @escaping @MainActor (Bool) -> Void
    ) {
        self.trackerName = trackerName
        self.canDeleteRemote = canDeleteRemote
        self.onConfirm = onConfirm
        super.init(nibName: nil, bundle: nil)
        detent = .fit
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    override func viewDidLoad() {
        super.viewDidLoad()

        let heading = UILabel()
        heading.text = String(
            format: YKText("Remove %1$@ tracking?", key: "track_delete_title"), trackerName)
        heading.font = YKFont.title(22, .semibold)
        heading.adjustsFontForContentSizeCategory = true
        heading.textColor = YKTokens.textPrimary
        heading.numberOfLines = 0
        heading.accessibilityTraits = .header
        stack.addArrangedSubview(heading)

        let body = UILabel()
        body.text = YKText("This will remove the tracking locally.", key: "track_delete_text")
        body.font = YKFont.body(14)
        body.textColor = YKTokens.textSecondary
        body.numberOfLines = 0
        stack.addArrangedSubview(body)

        if canDeleteRemote {
            let remote = String(
                format: YKText("Also remove from %1$@", key: "track_delete_remote_text"), trackerName)
            let row = YKSettingRow(
                symbol: "icloud.slash",
                title: remote,
                subtitle: nil,
                accessory: .toggle,
                identifier: "track.remoteDelete")
            row.setOn(false)
            row.onActivate = { [weak self, weak row] in
                self?.alsoDelete = row?.isOn ?? false
            }
            stack.addArrangedSubview(row)
        }

        let cancel = YKSettingsButton(title: YKTrackerText.cancel, emphasis: .plain)
        cancel.addAction(UIAction { [weak self] _ in self?.dismissSheet() }, for: .touchUpInside)
        let remove = YKSettingsButton(title: YKTrackerText.remove, emphasis: .destructive)
        remove.addAction(UIAction { [weak self] _ in
            guard let self else { return }
            self.onConfirm(self.alsoDelete)
            self.dismissSheet()
        }, for: .touchUpInside)
        setFooter([cancel, remove])
    }
}

private extension YKTrackerID {
    /// Mihon `DeletableTracker`: the provider can remove the remote entry, so the unbind offers it.
    var canDeleteRemote: Bool {
        switch self {
        case .mangaBaka, .myAnimeList, .aniList, .kitsu, .shikimori, .mangaUpdates, .hikka, .comick:
            true
        case .bangumi, .komga, .kavita, .suwayomi:
            false
        }
    }
}
