import UIKit

/// Everything the trust sheet shows. It carries the exact package and signer the owner approves.
struct YKExtensionTrustRequest: Sendable, Hashable {
    var packageName: String
    var name: String
    var versionName: String
    var versionCode: Int64
    var libraryVersion: String
    var signer: String
    var warning: StoreExtension.Warning
    var storeName: String?
    var installedVersionCode: Int64?
    var action: Action
    /// SHA-256 of the exact APK that was inspected. nil for a trust-only approval.
    var apkSHA256: String? = nil
    /// True when this package and signer already have an explicit trust record.
    var signerTrusted: Bool = false

    enum Action: Sendable, Hashable {
        case install
        case update
        case trustOnly
    }

    @MainActor
    var confirmTitle: String {
        switch action {
        case .install:
            return signerTrusted ? YKExtensionStrings.install : YKExtensionStrings.trustAndInstall
        case .update:
            return signerTrusted ? YKExtensionStrings.update : YKExtensionStrings.trustAndInstall
        case .trustOnly:
            return YKExtensionStrings.trustSigner
        }
    }

    @MainActor
    var confirmAccessibilityLabel: String {
        signerTrusted
            ? "\(confirmTitle) \(packageName) · \(signer)"
            : "\(YKExtensionStrings.trust) \(packageName) · \(signer)"
    }

    @MainActor
    var explanation: String {
        switch action {
        case .install:
            YKExtensionStrings.trustInstallBody
        case .update:
            YKExtensionStrings.trustUpdateBody
        case .trustOnly:
            YKExtensionStrings.trustOnlyBody
        }
    }
}

/// A sheet that requires one explicit package plus signer action. Dismissing it approves nothing.
final class YKExtensionTrustSheet: YKSheetController {
    var onResult: (@MainActor (Bool) -> Void)?

    private let request: YKExtensionTrustRequest
    private let approve = YKExtensionTextButton(title: YKExtensionStrings.trustAndInstall, filled: true)
    private let cancel = YKExtensionTextButton(title: YKExtensionStrings.cancel)
    private var result = false

    init(request: YKExtensionTrustRequest) {
        self.request = request
        super.init(nibName: nil, bundle: nil)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    override func viewDidLoad() {
        super.viewDidLoad()
        detent = .fit
        title = YKExtensionStrings.trustSheetTitle

        let heading = UILabel()
        heading.text = request.name.isEmpty ? request.packageName : request.name
        heading.font = YKFont.title(22, .semibold)
        heading.adjustsFontForContentSizeCategory = true
        heading.textColor = YKTokens.textPrimary
        heading.numberOfLines = 0

        let actionLabel = UILabel()
        actionLabel.text = request.action == .trustOnly ? YKExtensionStrings.packageAndSigner : YKExtensionStrings.aboutToInstall
        actionLabel.font = YKFont.caption(13, .semibold)
        actionLabel.textColor = YKTokens.textTertiary
        actionLabel.adjustsFontForContentSizeCategory = true

        let package = valueLabel(request.packageName, monospaced: true)
        let version = valueLabel(versionText, monospaced: false)
        let signer = valueLabel(request.signer, monospaced: true)
        signer.accessibilityLabel = "\(YKExtensionStrings.signer) \(request.signer)"
        let signerNote = bodyLabel(request.explanation)

        stack.addArrangedSubview(heading)
        stack.addArrangedSubview(actionLabel)
        stack.addArrangedSubview(package)
        stack.addArrangedSubview(version)
        if let storeName = request.storeName, !storeName.isEmpty {
            stack.addArrangedSubview(bodyLabel("\(YKExtensionStrings.extensionStores): \(storeName)"))
        }
        if let apkSHA256 = request.apkSHA256 {
            let hashHeading = UILabel()
            hashHeading.text = YKExtensionStrings.apkSHA.uppercased()
            hashHeading.font = YKFont.caption(12, .semibold)
            hashHeading.textColor = YKTokens.textTertiary
            hashHeading.adjustsFontForContentSizeCategory = true
            let hash = valueLabel(apkSHA256, monospaced: true)
            hash.accessibilityLabel = "\(YKExtensionStrings.apkSHA) \(apkSHA256)"
            stack.addArrangedSubview(hashHeading)
            stack.addArrangedSubview(hash)
        }
        let signerHeading = UILabel()
        signerHeading.text = YKExtensionStrings.signer.uppercased()
        signerHeading.font = YKFont.caption(12, .semibold)
        signerHeading.textColor = YKTokens.textTertiary
        signerHeading.adjustsFontForContentSizeCategory = true
        stack.addArrangedSubview(signerHeading)
        stack.addArrangedSubview(signer)
        if request.warning != .safe {
            let warning = bodyLabel("\(YKExtensionStrings.contentWarning): \(YKExtensionStrings.warning(request.warning) ?? "")")
            warning.textColor = YKTokens.destructive
            stack.addArrangedSubview(warning)
        }
        if let installed = request.installedVersionCode, request.action != .trustOnly {
            let text: String
            if installed == request.versionCode {
                text = YKText("This replaces the installed version.") + " \(installed)"
            } else {
                text = YKText("This updates the installed version to") + " \(request.versionCode) (\(installed))."
            }
            stack.addArrangedSubview(bodyLabel(text))
        }
        stack.addArrangedSubview(signerNote)

        var configuration = approve.configuration
        configuration?.title = request.confirmTitle
        approve.configuration = configuration
        approve.accessibilityLabel = request.confirmAccessibilityLabel
        approve.addAction(UIAction { [weak self] _ in self?.finish(true) }, for: .touchUpInside)
        cancel.addAction(UIAction { [weak self] _ in self?.finish(false) }, for: .touchUpInside)
        setFooter([cancel, approve])
        isModalInPresentation = false
    }

    private var versionText: String {
        var parts = [YKExtensionStrings.versionLabel(request.versionName.isEmpty ? String(request.versionCode) : request.versionName)]
        if !request.libraryVersion.isEmpty { parts.append(YKExtensionStrings.libraryLabel(request.libraryVersion)) }
        return parts.joined(separator: " · ")
    }

    private func valueLabel(_ text: String, monospaced: Bool) -> UILabel {
        let label = UILabel()
        label.text = text
        label.font = monospaced ? .monospacedSystemFont(ofSize: 13, weight: .regular)
            : YKFont.body(15, .regular)
        label.adjustsFontForContentSizeCategory = true
        label.textColor = YKTokens.textPrimary
        label.numberOfLines = 0
        return label
    }

    private func bodyLabel(_ text: String) -> UILabel {
        let label = UILabel()
        label.text = text
        label.font = YKFont.body(14)
        label.adjustsFontForContentSizeCategory = true
        label.textColor = YKTokens.textSecondary
        label.numberOfLines = 0
        return label
    }

    private func finish(_ approved: Bool) {
        result = approved
        dismissSheet()
    }

    override func sheetDidDismiss() {
        super.sheetDidDismiss()
        let handler = onResult
        onResult = nil
        handler?(result)
    }
}
