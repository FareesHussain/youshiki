import UIKit

/// Real login for one provider. Browser providers open ASWebAuthenticationSession; Kitsu and
/// MangaUpdates take a password once and store only the resulting token. Owner-registered clients
/// are entered here and saved to Keychain, never bundled.
@MainActor
final class YKTrackingLoginSheet: YKSheetController {
    private let context: YKAppContext
    private let kind: YKTrackerID
    private var service: YKTrackingService { context.tracking }

    var onResult: (@MainActor (Bool) -> Void)?
    private var succeeded = false

    private let errorLabel = YKTrackingErrorLabel()
    private var clientIDField: YKTrackingField?
    private var clientSecretField: YKTrackingField?
    private var usernameField: YKTrackingField?
    private var passwordField: YKTrackingField?
    private var loginButton: YKTrackingButton?

    init(context: YKAppContext, kind: YKTrackerID) {
        self.context = context
        self.kind = kind
        super.init(nibName: nil, bundle: nil)
        detent = .fit
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    override func viewDidLoad() {
        super.viewDidLoad()
        let title = UILabel()
        title.text = kind.name
        title.font = YKFont.title(22, .bold)
        title.adjustsFontForContentSizeCategory = true
        title.textColor = YKTokens.text
        title.accessibilityTraits = .header
        stack.addArrangedSubview(title)

        switch kind.authMethod {
        case .enhanced:
            stack.addArrangedSubview(YKTrackingBodyLabel(
                "Connect this service from its tracker row. It binds only to a real matching source."))
            return
        case .browserPublicClient, .browserImplicitToken, .browserPublicPKCE:
            break
        case .browserRegisteredClient:
            addClientFields()
        case .passwordRegisteredClient:
            addClientFields()
            addUsernameField(placeholder: YKTrackerText.email)
            addPasswordField()
        case .usernamePassword:
            addUsernameField(placeholder: YKTrackerText.username)
            addPasswordField()
        }

        if YKTrackingAuth.requiresRegisteredClient(kind), let url = YKTrackingAuth.registrationURL(kind) {
            let redirect = YKTrackingAuth.redirectURI(kind)
            let detail = redirect.isEmpty
                ? "This provider needs a client you register. Enter its client ID and secret."
                : "This provider needs a client you register. Use the redirect address \(redirect)."
            stack.addArrangedSubview(YKTrackingBodyLabel(detail))
            let register = YKTrackingButton(title: YKTrackerText.register) {
                guard let value = URL(string: url) else { return }
                UIApplication.shared.open(value)
            }
            stack.addArrangedSubview(register)
        }

        let login = YKTrackingButton(title: YKTrackerText.login, role: .filled) { [weak self] in
            self?.beginLogin()
        }
        loginButton = login
        stack.addArrangedSubview(login)
        stack.addArrangedSubview(errorLabel)

        for field in [clientIDField, clientSecretField, usernameField, passwordField].compactMap({ $0 }) {
            field.addTarget(self, action: #selector(fieldsChanged), for: .editingChanged)
        }
        Task {
            await prefill()
            updateLoginEnabled()
        }
    }

    @objc private func fieldsChanged() { updateLoginEnabled() }

    private func updateLoginEnabled() {
        guard let loginButton else { return }
        switch kind.authMethod {
        case .passwordRegisteredClient, .usernamePassword:
            let required = [usernameField, passwordField].compactMap { $0 }
            if YKTrackingAuth.requiresRegisteredClient(kind) {
                loginButton.isEnabled = required.allSatisfy { !($0.text ?? "").isEmpty }
                    && !(clientIDField?.text ?? "").isEmpty
                    && !(clientSecretField?.text ?? "").isEmpty
            } else {
                loginButton.isEnabled = required.allSatisfy { !($0.text ?? "").isEmpty }
            }
        case .browserRegisteredClient:
            loginButton.isEnabled = !(clientIDField?.text ?? "").isEmpty
                && !(clientSecretField?.text ?? "").isEmpty
        default:
            loginButton.isEnabled = true
        }
    }

    override func sheetDidDismiss() {
        super.sheetDidDismiss()
        let handler = onResult
        onResult = nil
        handler?(succeeded)
    }

    private func addClientFields() {
        let id = YKTrackingField(placeholder: YKTrackerText.clientID)
        id.textContentType = .username
        id.accessibilityLabel = YKTrackerText.clientID
        let secret = YKTrackingField(placeholder: YKTrackerText.clientSecret, secure: true)
        secret.textContentType = .password
        secret.accessibilityLabel = YKTrackerText.clientSecret
        clientIDField = id
        clientSecretField = secret
        stack.addArrangedSubview(id)
        stack.addArrangedSubview(secret)
    }

    private func addUsernameField(placeholder: String) {
        let field = YKTrackingField(placeholder: placeholder)
        field.textContentType = .username
        field.accessibilityLabel = placeholder
        usernameField = field
        stack.addArrangedSubview(field)
    }

    private func addPasswordField() {
        let field = YKTrackingField(placeholder: YKTrackerText.password, secure: true)
        field.textContentType = .password
        field.accessibilityLabel = YKTrackerText.password
        passwordField = field

        let reveal = UIButton(type: .system)
        reveal.setImage(UIImage(
            systemName: "eye",
            withConfiguration: UIImage.SymbolConfiguration(pointSize: 17, weight: .medium)), for: .normal)
        reveal.tintColor = YKTokens.muted
        reveal.accessibilityLabel = "Show password"
        reveal.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            reveal.widthAnchor.constraint(equalToConstant: YKSpace.hitTarget),
            reveal.heightAnchor.constraint(equalToConstant: YKSpace.hitTarget),
        ])
        reveal.addAction(UIAction { [weak self, weak reveal] _ in
            guard let self, let field = self.passwordField, let reveal else { return }
            field.isSecureTextEntry.toggle()
            let symbol = field.isSecureTextEntry ? "eye" : "eye.slash"
            reveal.setImage(UIImage(
                systemName: symbol,
                withConfiguration: UIImage.SymbolConfiguration(pointSize: 17, weight: .medium)),
                for: .normal)
            reveal.accessibilityLabel = field.isSecureTextEntry ? "Show password" : "Hide password"
        }, for: .touchUpInside)

        let row = UIStackView(arrangedSubviews: [field, reveal])
        row.axis = .horizontal
        row.alignment = .center
        row.spacing = YKSpace.sm
        stack.addArrangedSubview(row)
    }

    private func prefill() async {
        let config = await service.clientConfiguration(kind: kind)
        clientIDField?.text = config?.clientID
        clientSecretField?.text = config?.clientSecret
    }

    private func beginLogin() {
        guard let loginButton else { return }
        loginButton.isEnabled = false
        loginButton.setTitle(YKText("Logging in…"))
        errorLabel.isHidden = true
        Task {
            defer {
                loginButton.isEnabled = true
                loginButton.setTitle(YKTrackerText.login)
            }
            do {
                if let clientID = clientIDField?.text, !clientID.isEmpty {
                    try await service.configure(
                        kind: kind, clientID: clientID, clientSecret: clientSecretField?.text)
                }
                switch kind.authMethod {
                case .passwordRegisteredClient, .usernamePassword:
                    try await service.passwordLogin(
                        kind: kind, username: usernameField?.text ?? "",
                        password: passwordField?.text ?? "")
                default:
                    try await service.login(kind: kind, presenting: self)
                }
                succeeded = true
                dismissSheet()
            } catch {
                self.errorLabel.text = error.localizedDescription
                self.errorLabel.isHidden = false
            }
        }
    }
}
