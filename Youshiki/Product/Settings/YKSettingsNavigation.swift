import UIKit

/// One push path for every Settings and More row, including the peer screens.
@MainActor
enum YKSettingsNavigation {
    static func push(_ destination: YKSettingsDestination, from presenter: UIViewController, context: YKAppContext) {
        if case .customizeTabs = destination {
            presentCustomizeTabs(from: presenter, context: context)
            return
        }
        guard let navigation = presenter.navigationController,
              let controller = viewController(for: destination, context: context) else { return }
        navigation.pushViewController(controller, animated: true)
    }

    /// Customize tabs is a sheet, not a pushed screen.
    private static func presentCustomizeTabs(from presenter: UIViewController, context: YKAppContext) {
        guard let shell = presenter.ykTabShell else { return }
        YKSheetController.present(
            YKCustomizeTabsSheet(shell: shell, preferences: context.preferences), from: presenter)
    }

    /// A destination that opens a sheet returns nil. `push` presents it before this call.
    static func viewController(for destination: YKSettingsDestination, context: YKAppContext) -> UIViewController? {
        switch destination {
        case .group(let group):
            switch group {
            case .tracking:
                return YKTrackingSettingsViewController(context: context)
            case .security:
                return YKSecurityViewController(context: context)
            case .about:
                return YKAboutViewController(context: context)
            case .general, .appearance, .library, .reader, .downloads, .browse, .dataStorage, .advanced:
                return YKSettingsDetailViewController(context: context, group: group)
            }
        case .customizeTabs:
            return nil
        case .categories:
            return YKCategoriesViewController(context: context)
        case .statistics:
            return YKStatisticsViewController(context: context)
        case .downloads:
            return YKDownloadsViewController(context: context)
        case .trackingSettings:
            return YKTrackingSettingsViewController(context: context)
        case .backup:
            return YKBackupViewController(context: context)
        case .localSource:
            return YKLocalSourceViewController(context: context)
        case .extensionStores:
            return YKExtensionStoresViewController(context: context)
        case .security:
            return YKSecurityViewController(context: context)
        case .diagnostics:
            return YKDiagnosticsViewController(paths: context.paths)
        case .onboarding:
            return YKOnboardingFlowViewController(context: context)
        case .licenses:
            return YKLicensesViewController()
        case .privacy:
            return YKPrivacyViewController()
        case .about:
            return YKAboutViewController(context: context)
        case .support:
            return YKSupportViewController()
        case .language:
            return YKLanguageViewController(context: context)
        case .readerSettings(let screen):
            return YKReaderSettingsScreens.make(screen, context: context)
        }
    }
}
