import Foundation

/// `SecurityPreferences.hideNotificationContent` for every app notification.
///
/// Mihon hides titles, chapter names and counts when the setting is on. The notification owner
/// passes its real strings through `title`/`body`; the result never contains library data when the
/// setting is on. The setting itself is stored under the Mihon key `hide_notification_content`.
@MainActor
enum YKNotificationPrivacy {
    static let redactedTitle = YKAppName.current
    static var redactedBody: String { YKText("Open the app to see what changed.") }

    static func hidesContent(preferences: YKPreferences) -> Bool {
        preferences.bool(YKSecuritySettings.Key.hideNotificationContent, default: false)
    }

    static func title(_ realTitle: String, preferences: YKPreferences) -> String {
        hidesContent(preferences: preferences) ? redactedTitle : realTitle
    }

    static func body(_ realBody: String, preferences: YKPreferences) -> String {
        hidesContent(preferences: preferences) ? redactedBody : realBody
    }

    /// One call for a notification payload, so no producer can forget one of the two fields.
    static func content(
        title: String, body: String, preferences: YKPreferences
    ) -> (title: String, body: String) {
        (self.title(title, preferences: preferences), self.body(body, preferences: preferences))
    }
}
