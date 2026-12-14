import UIKit

/// One selectable home-screen icon. `alternateName` is the asset catalog name that
/// `UIApplication.setAlternateIconName` takes; `nil` is the primary icon.
struct YKAppIcon: Sendable, Equatable {
    let id: String
    let title: String
    let alternateName: String?
    let previewAsset: String

    static let primary = YKAppIcon(id: "default", title: "Default", alternateName: nil, previewAsset: "IconPreviewDefault")

    /// Order matches `ASSETCATALOG_COMPILER_ALTERNATE_APPICON_NAMES` in project.yml.
    static let alternates: [YKAppIcon] = [
        YKAppIcon(id: "redNurse", title: "Red Nurse", alternateName: "AppIconRedNurse", previewAsset: "IconPreviewRedNurse"),
        YKAppIcon(id: "blueNurse", title: "Blue Nurse", alternateName: "AppIconBlueNurse", previewAsset: "IconPreviewBlueNurse"),
        YKAppIcon(id: "bunny", title: "Bunny", alternateName: "AppIconBunny", previewAsset: "IconPreviewBunny"),
        YKAppIcon(id: "cat", title: "Cat", alternateName: "AppIconCat", previewAsset: "IconPreviewCat"),
        YKAppIcon(id: "sootSprites", title: "Soot Sprites", alternateName: "AppIconSootSprites", previewAsset: "IconPreviewSootSprites"),
        YKAppIcon(id: "pixelBook", title: "Pixel Book", alternateName: "AppIconPixelBook", previewAsset: "IconPreviewPixelBook"),
        YKAppIcon(id: "flowerGirl", title: "Flower Girl", alternateName: "AppIconFlowerGirl", previewAsset: "IconPreviewFlowerGirl"),
        YKAppIcon(id: "flowerDark", title: "Flower Dark", alternateName: "AppIconFlowerDark", previewAsset: "IconPreviewFlowerDark"),
    ]

    static var all: [YKAppIcon] { [primary] + alternates }

    /// The icon iOS reports now. The OS owns this state, so no `yk.*` key mirrors it.
    @MainActor
    static var current: YKAppIcon {
        let name = UIApplication.shared.alternateIconName
        return all.first { $0.alternateName == name } ?? primary
    }

    /// Calls the system. The completion runs on the main actor with the error text, or nil.
    @MainActor
    static func apply(_ icon: YKAppIcon, completion: @escaping @MainActor (String?) -> Void) {
        let app = UIApplication.shared
        guard app.supportsAlternateIcons else {
            completion(YKText("This device does not support alternate icons."))
            return
        }
        guard app.alternateIconName != icon.alternateName else {
            completion(nil)
            return
        }
        // ui-lint:allow system-alert iOS shows its own "You have changed the icon" notice; the OS owns it.
        app.setAlternateIconName(icon.alternateName) { error in
            let failed = error != nil
            Task { @MainActor in completion(failed ? YKText("iOS did not change the app icon.") : nil) }
        }
    }
}
