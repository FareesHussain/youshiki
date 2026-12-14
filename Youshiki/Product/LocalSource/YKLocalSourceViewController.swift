import UniformTypeIdentifiers
import UIKit

/// Local folders and comic archives. Real files on disk, real sizes, OS document picker.
@MainActor
final class YKLocalSourceViewController: YKViewController, UIDocumentPickerDelegate {
    private let context: YKAppContext
    private let service: YKLocalSourceService
    private let listView = YKSettingsListView()
    private let infoView = YKSettingInfoView("")
    private lazy var importButton = YKSettingsButton(title: YKText("Import folder or archive"))
    private let mangaStack = UIStackView()
    private lazy var emptyView = YKSettingInfoView(YKText("No local folder or archive yet."))
    private var mangas: [YKManga] = []
    private var importing = false

    init(context: YKAppContext) {
        self.context = context
        service = YKLocalSourceService(context: context)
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
        installTopBar(YKTopBar(style: .pushed, title: YKText("Local source", key: "local_source"),
                               actions: [.init(id: "refresh", symbol: "arrow.clockwise",
                                               label: YKText("Refresh")) { [weak self] in self?.reload() }]))

        let storage = YKSettingsSectionView(title: YKText("Storage", key: "pref_storage_usage"))
        storage.add(infoView)
        storage.add(YKSettingInfoView(YKText("Files stay in \(YKLocalSource.baseDirectoryName) inside the app data. Archive pages are checked before they are read; no text page is converted.")))
        listView.addSection(storage)

        let actions = YKSettingsSectionView(title: nil)
        importButton.addTarget(self, action: #selector(importTapped), for: .touchUpInside)
        actions.add(importButton)
        listView.addSection(actions)

        mangaStack.axis = .vertical
        mangaStack.spacing = YKSpace.sm
        let section = YKSettingsSectionView(title: YKText("Titles"))
        section.add(mangaStack)
        section.add(emptyView)
        listView.addSection(section)

        reload()
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        reload()
    }

    private func reload() {
        Task { [self] in
            do {
                mangas = try await service.mangas()
                let bytes = await service.storageBytes()
                infoView.setText(YKText("Local files: \(ByteCountFormatter.string(fromByteCount: bytes, countStyle: .file))"))
                for view in mangaStack.arrangedSubviews {
                    mangaStack.removeArrangedSubview(view)
                    view.removeFromSuperview()
                }
                emptyView.isHidden = !mangas.isEmpty
                for manga in mangas {
                    let chapters = (try? await service.chapters(mangaURL: manga.url)) ?? []
                    let row = YKSettingRow(
                        symbol: "folder", title: manga.title,
                        subtitle: "\(chapters.count) " + YKText("chapters")
                            + (manga.author.map { " · \($0)" } ?? ""),
                        accessory: .chevron, identifier: "local.\(manga.url)"
                    )
                    row.onActivate = { [weak self] in
                        guard let self else { return }
                        self.navigationController?.pushViewController(
                            YKMangaDetailViewController(context: self.context,
                                                        sourceID: YKLocalSource.sourceID,
                                                        mangaURL: manga.url,
                                                        seed: manga),
                            animated: true
                        )
                    }
                    mangaStack.addArrangedSubview(row)
                }
            } catch {
                infoView.setError(error.localizedDescription)
            }
        }
    }

    @objc private func importTapped() {
        guard !importing else { return }
        let picker = UIDocumentPickerViewController(
            forOpeningContentTypes: [.folder, .zip, .data], asCopy: false
        )
        picker.delegate = self
        picker.allowsMultipleSelection = false
        present(picker, animated: true)
    }

    func documentPicker(_ controller: UIDocumentPickerViewController, didPickDocumentsAt urls: [URL]) {
        guard let url = urls.first, !importing else { return }
        importing = true
        importButton.isEnabled = false
        infoView.setText(YKText("Importing…"))
        Task {
            defer {
                importing = false
                importButton.isEnabled = true
            }
            do {
                let result = try await service.importItem(at: url)
                var text = "\(result.mangas.count) " + YKText("titles")
                    + " · \(result.chapters) " + YKText("chapters")
                    + " · " + ByteCountFormatter.string(fromByteCount: result.bytes, countStyle: .file)
                if !result.warnings.isEmpty { text += "\n" + result.warnings.joined(separator: "\n") }
                infoView.setText(text)
                reload()
            } catch {
                infoView.setError(error.localizedDescription)
            }
        }
    }
}
