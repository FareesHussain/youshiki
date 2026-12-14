import UIKit

// MARK: - Notes

/// Markdown notes for one title. Saves 250 ms after the last edit and once when the
/// screen closes. A failed write keeps the text on screen and blocks the explicit back,
/// so a save error is never silent.
@MainActor
final class YKNotesViewController: YKViewController, UITextViewDelegate {
    private let context: YKAppContext
    private let manga: YKManga

    private let textView = UITextView()
    private let toolbar = UIStackView()
    private let countLabel = UILabel()
    private let statusLabel = UILabel()

    private var savedText = ""
    private var pendingSave: Task<Void, Never>?
    private var isClosing = false

    init(context: YKAppContext, manga: YKManga) {
        self.context = context
        self.manga = manga
        super.init(nibName: nil, bundle: nil)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    override func viewDidLoad() {
        super.viewDidLoad()
        let bar = YKTopBar(style: .pushed, title: YKText("Notes", key: "action_notes"))
        bar.onBack = { [weak self] in self?.attemptClose() }
        installTopBar(bar)
        build()
        load()
    }

    override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)
        // Covers the swipe-back gesture, which does not run `onBack`.
        pendingSave?.cancel()
        Task { await flush() }
    }

    private func build() {
        textView.backgroundColor = .clear
        textView.textColor = YKTokens.textPrimary
        textView.font = YKFont.body(16)
        textView.adjustsFontForContentSizeCategory = true
        textView.textContainerInset = UIEdgeInsets(top: YKSpace.base, left: YKSpace.base,
                                                  bottom: YKSpace.base, right: YKSpace.base)
        textView.keyboardDismissMode = .interactive
        textView.delegate = self
        textView.disableOverscroll()
        textView.accessibilityLabel = YKText("Notes", key: "action_notes")
        textView.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(textView)
        primaryScrollView = textView

        toolbar.axis = .horizontal
        toolbar.spacing = YKSpace.xs
        toolbar.alignment = .center
        toolbar.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(toolbar)
        for action in YKNotesAction.allCases {
            let button = YKIconButton(symbol: action.symbol, label: action.title,
                                      identifier: "notes.\(action.rawValue)") { [weak self] in
                self?.apply(action)
            }
            toolbar.addArrangedSubview(button)
        }
        toolbar.addArrangedSubview(UIView())

        countLabel.font = YKFont.caption(12)
        countLabel.textColor = YKTokens.textTertiary
        countLabel.textAlignment = .right
        countLabel.adjustsFontForContentSizeCategory = true
        toolbar.addArrangedSubview(countLabel)

        statusLabel.font = YKFont.caption(12)
        statusLabel.textColor = YKTokens.destructive
        statusLabel.numberOfLines = 0
        statusLabel.isHidden = true
        statusLabel.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(statusLabel)

        NSLayoutConstraint.activate([
            textView.topAnchor.constraint(equalTo: view.topAnchor),
            textView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            textView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            textView.bottomAnchor.constraint(equalTo: toolbar.topAnchor, constant: -YKSpace.sm),
            toolbar.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: YKSpace.screen),
            toolbar.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -YKSpace.screen),
            toolbar.bottomAnchor.constraint(equalTo: view.keyboardLayoutGuide.topAnchor, constant: -YKSpace.sm),
            toolbar.heightAnchor.constraint(greaterThanOrEqualToConstant: YKSpace.hitTarget),
            statusLabel.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: YKSpace.screen),
            statusLabel.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -YKSpace.screen),
            statusLabel.bottomAnchor.constraint(equalTo: toolbar.topAnchor, constant: -YKSpace.xs),
        ])
    }

    private func load() {
        Task {
            do {
                let snapshot = try await context.reading.snapshot()
                let notes = snapshot.notes[manga.id] ?? ""
                savedText = notes
                textView.text = notes
                updateCount()
            } catch {
                statusLabel.text = YKText("Cannot read the saved notes.") + " " + error.localizedDescription
                statusLabel.isHidden = false
            }
        }
    }

    // MARK: Editing

    private func apply(_ action: YKNotesAction) {
        let result = YKNotesFormatter.apply(action, to: textView.text, selection: textView.selectedRange)
        textView.text = result.text
        textView.selectedRange = result.selection
        updateCount()
        scheduleSave()
    }

    func textViewDidChange(_ textView: UITextView) {
        updateCount()
        scheduleSave()
    }

    private func updateCount() {
        countLabel.text = String((textView.text as NSString).length)
    }

    private func scheduleSave() {
        pendingSave?.cancel()
        pendingSave = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(250))
            guard !Task.isCancelled else { return }
            await self?.flush()
        }
    }

    /// Writes the current text now. It always reads the live text, so a late call never
    /// writes an older version. Returns false when the write failed.
    @discardableResult
    private func flush() async -> Bool {
        pendingSave?.cancel()
        pendingSave = nil
        let text = textView.text ?? ""
        guard text != savedText else { return statusLabel.isHidden }
        let id = manga.id
        do {
            try await context.reading.update { state in
                if text.isEmpty {
                    state.notes.removeValue(forKey: id)
                } else {
                    state.notes[id] = text
                }
            }
            savedText = text
            statusLabel.isHidden = true
            NotificationCenter.default.post(name: .ykReadingChanged, object: nil)
            return true
        } catch {
            statusLabel.text = YKText("Cannot save the notes.") + " " + error.localizedDescription
            statusLabel.isHidden = false
            return false
        }
    }

    private func attemptClose() {
        guard !isClosing else { return }
        isClosing = true
        Task { [self] in
            let saved = await flush()
            isClosing = false
            guard saved else {
                YKAlert.present(
                    title: YKText("Notes are not saved"),
                    message: statusLabel.text,
                    actions: [
                        YKAlertAction(YKText("Try again")) { [weak self] in self?.attemptClose() },
                        YKAlertAction(YKText("Keep editing"), style: .cancel),
                    ],
                    from: view)
                return
            }
            navigationController?.popViewController(animated: true)
        }
    }
}

