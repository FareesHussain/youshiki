import UniformTypeIdentifiers
import UIKit

/// Backup and restore, pushed from Settings → Data and storage.
@MainActor
final class YKBackupViewController: YKViewController, UIDocumentPickerDelegate {
    private let context: YKAppContext
    private let service: YKBackupService
    private let listView = YKSettingsListView()
    private let statusView = YKSettingInfoView("")
    private let filesStack = UIStackView()
    private lazy var filesSection = YKSettingsSectionView(title: YKText("Backups"))
    private lazy var createRow = YKSettingRow(
        symbol: "arrow.up.doc",
        title: YKText("Create backup", key: "pref_create_backup"),
        subtitle: YKText("Writes a .tachibk file. Mihon can restore it."),
        accessory: .chevron,
        identifier: "backup.create"
    )
    private lazy var restoreRow = YKSettingRow(
        symbol: "arrow.down.doc",
        title: YKText("Restore backup", key: "pref_restore_backup"),
        subtitle: YKText("Mihon .tachibk or Youshiki. Restore merges and never erases."),
        accessory: .chevron,
        identifier: "backup.restore"
    )
    private lazy var frequencyRow = YKSettingRow(
        symbol: "clock.arrow.circlepath",
        title: YKText("Backup frequency"),
        subtitle: nil,
        accessory: .value,
        identifier: "backup.frequency"
    )
    private let storageView = YKSettingInfoView("")
    private lazy var csvRow = YKSettingRow(
        symbol: "tablecells",
        title: YKText("Export library as CSV"),
        subtitle: YKText("One row per library entry. Opens the share sheet."),
        accessory: .chevron,
        identifier: "backup.csv"
    )
    private var options = YKBackupOptions()
    private var rows: [String: YKSettingRow] = [:]
    private var running = false

