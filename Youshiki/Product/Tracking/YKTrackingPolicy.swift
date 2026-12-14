import Foundation

/// Tracking numbers. Parent moves these into YoushikiPolicy when it integrates the feature.
enum YKTrackingPolicy {
    /// Mihon paginates a user list until the provider stops giving a next page. This bounds a broken server.
    static let maximumListPages = 40
    /// DelayedTrackingUpdateWorker stops after runAttemptCount > 3. The queue itself never drops a change.
    static let retryAttemptsBeforeBackoff = 4
    /// One provider search page, as Mihon requests.
    static let searchResultLimit = 50
    /// A queued change older than this is surfaced as overdue in UI. It is never deleted by age.
    static let pendingOverdue: TimeInterval = 24 * 60 * 60
    /// Upper bound of the manual chapter field when the provider does not report a total.
    static let maximumChapterInput: Double = 100_000
}