// MARK: - Metadata editor

/// Design frame 48: the edited values override what the source returns. The source copy
/// stays in `mangas[manga.id]`, so Reset restores it.
@MainActor
final class YKMetadataEditorViewController: YKViewController, UITextFieldDelegate {
    private let context: YKAppContext
    private let manga: YKManga

    private let scroll = UIScrollView()
    private let stack = UIStackView()
    private let titleField = UITextField()
    private let authorField = UITextField()
    private let artistField = UITextField()
    private let genreField = UITextField()
    private let genrePills = UIStackView()
    private let descriptionView = UITextView()
    private let statusRow = YKCycleRow(title: "Status")
    private var genres: [String] = []

    init(context: YKAppContext, manga: YKManga) {
        self.context = context
        self.manga = manga
        super.init(nibName: nil, bundle: nil)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    override func viewDidLoad() {
        super.viewDidLoad()
        let bar = YKTopBar(style: .pushed, title: YKText("Edit manga"), actions: [
            YKTopBar.Action(id: "save", symbol: "checkmark", label: YKText("Save changes")) { [weak self] in
                self?.save()
            },
        ])
        installTopBar(bar)
        build()
        load()
    }

    private func build() {
        scroll.disableOverscroll()
        scroll.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(scroll)
        primaryScrollView = scroll
        stack.axis = .vertical
        stack.spacing = YKSpace.md
        stack.translatesAutoresizingMaskIntoConstraints = false
        scroll.addSubview(stack)
        NSLayoutConstraint.activate([
            scroll.topAnchor.constraint(equalTo: view.topAnchor),
            scroll.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            scroll.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            scroll.bottomAnchor.constraint(equalTo: view.keyboardLayoutGuide.topAnchor),
            stack.topAnchor.constraint(equalTo: scroll.contentLayoutGuide.topAnchor, constant: YKSpace.base),
            stack.bottomAnchor.constraint(equalTo: scroll.contentLayoutGuide.bottomAnchor, constant: -YKSpace.xl),
            stack.leadingAnchor.constraint(equalTo: scroll.frameLayoutGuide.leadingAnchor, constant: YKSpace.screen),
            stack.trailingAnchor.constraint(equalTo: scroll.frameLayoutGuide.trailingAnchor, constant: -YKSpace.screen),
        ])

        addField(YKText("Title"), field: titleField)
        addField(YKText("Author"), field: authorField)
        addField(YKText("Artist"), field: artistField)
        addSectionLabel(YKText("Status"))
        statusRow.onTap = { [weak self] in self?.cycleStatus() }
        stack.addArrangedSubview(statusRow)

        addSectionLabel(YKText("Genres"))
        genrePills.axis = .horizontal
        genrePills.spacing = YKSpace.sm
        genrePills.alignment = .center
        stack.addArrangedSubview(genrePills)

        genreField.placeholder = YKText("Add a genre")
        genreField.font = YKFont.body(15)
        genreField.textColor = YKTokens.textPrimary
        genreField.backgroundColor = YKTokens.surface
        genreField.layer.cornerRadius = YKRadius.control
        genreField.leftView = UIView(frame: CGRect(x: 0, y: 0, width: YKSpace.md, height: 1))
        genreField.leftViewMode = .always
        genreField.rightView = makeAddGenreButton()
        genreField.rightViewMode = .always
        genreField.heightAnchor.constraint(greaterThanOrEqualToConstant: YKSpace.hitTarget).isActive = true
        genreField.delegate = self
        genreField.accessibilityLabel = YKText("Add a genre")
        stack.addArrangedSubview(genreField)

        addSectionLabel(YKText("Description"))
        descriptionView.font = YKFont.body(15)
        descriptionView.textColor = YKTokens.textPrimary
        descriptionView.backgroundColor = YKTokens.surface
        descriptionView.layer.cornerRadius = YKRadius.control
        descriptionView.textContainerInset = UIEdgeInsets(top: YKSpace.md, left: YKSpace.sm,
                                                         bottom: YKSpace.md, right: YKSpace.sm)
        descriptionView.disableOverscroll()
        descriptionView.accessibilityLabel = YKText("Description")
        descriptionView.heightAnchor.constraint(greaterThanOrEqualToConstant: 140).isActive = true
        stack.addArrangedSubview(descriptionView)

        let reset = YKDetailSheet.plainButton(YKText("Reset to source values"))
        reset.contentHorizontalAlignment = .leading
        reset.addAction(UIAction { [weak self] _ in self?.reset() }, for: .touchUpInside)
        stack.addArrangedSubview(reset)

        let footer = UILabel()
        footer.text = YKText("Edited fields override what the source returns. "
            + "The source copy is kept for a reset.")
        footer.font = YKFont.caption(12)
        footer.textColor = YKTokens.textTertiary
        footer.numberOfLines = 0
        stack.addArrangedSubview(footer)
        rebuildGenres()
    }

    private func addSectionLabel(_ text: String) {
        let label = UILabel()
        label.text = text.uppercased()
        label.font = YKFont.caption(12, .semibold)
        label.textColor = YKTokens.faint
        stack.addArrangedSubview(label)
    }

    private func addField(_ title: String, field: UITextField) {
        addSectionLabel(title)
        field.font = YKFont.body(15)
        field.textColor = YKTokens.textPrimary
        field.backgroundColor = YKTokens.surface
        field.layer.cornerRadius = YKRadius.control
        field.leftView = UIView(frame: CGRect(x: 0, y: 0, width: YKSpace.md, height: 1))
        field.leftViewMode = .always
        field.heightAnchor.constraint(greaterThanOrEqualToConstant: YKSpace.hitTarget).isActive = true
        field.autocorrectionType = .no
        field.accessibilityLabel = title
        stack.addArrangedSubview(field)
    }

    private func makeAddGenreButton() -> UIView {
        let add = YKDetailSheet.plainButton(YKText("Add"))
        add.titleLabel?.font = YKFont.body(14, .semibold)
        add.addAction(UIAction { [weak self] _ in self?.addGenre() }, for: .touchUpInside)
        add.widthAnchor.constraint(equalToConstant: 72).isActive = true
        return add
    }

    private func load() {
        Task {
            var options: [String: YKValue] = [:]
            if let snapshot = try? await context.reading.snapshot() {
                options = snapshot.mangaOptions[manga.id] ?? [:]
            }
            let display = YKMangaDisplay(manga: manga, options: options)
            titleField.text = display.title
            authorField.text = display.author
            artistField.text = display.artist
            descriptionView.text = display.description
            genres = display.genres
            statusRow.update(value: YKMangaDisplay.statusText(display.status))
            status = display.status
            rebuildGenres()
        }
    }

    private var status = 0

    private func rebuildGenres() {
        for view in genrePills.arrangedSubviews { view.removeFromSuperview() }
        for genre in genres {
            let pill = YKGenrePill(title: genre + "  ×") { [weak self] _ in
                guard let self else { return }
                self.genres.removeAll { $0 == genre }
                self.rebuildGenres()
            }
            pill.accessibilityHint = YKText("Removes this genre")
            genrePills.addArrangedSubview(pill)
        }
        if genres.isEmpty {
            let empty = UILabel()
            empty.text = YKText("No genres")
            empty.font = YKFont.caption(12)
            empty.textColor = YKTokens.faint
            genrePills.addArrangedSubview(empty)
        }
    }

    private func addGenre() {
        let value = (genreField.text ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        guard !value.isEmpty, !genres.contains(value) else { return }
        genres.append(value)
        genreField.text = ""
        rebuildGenres()
    }

    private func cycleStatus() {
        let values = YKMangaDisplay.statusOptions
        let next = values.firstIndex { $0.value == status }.map { values[($0 + 1) % values.count].value } ?? 0
        status = next
        statusRow.update(value: YKMangaDisplay.statusText(status))
    }

    private func save() {
        let title = (titleField.text ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        guard !title.isEmpty else {
            YKAlert.present(title: YKText("A title is required"),
                            actions: [YKAlertAction(YKText("OK", key: "action_ok"))], from: view)
            return
        }
        addGenre()
        let author = (authorField.text ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        let artist = (artistField.text ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        let overrides: [String: YKValue] = [
            "title": .string(title),
            "author": author.isEmpty ? .null : .string(author),
            "artist": artist.isEmpty ? .null : .string(artist),
            "status": .int(status),
            "genres": .array(genres.map(YKValue.string)),
            "description": .string(descriptionView.text ?? ""),
        ]
        let id = manga.id
        let key = YKMangaDisplay.overrideKey
        Task {
            do {
                try await context.reading.update { state in
                    var current = state.mangaOptions[id] ?? [:]
                    current[key] = .object(overrides)
                    state.mangaOptions[id] = current
                }
                NotificationCenter.default.post(name: .ykReadingChanged, object: nil)
                navigationController?.popViewController(animated: true)
            } catch {
                YKAlert.present(title: YKText("Cannot save the metadata"), message: error.localizedDescription,
                                actions: [YKAlertAction(YKText("OK", key: "action_ok"))], from: view)
            }
        }
    }

    private func reset() {
        let id = manga.id
        let key = YKMangaDisplay.overrideKey
        Task {
            do {
                try await context.reading.update { state in
                    state.mangaOptions[id]?.removeValue(forKey: key)
                    if state.mangaOptions[id]?.isEmpty == true {
                        state.mangaOptions[id] = nil
                    }
                }
                NotificationCenter.default.post(name: .ykReadingChanged, object: nil)
                navigationController?.popViewController(animated: true)
            } catch {
                YKAlert.present(title: YKText("Cannot reset the metadata"), message: error.localizedDescription,
                                actions: [YKAlertAction(YKText("OK", key: "action_ok"))], from: view)
            }
        }
    }

    func textFieldShouldReturn(_ textField: UITextField) -> Bool {
        if textField === genreField {
            addGenre()
        }
        textField.resignFirstResponder()
        return true
    }
}