    init(context: YKAppContext) {
        self.context = context
        service = YKBackupService(context: context)
        super.init(nibName: nil, bundle: nil)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    override func viewDidLoad() {
        super.viewDidLoad()
        listView.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(listView)
        NSLayoutConstraint.activate([
            listView.topAnchor.constraint(equalTo: view.topAnchor),
            listView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            listView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            listView.bottomAnchor.constraint(equalTo: view.bottomAnchor),
        ])
        primaryScrollView = listView.scrollView
        installTopBar(YKTopBar(style: .pushed, title: YKText("Backup")))

        statusView.setText(YKText("Ready."))
        listView.addSection(statusSection())

        let choice = YKSettingsSectionView(title: YKText("What do you want to backup?", key: "backup_choice"))
        choice.add(YKSettingInfoView(YKText(
            "These choices apply to the next backup. They are not saved, and a restore never changes them.")))
        let definitions: [(String, String, String?, String)] = [
            ("libraryEntries", YKText("Library entries", key: "manga"), nil, "backup.library"),
            ("chapters", YKText("Chapters", key: "chapters"), nil, "backup.chapters"),
            ("tracking", YKText("Tracking", key: "track"), nil, "backup.tracking"),
            ("history", YKText("History", key: "history"), nil, "backup.history"),
            ("readEntries", YKText("All read entries", key: "non_library_settings"), nil, "backup.read"),
            ("categories", YKText("Categories", key: "categories"), nil, "backup.categories"),
            ("appSettings", YKText("App settings", key: "app_settings"), nil, "backup.app"),
            ("extensionStores", YKText("Extension stores", key: "extension_stores"), nil, "backup.stores"),
            ("sourceSettings", YKText("Source settings", key: "source_settings"), nil, "backup.source"),
            ("privateSettings", YKText("Include private settings"),
             YKText("Tracker tokens never enter a backup; this app keeps credentials in Keychain."), "backup.private"),
        ]
        for (name, title, subtitle, identifier) in definitions {
            let row = YKSettingRow(symbol: name == "privateSettings" ? "lock" : "checkmark.circle",
                                   title: title, subtitle: subtitle, accessory: .toggle,
                                   identifier: identifier)
            row.setOn(boolValue(name))
            row.onActivate = { [weak self, weak row] in
                guard let self, let row else { return }
                self.setValue(name, row.isOn)
                self.updateEnabledState()
            }
            rows[name] = row
            choice.add(row)
        }
        listView.addSection(choice)

        let actions = YKSettingsSectionView(title: nil)
        createRow.onActivate = { [weak self] in self?.createBackup() }
        actions.add(createRow)
        restoreRow.onActivate = { [weak self] in self?.pickBackup() }
        actions.add(restoreRow)
        actions.add(csvRow)
        csvRow.onActivate = { [weak self] in self?.exportCSV() }
        listView.addSection(actions)

        let automatic = YKSettingsSectionView(title: YKText("Automatic backups"))
        frequencyRow.onActivate = { [weak self] in self?.showFrequency() }
        automatic.add(frequencyRow)
        // No iCloud entitlement ships in this build. The row states that limit and offers no switch.
        let icloud = YKSettingRow(
            symbol: "icloud",
            title: YKText("Back up to iCloud Drive"),
            subtitle: YKText("Not available. This build has no iCloud entitlement."),
            accessory: .none,
            identifier: "backup.icloud"
        )
        icloud.setUnavailable(true)
        automatic.add(icloud)
        automatic.add(YKSettingInfoView(YKText(
            "An automatic backup runs while the app is open. Off writes a backup only when you start one here.")))
        listView.addSection(automatic)

        filesStack.axis = .vertical
        filesStack.spacing = YKSpace.sm
        filesSection.add(filesStack)
        listView.addSection(filesSection)
        let storage = YKSettingsSectionView(title: YKText("Storage", key: "pref_storage_usage"))
        storage.add(storageView)
        listView.addSection(storage)

        updateEnabledState()
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        reload()
    }

    // MARK: State

    private func statusSection() -> YKSettingsSectionView {
        let section = YKSettingsSectionView(title: YKText("Status"))
        section.add(statusView)
        return section
    }

    private func boolValue(_ name: String) -> Bool {
        switch name {
        case "libraryEntries": options.libraryEntries
        case "chapters": options.chapters
        case "tracking": options.tracking
        case "history": options.history
        case "readEntries": options.readEntries
        case "categories": options.categories
        case "appSettings": options.appSettings
        case "extensionStores": options.extensionStores
        case "sourceSettings": options.sourceSettings
        case "privateSettings": options.privateSettings
        default: false
        }
    }

    private func setValue(_ name: String, _ value: Bool) {
        switch name {
        case "libraryEntries": options.libraryEntries = value
        case "chapters": options.chapters = value
        case "tracking": options.tracking = value
        case "history": options.history = value
        case "readEntries": options.readEntries = value
        case "categories": options.categories = value
        case "appSettings": options.appSettings = value
        case "extensionStores": options.extensionStores = value
        case "sourceSettings": options.sourceSettings = value
        case "privateSettings": options.privateSettings = value
        default: break
        }
    }

    private func updateEnabledState() {
        for name in ["chapters", "tracking", "history", "readEntries"] {
            rows[name]?.isEnabled = options.libraryEntries
        }
        createRow.isEnabled = !running && (options.libraryEntries || options.categories
            || options.appSettings || options.extensionStores || options.sourceSettings)
        restoreRow.isEnabled = !running
        csvRow.isEnabled = !running
    }

    private func showFrequency() {
        let current = context.preferences.int(YKPref.backupInterval, default: 12)
        let options = YKSettingOptions.backupIntervals
        let sheet = YKChoiceSheet(
            title: YKText("Backup frequency"),
            message: YKText("The app writes an automatic backup while it is open. A skipped interval waits for the next launch."),
            options: options,
            selectedID: String(current)
        ) { [weak self] id in
            guard let self, let value = Int(id) else { return }
            self.context.preferences.set(value, for: YKPref.backupInterval)
            self.reload()
        }
        YKSheetController.present(sheet, from: self)
    }

    private func reload() {
        Task {
            do {
                let files = try service.backupFiles()
                for view in filesStack.arrangedSubviews {
                    filesStack.removeArrangedSubview(view)
                    view.removeFromSuperview()
                }
                if files.isEmpty {
                    filesStack.addArrangedSubview(YKSettingInfoView(YKText("No backup file yet.")))
                } else {
                    for file in files.prefix(8) {
                        filesStack.addArrangedSubview(YKSettingInfoView(
                            "\(file.name) · \(Self.bytes(file.bytes))"
                        ))
                    }
                }
                let storage = try await service.storageSummary()
                storageView.setText(YKText(
                    "Backups \(Self.bytes(storage.backupBytes)) · Downloads \(Self.bytes(storage.downloadBytes)) · Free \(Self.bytes(storage.freeBytes))"
                ))
                let interval = context.preferences.int(YKPref.backupInterval, default: 12)
                frequencyRow.setDetail(YKText(
                    YKSettingOptions.title(YKSettingOptions.backupIntervals, for: String(interval))))
                let last = context.preferences.int(YKPref.lastAutoBackup, default: 0)
                let lastText = last > 0
                    ? Date(timeIntervalSince1970: Double(last) / 1000).formatted(date: .abbreviated, time: .shortened)
                    : YKText("Never")
                statusView.setText(interval > 0
                    ? YKText("Automatic backup: every \(interval) h · last \(lastText)")
                    : YKText("Automatic backup: Off · last \(lastText)"))
            } catch {
                statusView.setError(error.localizedDescription)
            }
        }
    }

    private static func bytes(_ value: Int64) -> String {
        ByteCountFormatter.string(fromByteCount: value, countStyle: .file)
    }

    // MARK: Actions

    private func createBackup() {
        guard !running else { return }
        running = true
        updateEnabledState()
        statusView.setText(YKText("Creating backup", key: "creating_backup"))
        Task {
            defer {
                running = false
                updateEnabledState()
            }
            do {
                let result = try await service.create(options: options)
                statusView.setText(YKText("Backup created", key: "backup_created")
                    + " · \(Self.bytes(result.bytes)) · \(result.mangas) " + YKText("entries"))
                reload()
            } catch {
                statusView.setError(error.localizedDescription)
            }
        }
    }

    private func pickBackup() {
        let types: [UTType] = [.data, .zip]
        let picker = UIDocumentPickerViewController(forOpeningContentTypes: types, asCopy: true)
        picker.delegate = self
        picker.allowsMultipleSelection = false
        present(picker, animated: true)
    }

    func documentPicker(_ controller: UIDocumentPickerViewController, didPickDocumentsAt urls: [URL]) {
        guard let url = urls.first else { return }
        preview(url)
    }

    private func preview(_ url: URL) {
        let scoped = url.startAccessingSecurityScopedResource()
        let local = FileManager.default.temporaryDirectory
            .appendingPathComponent("restore-\(UUID().uuidString).tachibk")
        do {
            try FileManager.default.copyItem(at: url, to: local)
        } catch {
            if scoped { url.stopAccessingSecurityScopedResource() }
            statusView.setError(error.localizedDescription)
            return
        }
        if scoped { url.stopAccessingSecurityScopedResource() }
        statusView.setText(YKText("Reading backup…"))
        Task { [self] in
            do {
                let preview = try await service.preview(fileURL: local)
                let sheet = YKBackupPreviewSheet(service: service, preview: preview)
                sheet.onRestore = { [weak self] result in
                    try? FileManager.default.removeItem(at: local)
                    self?.statusView.setText(YKText("Restore completed", key: "restore_completed")
                        + " · \(result.mangas) " + YKText("entries"))
                    self?.reload()
                }
                sheet.onCancel = {
                    try? FileManager.default.removeItem(at: local)
                }
                YKSheetController.present(sheet, from: self)
            } catch {
                try? FileManager.default.removeItem(at: local)
                statusView.setError(error.localizedDescription)
            }
        }
    }

    private func exportCSV() {
        guard !running else { return }
        running = true
        updateEnabledState()
        Task {
            defer {
                running = false
                updateEnabledState()
            }
            do {
                let result = try await service.exportCSV()
                let share = UIActivityViewController(activityItems: [result.url], applicationActivities: nil)
                share.popoverPresentationController?.sourceView = self.view
                share.popoverPresentationController?.sourceRect = self.view.bounds
                self.present(share, animated: true)
            } catch {
                statusView.setError(error.localizedDescription)
            }
        }
    }
}

/// Preview plus the five restore choices. Restore merges; it never erases current data.
@MainActor
final class YKBackupPreviewSheet: YKSheetController {
    private let service: YKBackupService
    private let previewValue: YKBackupPreview
    private var options = YKRestoreOptions()
    private var choices: [String: YKChoiceRow] = [:]
    var onRestore: ((YKRestoreResult) -> Void)?
    var onCancel: (() -> Void)?

