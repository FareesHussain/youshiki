import UIKit

// MARK: - disableOverscroll

extension UIScrollView {
    /// YK rule: no rubber-band overscroll and no scroll indicators.
    /// Sets `bounces`, `bouncesZoom`, `alwaysBounceVertical` and `alwaysBounceHorizontal` to false,
    /// and hides both indicators. Call it on every scroll view, table view, collection view and text view.
    /// It does not touch `contentInsetAdjustmentBehavior`. See `YKViewController.primaryScrollView`.
    func disableOverscroll() {
        bounces = false
        bouncesZoom = false
        alwaysBounceVertical = false
        alwaysBounceHorizontal = false
        showsVerticalScrollIndicator = false
        showsHorizontalScrollIndicator = false
    }

    /// Calls `disableOverscroll()` on this scroll view and on every scroll view below it.
    /// A `UITextView` is a scroll view, so it is covered. The walk is idempotent.
    func disableOverscrollInSubtree() {
        disableOverscroll()
        for child in descendantScrollViews() { child.disableOverscroll() }
    }
}

extension UIView {
    /// Every `UIScrollView` (also a table, a collection or a text view) below this view, depth first.
    func descendantScrollViews() -> [UIScrollView] {
        subviews.flatMap { sub -> [UIScrollView] in
            (sub as? UIScrollView).map { [$0] + sub.descendantScrollViews() } ?? sub.descendantScrollViews()
        }
    }
}

// MARK: - YKViewController

/// The base class of every house screen (replaces a plain `UIViewController` under a system navigation bar).
///
/// - Hides the navigation bar (`setNavigationBarHidden(true)` before each appearance).
/// - Fills the view with `YKTokens.background`.
/// - Calls `disableOverscroll()` on every scroll view below its view, before each appearance.
///   Scroll views that a screen adds later are covered by the next appearance, or by `adopt(_:)`.
/// - Owns the optional `YKTopBar`. `installTopBar(_:)` pins the bar to the top edge and keeps the
///   top safe area equal to the bar, so content and scroll insets start below the bar with no other code.
/// - Tracks `primaryScrollView`: the main list. It gets `contentInsetAdjustmentBehavior = .always`, so
///   the bar and the bottom bar inset it even when the content is too short to scroll (bounce is off).
///
/// Push and pop need `YKNavigationController`, so the edge swipe back keeps working.
@MainActor
class YKViewController: UIViewController {
    /// The main scroll view, table view or collection view of the screen. Set it in `viewDidLoad()`.
    /// The top bar draws its hairline when this view scrolls under the bar.
    var primaryScrollView: UIScrollView? {
        didSet {
            guard primaryScrollView !== oldValue else { return }
            primaryScrollView?.disableOverscroll()
            primaryScrollView?.contentInsetAdjustmentBehavior = .always
            if let scroll = primaryScrollView { topBar?.track(scroll) }
        }
    }

    private(set) var topBar: YKTopBar?

    /// Runs when the user taps the tab that is already open, after the shell has popped to this root.
    /// Return true when the screen ran its own action (open search, resume the last chapter).
    /// Return false, or leave it nil, and the shell scrolls `primaryScrollView` to the top.
    var rootRetapAction: (() -> Bool)?

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = YKTokens.background
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        navigationController?.setNavigationBarHidden(true, animated: false)
        for scroll in view.descendantScrollViews() { scroll.disableOverscroll() }
        if let topBar { view.bringSubviewToFront(topBar) }
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        YKScreenTiming.mark("screen \(type(of: self))")
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        applyTopBarInset()
    }

    /// Reserves the bar's height in the safe area, so the header and the content start below it.
    /// A freshly installed bar has no height until it lays out, so `installTopBar` calls this again.
    private func applyTopBarInset() {
        guard let topBar else { return }
        // The status-bar part of the safe area. The bar's own inset is not in it.
        let status = max(0, view.safeAreaInsets.top - additionalSafeAreaInsets.top)
        topBar.statusInset = status
        let height = topBar.bounds.height - status
        if height > 0, abs(additionalSafeAreaInsets.top - height) > 0.5 {
            additionalSafeAreaInsets.top = height
        }
    }

    /// Pins `bar` to the top, leading and trailing edge of the view. Call it after the content views exist.
    /// The bar stays full-bleed, so it paints the background to the screen edge. The bar content follows the
    /// bar's own safe area, which carries the notch and the trailing tab rail, so no title or button sits under an inset.
    func installTopBar(_ bar: YKTopBar) {
        topBar?.removeFromSuperview()
        topBar = bar
        bar.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(bar)
        NSLayoutConstraint.activate([
            bar.topAnchor.constraint(equalTo: view.topAnchor),
            bar.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            bar.trailingAnchor.constraint(equalTo: view.trailingAnchor),
        ])
        if let primaryScrollView { bar.track(primaryScrollView) }
        // A new bar has no height yet. Measure it now so the header never sits under the bar.
        view.layoutIfNeeded()
        applyTopBarInset()
    }

    /// Applies `disableOverscroll()` to a scroll view that the screen creates after it appeared (a lazy list).
    func adopt(_ scrollView: UIScrollView) {
        scrollView.disableOverscrollInSubtree()
    }

    /// Scrolls `primaryScrollView` to its top. `YKTabShell` calls it when the user taps the open tab again.
    func scrollToTop(animated: Bool) {
        guard let scroll = primaryScrollView else { return }
        scroll.setContentOffset(CGPoint(x: scroll.contentOffset.x, y: -scroll.adjustedContentInset.top), animated: animated)
    }
}
