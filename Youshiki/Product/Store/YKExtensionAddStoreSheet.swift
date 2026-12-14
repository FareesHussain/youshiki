import UIKit

/// Add a store by index URL. It fetches and shows the store name, badge and full signing
/// fingerprint before one explicit Add action. Adding a store never trusts or installs an extension.
final class YKExtensionAddStoreSheet: YKResultSheetController<ExtensionStoreRecord>, UITextFieldDelegate {
    private let registry: ExtensionStoreRegistry
    private let existingURLs: Set<String>
    private let initialURL: String?
    private let field = UITextField()
    private let statusLabel = UILabel()
    private let reviewStack = UIStackView()
    private let primary = YKExtensionTextButton(title: YKExtensionStrings.checkStore, filled: true)
    private let cancel = YKExtensionTextButton(title: YKExtensionStrings.cancel)
    private var fetched: FetchedExtensionStore?
    private var processing = false
    private var startedInitialCheck = false

    init(registry: ExtensionStoreRegistry, existingURLs: Set<String>, initialURL: String? = nil) {
        self.registry = registry
        self.existingURLs = existingURLs
        self.initialURL = initialURL
        super.init(nibName: nil, bundle: nil)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    override func viewDidLoad() {
        super.viewDidLoad()
        detent = .fit

        let heading = UILabel()
        heading.text = YKExtensionStrings.addStoreTitle
        heading.font = YKFont.title(22, .semibold)
        heading.adjustsFontForContentSizeCategory = true
        heading.textColor = YKTokens.textPrimary
        heading.numberOfLines = 0

        field.backgroundColor = YKTokens.surface
        field.layer.cornerRadius = 12
        field.textColor = YKTokens.textPrimary
        field.tintColor = YKTokens.accent
        field.font = YKFont.body(15)
        field.adjustsFontForContentSizeCategory = true
        field.attributedPlaceholder = NSAttributedString(
            string: "https://example.com/index.pb",
            attributes: [.foregroundColor: YKTokens.textTertiary])
        field.autocorrectionType = .no
        field.autocapitalizationType = .none
        field.keyboardType = .URL
        field.returnKeyType = .go
        field.delegate = self
        field.accessibilityLabel = YKExtensionStrings.storeIndexURL
        field.heightAnchor.constraint(greaterThanOrEqualToConstant: YKSpace.hitTarget).isActive = true
        field.leftView = UIView(frame: CGRect(x: 0, y: 0, width: 12, height: 1))
        field.leftViewMode = .always

        statusLabel.font = YKFont.caption(13)
        statusLabel.adjustsFontForContentSizeCategory = true
        statusLabel.textColor = YKTokens.textSecondary
        statusLabel.numberOfLines = 0

        reviewStack.axis = .vertical
        reviewStack.spacing = YKSpace.sm
        reviewStack.isHidden = true

        stack.addArrangedSubview(heading)
        stack.addArrangedSubview(field)
        stack.addArrangedSubview(statusLabel)
        stack.addArrangedSubview(reviewStack)

        primary.addAction(UIAction { [weak self] _ in self?.primaryTapped() }, for: .touchUpInside)
        cancel.addAction(UIAction { [weak self] _ in self?.dismissSheet() }, for: .touchUpInside)
        setFooter([cancel, primary])
        field.text = initialURL
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        guard !startedInitialCheck, let initialURL, !initialURL.isEmpty else { return }
        startedInitialCheck = true
        check()
    }

    private func primaryTapped() {
        guard !processing else { return }
        if let fetched {
            do {
                _ = try registry.upsert(fetched.record)
                finish(fetched.record)
            } catch {
                show(error.localizedDescription)
            }
        } else {
            check()
        }
    }

    private func check() {
        guard let url = normalizedURL() else {
            show(YKExtensionStrings.invalidStoreURL)
            return
        }
        if existingURLs.contains(url.absoluteString) {
            show(YKExtensionStrings.storeAlreadyAdded)
            return
        }
        processing = true
        field.isEnabled = false
        primary.isEnabled = false
        setPrimaryTitle(YKExtensionStrings.checkingStore)
        statusLabel.textColor = YKTokens.textSecondary
        statusLabel.text = YKExtensionStrings.readingStoreIndex
        reviewStack.isHidden = true
        Task { [weak self] in
            guard let self else { return }
            do {
                let fetched = try await ExtensionStore.fetchStore(url)
                self.fetched = fetched
                self.processing = false
                self.primary.isEnabled = true
                self.setPrimaryTitle(YKExtensionStrings.addStore)
                self.statusLabel.text = nil
                self.showReview(fetched)
            } catch {
                self.processing = false
                self.field.isEnabled = true
                self.primary.isEnabled = true
                self.setPrimaryTitle(YKExtensionStrings.tryAgain)
                self.show(error.localizedDescription)
            }
        }
    }

    private func normalizedURL() -> URL? {
        var text = (field.text ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return nil }
        if !text.contains("://") { text = "https://" + text }
        guard let url = URL(string: text), let scheme = url.scheme?.lowercased(),
              scheme == "https" || scheme == "http", url.host?.isEmpty == false else { return nil }
        return url
    }

    private func showReview(_ fetched: FetchedExtensionStore) {
        for view in reviewStack.arrangedSubviews { view.removeFromSuperview() }
        reviewStack.isHidden = false
        reviewStack.addArrangedSubview(label(fetched.record.name, font: YKFont.body(17, .semibold)))
        if fetched.record.badge != fetched.record.name {
            reviewStack.addArrangedSubview(label(fetched.record.badge, font: YKFont.caption(13)))
        }
        reviewStack.addArrangedSubview(label(
            YKExtensionStrings.extensionCount(fetched.extensions.count),
            font: YKFont.caption(13)))
        reviewStack.addArrangedSubview(label(YKExtensionStrings.signer.uppercased(), font: YKFont.caption(12, .semibold)))
        let signer = label(fetched.record.signingKey, font: .monospacedSystemFont(ofSize: 12, weight: .regular))
        signer.accessibilityLabel = "Signer SHA-256 \(fetched.record.signingKey)"
        reviewStack.addArrangedSubview(signer)
        reviewStack.addArrangedSubview(label(YKExtensionStrings.storeReviewNote, font: YKFont.caption(13)))
        if let website = fetched.record.websiteURL {
            reviewStack.addArrangedSubview(label(website.absoluteString, font: YKFont.caption(13)))
        }
        if let discord = fetched.record.discordURL {
            reviewStack.addArrangedSubview(label(discord.absoluteString, font: YKFont.caption(13)))
        }
        if fetched.record.isLegacy {
            reviewStack.addArrangedSubview(label(YKExtensionStrings.legacyRepository, font: YKFont.caption(13)))
        }
        contentDidChange()
    }

    private func label(_ text: String, font: UIFont) -> UILabel {
        let label = UILabel()
        label.text = text
        label.font = font
        label.adjustsFontForContentSizeCategory = true
        label.textColor = font.pointSize <= 13 ? YKTokens.textSecondary : YKTokens.textPrimary
        label.numberOfLines = 0
        return label
    }

    private func show(_ message: String) {
        statusLabel.textColor = YKTokens.destructive
        statusLabel.text = message
        contentDidChange()
    }

    private func setPrimaryTitle(_ title: String) {
        var configuration = primary.configuration
        configuration?.title = title
        primary.configuration = configuration
    }

    func textFieldShouldReturn(_ textField: UITextField) -> Bool {
        textField.resignFirstResponder()
        primaryTapped()
        return true
    }
}