    init(service: YKBackupService, preview: YKBackupPreview) {
        self.service = service
        previewValue = preview
        super.init(nibName: nil, bundle: nil)
        detent = .full
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    override func viewDidLoad() {
        super.viewDidLoad()
        let title = UILabel()
        title.text = YKText("Restore backup", key: "pref_restore_backup")
        title.font = YKFont.title(22, .semibold)
        title.adjustsFontForContentSizeCategory = true
        title.textColor = YKTokens.textPrimary
        title.numberOfLines = 0
        stack.addArrangedSubview(title)

        let info = YKSettingInfoView(Self.summary(previewValue))
        stack.addArrangedSubview(info)
        if !previewValue.missingSources.isEmpty {
            stack.addArrangedSubview(YKSettingInfoView(
                YKText("Missing sources:", key: "backup_restore_missing_sources") + "\n"
                    + previewValue.missingSources.joined(separator: "\n")))
        }
        if !previewValue.missingTrackers.isEmpty {
            stack.addArrangedSubview(YKSettingInfoView(
                YKText("Trackers not logged into:", key: "backup_restore_missing_trackers") + "\n"
                    + previewValue.missingTrackers.joined(separator: "\n")))
        }
        if !previewValue.missingSources.isEmpty || !previewValue.missingTrackers.isEmpty {
            stack.addArrangedSubview(YKSettingInfoView(YKText(
                "You may need to install any missing extensions and log in to tracking services afterwards to use them.",
                key: "backup_restore_content_full")))
        }

        let definitions: [(String, String)] = [
            ("libraryEntries", YKText("Library entries", key: "manga")),
            ("categories", YKText("Categories", key: "categories")),
            ("appSettings", YKText("App settings", key: "app_settings")),
            ("extensionStores", YKText("Extension stores", key: "extension_stores")),
            ("sourceSettings", YKText("Source settings", key: "source_settings")),
        ]
        for (name, title) in definitions {
            let row = YKChoiceRow(kind: .check, title: title)
            row.isSelected = value(name)
            row.accessibilityIdentifier = name
            row.addTarget(self, action: #selector(choiceChanged(_:)), for: .valueChanged)
            choices[name] = row
            stack.addArrangedSubview(row)
        }

        let cancel = YKSettingsButton(title: YKText("Cancel"), emphasis: .plain)
        cancel.addTarget(self, action: #selector(cancelTapped), for: .touchUpInside)
        let restore = YKSettingsButton(title: YKText("Restore", key: "pref_restore_backup"))
        restore.addTarget(self, action: #selector(restoreTapped), for: .touchUpInside)
        setFooter([restore, cancel])
    }

    private static func summary(_ preview: YKBackupPreview) -> String {
        "\(preview.libraryEntries) " + YKText("library entries")
            + " · \(preview.chapters) " + YKText("chapters")
            + " · \(preview.history) " + YKText("history")
            + " · \(preview.tracking) " + YKText("tracking")
            + "\n\(preview.categories) " + YKText("categories")
            + " · \(preview.sources.count) " + YKText("sources")
            + " · \(preview.preferences) " + YKText("settings")
            + " · \(preview.extensionStores) " + YKText("stores")
            + "\n" + ByteCountFormatter.string(fromByteCount: preview.fileBytes, countStyle: .file)
    }

    private func value(_ name: String) -> Bool {
        switch name {
        case "libraryEntries": options.libraryEntries
        case "categories": options.categories
        case "appSettings": options.appSettings
        case "extensionStores": options.extensionStores
        case "sourceSettings": options.sourceSettings
        default: false
        }
    }

    private func setValue(_ name: String, _ value: Bool) {
        switch name {
        case "libraryEntries": options.libraryEntries = value
        case "categories": options.categories = value
        case "appSettings": options.appSettings = value
        case "extensionStores": options.extensionStores = value
        case "sourceSettings": options.sourceSettings = value
        default: break
        }
    }

    @objc private func choiceChanged(_ row: YKChoiceRow) {
        guard let name = row.accessibilityIdentifier else { return }
        setValue(name, row.isSelected)
    }

    @objc private func cancelTapped() {
        onCancel?()
        dismissSheet()
    }

    @objc private func restoreTapped() {
        guard options.canRestore() else {
            YKAlert.present(title: YKText("Select at least one item to include."),
                            actions: [YKAlertAction(YKText("OK"))], from: view)
            return
        }
        setFooter([], spacing: 0)
        let progress = UILabel()
        progress.text = YKText("Restoring backup", key: "restoring_backup")
        progress.font = YKFont.body(15)
        progress.textColor = YKTokens.textSecondary
        stack.addArrangedSubview(progress)
        contentDidChange()
        Task {
            do {
                let result = try await service.restore(fileURL: previewValue.url, options: options)
                dismissSheet()
                onRestore?(result)
                if !result.warnings.isEmpty {
                    let message = result.warnings.prefix(6).joined(separator: "\n")
                    YKAlert.present(title: YKText("Restore completed", key: "restore_completed"),
                                    message: message,
                                    actions: [YKAlertAction(YKText("OK"))])
                }
            } catch {
                YKAlert.present(title: YKText("Restoring backup failed", key: "restoring_backup_error"),
                                message: error.localizedDescription,
                                actions: [YKAlertAction(YKText("OK"))], from: view)
                dismissSheet()
            }
        }
    }
}
