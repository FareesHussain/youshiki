import UIKit

// MARK: - YKTabShell

/// The tab container. It replaces `UITabBarController`, `UITabBar`, `UITab` and `hidesBottomBarWhenPushed`.
/// The shell is a plain `UIViewController`. It holds one `YKNavigationController` per tab (navigation bar
/// hidden) and draws the app's own `YKBottomBar` above them.
///
/// Behavior:
/// - The bar shows only on the root screen of each tab. A push slides it out by its full size and fades it:
///   down for the bottom bar, sideways for the side rail. A pop slides it back. An interactive back swipe
///   drives the bar through `transitionCoordinator`, and a cancelled swipe puts it back.
///   With Reduce Motion the bar only fades.
/// - Each tab root gets `additionalSafeAreaInsets` on one edge, so that its content clears the bar:
///   the bottom edge for the bottom bar, the trailing edge (leading in right-to-left) for the side rail.
///   The other edge stays zero. Pushed screens keep the system safe area, so nothing jumps during a push.
/// - The bar follows the measured width of the shell. Below 700 pt it is the bottom bar. At 700 pt and above it is
///   an 84 pt side rail on the trailing edge (leading in right-to-left): full height, a vertical item stack, and
///   the same 44 pt targets. A rotation or a Split View resize switches between the two without a reload.
/// - A tap on another tab selects it (selection haptic). A tap on the open tab pops to its root.
///   At the root, the tap scrolls `YKViewController.primaryScrollView` to the top.
/// - `setTabConfiguration` changes the bar order, which tabs the bar shows and whether it shows labels.
///   Every tab keeps its navigation controller and its stack; only the bar items change.
/// - The tab items have `accessibilityIdentifier` `tab.<id>`. The center action has `tab.<id>` too.
@MainActor
class YKTabShell: UIViewController, UINavigationControllerDelegate {
    struct Tab {
        let id: String
        let title: String
        /// An SF Symbol name.
        let symbol: String
        /// The symbol for the selected state (for example the `.fill` variant). nil keeps `symbol`.
        var selectedSymbol: String?
        let root: UIViewController

        init(id: String, title: String, symbol: String, selectedSymbol: String? = nil, root: UIViewController) {
            self.id = id
            self.title = title
            self.symbol = symbol
            self.selectedSymbol = selectedSymbol
            self.root = root
        }
    }

    /// What Settings needs to label a tab row.
    struct TabInfo {
        let id: String
        let title: String
    }

    /// Runs when the user taps the center action button.
    var onCenterAction: (() -> Void)?
    /// Runs after the open tab changes. The first tab that `viewDidLoad` shows does not run it.
    /// The app shell writes `last_tab` here.
    var onTabSelected: ((Int) -> Void)?

    private(set) var selectedIndex: Int
    private let tabs: [Tab]
    private let bar: YKBottomBar
    private var navigations: [YKNavigationController] = []
    /// Bar position → tab index. Every unqualified index in the shell is a tab index.
    private var barOrder: [Int] = []
    private(set) var showsTabLabels = true
    /// The last badge of each tab. A hidden tab keeps the value but draws nothing.
    private var badges: [Int: (count: Int, value: String?)] = [:]
    private var didShowFirstTab = false
    /// A tab root hides the bar for its own selection mode. It wins over the push and pop state.
    private var barSuppressed = false

    private static let railWidth: CGFloat = 84
    /// At this measured width the bottom bar becomes a side rail. A device name never decides it.
    private static let railThreshold: CGFloat = 700
    private var barBottomConstraints: [NSLayoutConstraint] = []
    private var barRailConstraints: [NSLayoutConstraint] = []
    private var isRail = false
    private var isRightToLeft = false

    init(tabs: [Tab], centerAction: YKBottomBar.CenterAction? = nil, selectedIndex: Int = 0) {
        precondition(!tabs.isEmpty, "YKTabShell needs at least one tab")
        self.tabs = tabs
        self.selectedIndex = min(max(0, selectedIndex), tabs.count - 1)
        barOrder = Array(tabs.indices)
        bar = YKBottomBar(
            items: tabs.map { .init(id: $0.id, title: $0.title, symbol: $0.symbol, selectedSymbol: $0.selectedSymbol) },
            centerAction: centerAction)
        super.init(nibName: nil, bundle: nil)
        navigations = tabs.map {
            let nav = YKNavigationController(rootViewController: $0.root)
            nav.delegate = self
            return nav
        }
        bar.onTap = { [weak self] index in self?.tapped(index) }
        bar.onCenterAction = { [weak self] in self?.onCenterAction?() }
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    var selectedNavigationController: YKNavigationController { navigations[selectedIndex] }

    /// Every tab in canonical order, with its real name.
    var tabInfos: [TabInfo] { tabs.map { TabInfo(id: $0.id, title: $0.title) } }

    func navigationController(at index: Int) -> YKNavigationController { navigations[index] }

    override var childForStatusBarStyle: UIViewController? { selectedNavigationController }
    override var childForStatusBarHidden: UIViewController? { selectedNavigationController }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = YKTokens.background
        bar.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(bar)
        barBottomConstraints = [
            bar.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            bar.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            bar.bottomAnchor.constraint(equalTo: view.bottomAnchor),
        ]
        NSLayoutConstraint.activate(barBottomConstraints)
        show(selectedIndex)
        didShowFirstTab = true
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        // The measured width of the shell decides the bar position. The size class never does.
        let rail = view.bounds.width >= Self.railThreshold
        applyBarPlacement(rail: rail, rightToLeft: view.effectiveUserInterfaceLayoutDirection == .rightToLeft)
        updateSafeAreaCompensation(rail: rail)
    }

    /// Pins the bar to the bottom edge, or to the side edge as a full-height rail. The rail sits inside the safe
    /// area, so its 84 pt keep the full item width and no item sits under the notch.
    private func applyBarPlacement(rail: Bool, rightToLeft: Bool) {
        guard rail != isRail || rightToLeft != isRightToLeft else { return }
        NSLayoutConstraint.deactivate(barBottomConstraints + barRailConstraints)
        isRail = rail
        isRightToLeft = rightToLeft
        barRailConstraints = rail ? [
            bar.topAnchor.constraint(equalTo: view.topAnchor),
            bar.bottomAnchor.constraint(equalTo: view.bottomAnchor),
            bar.widthAnchor.constraint(equalToConstant: Self.railWidth),
            rightToLeft
                ? bar.leadingAnchor.constraint(equalTo: view.safeAreaLayoutGuide.leadingAnchor)
                : bar.trailingAnchor.constraint(equalTo: view.safeAreaLayoutGuide.trailingAnchor),
        ] : []
        NSLayoutConstraint.activate(rail ? barRailConstraints : barBottomConstraints)
        bar.setRail(rail)
    }

    /// Writes the covered edge into every tab root: the bottom for the bottom bar, the side for the rail.
    /// Exactly one edge changes. The other edge goes back to zero.
    private func updateSafeAreaCompensation(rail: Bool) {
        let rightToLeft = view.effectiveUserInterfaceLayoutDirection == .rightToLeft
        for nav in navigations {
            guard let root = nav.viewControllers.first else { continue }
            var insets = root.additionalSafeAreaInsets
            insets.left = 0
            insets.right = 0
            if rail {
                insets.bottom = 0
                // While suppressed, no rail width stays in the inset for the selection bar.
                if !barSuppressed {
                    if rightToLeft {
                        insets.left = Self.railWidth
                    } else {
                        insets.right = Self.railWidth
                    }
                }
            } else {
                // While the bar is slid out for selection, the compensated bottom must clear so the
                // selection bar sits on the real safe-area bottom, not 40 pt above it.
                insets.bottom = barSuppressed ? 0 : max(0, bar.bounds.height - view.safeAreaInsets.bottom)
            }
            guard insets != root.additionalSafeAreaInsets else { continue }
            root.additionalSafeAreaInsets = insets
        }
    }

    // MARK: Tabs

    /// Shows the tab at `index`. It does nothing for the open tab. A hidden tab still opens; the bar then
    /// shows no selected item.
    func select(_ index: Int) {
        guard navigations.indices.contains(index), index != selectedIndex else { return }
        show(index)
    }

    // MARK: Configuration

    /// Applies the user's tab order, visibility and label choice to the bar only. Every tab keeps its
    /// navigation controller and its stack. An unknown id is ignored, and a missing tab keeps the canonical order.
    /// If this change hides the open tab, the selection moves to Library.
    func setTabConfiguration(order: [String], visible: Set<String>, showsLabels: Bool) {
        var seen: Set<Int> = []
        var normalized: [Int] = []
        for id in order {
            guard let index = tabs.firstIndex(where: { $0.id == id }), !seen.contains(index) else { continue }
            normalized.append(index)
            seen.insert(index)
        }
        for index in tabs.indices where !seen.contains(index) { normalized.append(index) }

        let requestedVisible: Set<Int>
        if visible.isEmpty {
            requestedVisible = Set(tabs.indices)
        } else {
            requestedVisible = Set(normalized.filter { visible.contains(tabs[$0].id) })
        }
        let effectiveVisible = requestedVisible.isEmpty ? Set(tabs.indices) : requestedVisible
        let newBarOrder = normalized.filter { effectiveVisible.contains($0) }
        guard newBarOrder != barOrder || showsLabels != showsTabLabels else {
            return
        }
        let wasVisible = barOrder.contains(selectedIndex)
        barOrder = newBarOrder
        showsTabLabels = showsLabels
        bar.setItems(newBarOrder.map { barItem(for: $0) }, showsLabels: showsLabels)
        if newBarOrder.contains(selectedIndex) {
            bar.selectedIndex = barPosition(for: selectedIndex) ?? -1
        } else if wasVisible {
            // This change hides the open tab. Library is tab 0; a configuration that hides it falls back
            // to the first shown tab.
            show(effectiveVisible.contains(0) ? 0 : (newBarOrder.first ?? 0))
        } else {
            // A direct `select` opened a tab that the bar already hides. Keep it open with no bar selection.
            bar.selectedIndex = -1
        }
        applyBadges()
    }

    private func barItem(for index: Int) -> YKBottomBar.Item {
        let tab = tabs[index]
        return .init(id: tab.id, title: tab.title, symbol: tab.symbol, selectedSymbol: tab.selectedSymbol)
    }

    private func barPosition(for index: Int) -> Int? { barOrder.firstIndex(of: index) }

    private func applyBadge(at index: Int) {
        guard let position = barPosition(for: index) else { return }
        let badge = badges[index]
        bar.setBadge(badge?.count ?? 0, at: position, accessibilityValue: badge?.value)
    }

    private func applyBadges() {
        for index in tabs.indices { applyBadge(at: index) }
    }

    private func tapped(_ position: Int) {
        guard barOrder.indices.contains(position) else { return }
        let index = barOrder[position]
        YKScreenTiming.mark("tab \(index)")
        guard index == selectedIndex else {
            YKHaptics.selection()
            return show(index)
        }
        let nav = navigations[index]
        if nav.viewControllers.count > 1 {
            nav.popToRootViewController(animated: true)
        } else if let root = nav.viewControllers.first as? YKViewController, root.rootRetapAction?() == true {
            // The root ran its own contextual action.
        } else {
            (nav.viewControllers.first as? YKViewController)?.scrollToTop(animated: true)
        }
    }

    /// Hides or shows the bar for the open tab root, for example while a selection is active.
    /// `true` lets the push and pop state decide again.
    func setBarVisible(_ visible: Bool, animated: Bool) {
        barSuppressed = !visible
        updateSafeAreaCompensation(rail: isRail)
        applyBar(animated: animated)
    }

    /// Shows a count badge on a tab item (Updates, Browse). Zero or less removes it.
    /// `accessibilityValue` is read by VoiceOver after the tab title, for example "3 new".
    /// A hidden tab keeps the count but draws nothing.
    func setBadge(_ count: Int, at index: Int, accessibilityValue: String? = nil) {
        guard navigations.indices.contains(index) else { return }
        badges[index] = count > 0 ? (count: count, value: accessibilityValue) : nil
        applyBadge(at: index)
    }

    private func show(_ index: Int) {
        let old = navigations[selectedIndex]
        if old.parent === self, old !== navigations[index] {
            old.willMove(toParent: nil)
            old.view.removeFromSuperview()
            old.removeFromParent()
        }
        selectedIndex = index
        // A bar hidden by another tab's selection does not follow the user to this tab.
        barSuppressed = false
        let nav = navigations[index]
        if nav.parent !== self {
            addChild(nav)
            nav.view.frame = view.bounds
            nav.view.autoresizingMask = [.flexibleWidth, .flexibleHeight]
            view.insertSubview(nav.view, belowSubview: bar)
            nav.didMove(toParent: self)
        }
        bar.selectedIndex = barPosition(for: index) ?? -1
        setBar(hidden: nav.viewControllers.count > 1)
        setNeedsStatusBarAppearanceUpdate()
        if didShowFirstTab { onTabSelected?(index) }
    }

    // MARK: Bar visibility

    /// Slides the bar out for a pushed screen and back for a tab root, in step with the push or pop.
    /// An interactive pop runs the same animation, tied to the finger. A cancelled pop restores the old state.
    func navigationController(_ navigationController: UINavigationController, willShow viewController: UIViewController, animated: Bool) {
        guard navigationController === selectedNavigationController else { return }
        let hidden = viewController !== navigationController.viewControllers.first
        guard animated, let coordinator = navigationController.transitionCoordinator else { return setBar(hidden: hidden) }
        // A cancelled transition keeps the outgoing screen's bar state, including between two pushed screens.
        let before = coordinator.viewController(forKey: .from) !== navigationController.viewControllers.first
        coordinator.animate(alongsideTransition: { [weak self] _ in
            self?.setBar(hidden: hidden)
        }, completion: { [weak self] context in
            if context.isCancelled { self?.setBar(hidden: before) }
        })
    }

    private func setBar(hidden: Bool) {
        bar.setSlidOut(barSuppressed || hidden)
    }

    private func applyBar(animated: Bool) {
        let hidden = barSuppressed || selectedNavigationController.viewControllers.count > 1
        guard animated else { return bar.setSlidOut(hidden) }
        UIView.animate(
            withDuration: YKMotion.quick, delay: 0, options: [.beginFromCurrentState, .curveEaseInOut]
        ) {
            self.bar.setSlidOut(hidden)
        }
    }
}

// MARK: - YKBottomBar

/// The app's own bottom bar. It replaces `UITabBar`. Icon + label items and an optional center action button.
/// On a wide shell it becomes a side rail: 84 pt wide, full height, with the items stacked vertically.
///
/// Numbers: the item row is at least 52 pt tall (every item is a 44 pt or larger hit target), 8 pt from the
/// top hairline and the side edges, and ends at the bottom safe area (at least 8 pt above the screen edge).
/// The row follows the safe area on every side, so no item sits under the notch or the home indicator.
/// The bar paints `YKTokens.background` with a one-pixel `separator` hairline on top.
/// Items: 22 pt SF Symbol over an 11 pt label, 3 pt apart. Selected: `accent` tint, a `accentSoft` pill
/// (`YKRadius.control`) and a semibold label. Not selected: `textTertiary`.
/// The center action is a 52 pt `accent` circle with a 24 pt symbol, between the two halves of the items.
/// Use an even number of items with a center action, so the button sits in the middle of the screen.
@MainActor
final class YKBottomBar: UIView {
    struct Item {
        let id: String
        let title: String
        let symbol: String
        var selectedSymbol: String?
    }

    /// The center button (for example "Log today" or "Add"). `label` is the VoiceOver label.
    struct CenterAction {
        let id: String
        let label: String
        let symbol: String
    }

    /// Runs for every item tap, also for the item that is already selected. The shell decides what a tap does.
    var onTap: ((Int) -> Void)?
    var onCenterAction: (() -> Void)?

    /// The selected item. Setting it only changes the look. `-1` selects no item, for a tab that the bar hides.
    var selectedIndex: Int = 0 {
        didSet { applySelection(animated: window != nil) }
    }

    /// Shows a count badge on an item. Zero or less removes it.
    func setBadge(_ count: Int, at index: Int, accessibilityValue: String? = nil) {
        guard itemViews.indices.contains(index) else { return }
        itemViews[index].setBadge(count, accessibilityValue: accessibilityValue)
    }

    private static let rowHeight: CGFloat = 50
    private static let actionSize: CGFloat = 52
    private var items: [Item] = []
    private var centerAction: CenterAction?
    private var showsLabels = true
    private var itemViews: [YKTabItemView] = []
    private let row = UIStackView()
    private var horizontalConstraints: [NSLayoutConstraint] = []
    private var railConstraints: [NSLayoutConstraint] = []
    private var itemWidthConstraints: [NSLayoutConstraint] = []
    private var railItemHeights: [NSLayoutConstraint] = []
    private var centerHostWidth: NSLayoutConstraint?
    private var centerHostHeight: NSLayoutConstraint?
    /// True while the shell shows this bar as the side rail.
    private(set) var isRail = false
    private var isSlidOut = false

    init(items: [Item], centerAction: CenterAction? = nil) {
        self.items = items
        self.centerAction = centerAction
        super.init(frame: .zero)
        backgroundColor = YKTokens.background

        let row = self.row
        row.axis = .horizontal
        row.alignment = .fill
        row.spacing = 0
        row.translatesAutoresizingMaskIntoConstraints = false
        addSubview(row)

        let safeBottom = row.bottomAnchor.constraint(equalTo: safeAreaLayoutGuide.bottomAnchor)
        safeBottom.priority = .defaultHigh
        horizontalConstraints = [
            row.topAnchor.constraint(equalTo: topAnchor, constant: YKSpace.sm),
            row.leadingAnchor.constraint(equalTo: safeAreaLayoutGuide.leadingAnchor, constant: YKSpace.md),
            row.trailingAnchor.constraint(equalTo: safeAreaLayoutGuide.trailingAnchor, constant: -YKSpace.md),
            row.heightAnchor.constraint(greaterThanOrEqualToConstant: Self.rowHeight),
            row.bottomAnchor.constraint(lessThanOrEqualTo: bottomAnchor, constant: -YKSpace.sm),
            safeBottom,
        ]
        railConstraints = [
            row.topAnchor.constraint(greaterThanOrEqualTo: safeAreaLayoutGuide.topAnchor, constant: YKSpace.sm),
            row.bottomAnchor.constraint(lessThanOrEqualTo: safeAreaLayoutGuide.bottomAnchor, constant: -YKSpace.sm),
            row.centerYAnchor.constraint(equalTo: safeAreaLayoutGuide.centerYAnchor),
            row.leadingAnchor.constraint(equalTo: leadingAnchor, constant: YKSpace.xs),
            row.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -YKSpace.xs),
        ]
        NSLayoutConstraint.activate(horizontalConstraints)
        rebuildItems()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    /// Rebuilds the item views for a new order or label choice. The bar keeps its layout, its slide state and
    /// its 44 pt targets.
    func setItems(_ items: [Item], showsLabels: Bool) {
        self.items = items
        self.showsLabels = showsLabels
        rebuildItems()
    }

    /// Puts the item row at the bottom or in the side rail. The shell sets this from the measured width.
    /// The item views keep their 44 pt targets in both layouts.
    func setRail(_ rail: Bool) {
        guard rail != isRail else { return }
        NSLayoutConstraint.deactivate(horizontalConstraints + railConstraints)
        isRail = rail
        row.axis = rail ? .vertical : .horizontal
        row.spacing = rail ? YKSpace.xs : 0
        applyLayoutConstraints()
        NSLayoutConstraint.activate(rail ? railConstraints : horizontalConstraints)
        setSlidOut(isSlidOut)
    }

    /// Slides the bar out by its full size and fades it (hidden), or brings it back. The slide follows the axis of
    /// the bar: down for the bottom bar, sideways for the side rail (outward on the rail edge). Reduce Motion: fade only.
    /// The shell calls this inside the push or pop animation, so a call there animates with the transition.
    func setSlidOut(_ hidden: Bool) {
        isSlidOut = hidden
        alpha = hidden ? 0 : 1
        if hidden, !YKMotion.reduceMotion {
            if isRail {
                let outward: CGFloat = effectiveUserInterfaceLayoutDirection == .rightToLeft ? -bounds.width : bounds.width
                transform = CGAffineTransform(translationX: outward, y: 0)
            } else {
                transform = CGAffineTransform(translationX: 0, y: bounds.height)
            }
        } else {
            transform = .identity
        }
        isUserInteractionEnabled = !hidden
        accessibilityElementsHidden = hidden
    }

    private func rebuildItems() {
        NSLayoutConstraint.deactivate(itemWidthConstraints + railItemHeights)
        itemWidthConstraints = []
        railItemHeights = []
        centerHostWidth?.isActive = false
        centerHostHeight?.isActive = false
        centerHostWidth = nil
        centerHostHeight = nil
        for view in row.arrangedSubviews {
            row.removeArrangedSubview(view)
            view.removeFromSuperview()
        }

        itemViews = items.enumerated().map { position, item in
            let view = YKTabItemView(item: item)
            view.setShowsLabel(showsLabels)
            view.addAction(UIAction { [weak self] _ in self?.onTap?(position) }, for: .touchUpInside)
            return view
        }
        var views: [UIView] = itemViews
        if let centerAction {
            let button = Self.makeCenterButton(centerAction)
            button.addAction(UIAction { [weak self] _ in self?.onCenterAction?() }, for: .touchUpInside)
            let host = UIView()
            host.addSubview(button)
            // The host fixes the center gap in the bottom row. In the rail the stack fills the host width.
            let width = host.widthAnchor.constraint(equalToConstant: Self.actionSize + YKSpace.md)
            let height = host.heightAnchor.constraint(equalToConstant: Self.actionSize + YKSpace.md)
            centerHostWidth = width
            centerHostHeight = height
            NSLayoutConstraint.activate([
                width,
                button.centerXAnchor.constraint(equalTo: host.centerXAnchor),
                button.centerYAnchor.constraint(equalTo: host.centerYAnchor),
            ])
            views.insert(host, at: (itemViews.count + 1) / 2)
        }
        for view in views { row.addArrangedSubview(view) }
        if let first = itemViews.first {
            itemWidthConstraints = itemViews.dropFirst().map { $0.widthAnchor.constraint(equalTo: first.widthAnchor) }
        }
        // A fixed rail height keeps the vertical stack stable: every item is a 56 pt target.
        railItemHeights = itemViews.map { $0.heightAnchor.constraint(equalToConstant: 56) }
        applyLayoutConstraints()
        if selectedIndex >= itemViews.count {
            selectedIndex = max(0, itemViews.count - 1)
        }
        applySelection(animated: false)
    }

    private func applyLayoutConstraints() {
        for constraint in itemWidthConstraints { constraint.isActive = !isRail }
        for constraint in railItemHeights { constraint.isActive = isRail }
        centerHostWidth?.isActive = !isRail
        centerHostHeight?.isActive = isRail
    }

    private func applySelection(animated: Bool) {
        let apply = { for (index, view) in self.itemViews.enumerated() { view.setSelected(index == self.selectedIndex) } }
        if animated { UIView.animate(withDuration: 0.25, delay: 0, options: [.curveEaseOut, .beginFromCurrentState], animations: apply) } else { apply() }
    }

    private static func makeCenterButton(_ action: CenterAction) -> UIControl {
        let button = UIControl()
        button.backgroundColor = YKTokens.accent
        button.layer.cornerRadius = actionSize / 2
        let icon = UIImageView(
            image: YKImage.named(
                action.symbol, configuration: UIImage.SymbolConfiguration(pointSize: 24, weight: .semibold)))
        icon.tintColor = YKTokens.onAccent
        icon.contentMode = .center
        icon.isUserInteractionEnabled = false
        icon.translatesAutoresizingMaskIntoConstraints = false
        button.addSubview(icon)
        button.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            button.widthAnchor.constraint(equalToConstant: actionSize),
            button.heightAnchor.constraint(equalToConstant: actionSize),
            icon.centerXAnchor.constraint(equalTo: button.centerXAnchor),
            icon.centerYAnchor.constraint(equalTo: button.centerYAnchor),
        ])
        button.isAccessibilityElement = true
        button.accessibilityTraits = .button
        button.accessibilityLabel = action.label
        button.accessibilityIdentifier = "tab.\(action.id)"
        button.addAction(UIAction { [weak button] _ in if let button { YKMotion.press(button, pressed: false) } }, for: [.touchUpInside, .touchUpOutside, .touchCancel])
        button.addAction(UIAction { [weak button] _ in if let button { YKMotion.press(button, pressed: true) } }, for: [.touchDown, .touchDragEnter])
        return button
    }
}

// MARK: - YKTabItemView

/// The Mihon icon end states, with a 64 × 32 soft capsule behind the selected icon.
@MainActor
private final class YKTabItemView: UIControl {
    private let item: YKBottomBar.Item
    private let pill = UIView()
    private let icon = UIImageView()
    private let label = UILabel()
    private let badge = YKBadgeLabel(frame: .zero)
    private var pillTop: NSLayoutConstraint?
    private var pillCenterY: NSLayoutConstraint?
    private var labelZeroHeight: NSLayoutConstraint?
    private static let capsuleWidth: CGFloat = 64
    private static let capsuleHeight: CGFloat = 32
    private static let iconSize: CGFloat = 24
    private static let labelGap: CGFloat = 2
    private static let labelMaximumSize: CGFloat = 14
    private static let iconTransitionDuration: TimeInterval = 0.25

    override var isHighlighted: Bool {
        didSet {
            // Press fills the capsule instead of washing the whole item out (audit #3/#4).
            let color: UIColor = isHighlighted
                ? YKTokens.accentSoft.withAlphaComponent(0.6)
                : (isSelected ? YKTokens.accentSoft : .clear)
            UIView.animate(withDuration: 0.12, delay: 0, options: [.curveEaseOut, .beginFromCurrentState]) {
                self.pill.backgroundColor = color
            }
        }
    }

    init(item: YKBottomBar.Item) {
        self.item = item
        super.init(frame: .zero)
        pill.layer.cornerRadius = Self.capsuleHeight / 2
        pill.isUserInteractionEnabled = false
        pill.translatesAutoresizingMaskIntoConstraints = false
        addSubview(pill)

        icon.contentMode = .scaleAspectFit
        icon.translatesAutoresizingMaskIntoConstraints = false
        addSubview(icon)
        label.text = item.title
        label.font = YKFont.preferredFont(forTextStyle: .caption2, maximumPointSize: Self.labelMaximumSize)
        label.textAlignment = .center
        label.adjustsFontForContentSizeCategory = true
        label.adjustsFontSizeToFitWidth = true
        label.minimumScaleFactor = 0.7
        label.translatesAutoresizingMaskIntoConstraints = false
        addSubview(label)

        badge.isHidden = true
        badge.isAccessibilityElement = false
        badge.translatesAutoresizingMaskIntoConstraints = false
        addSubview(badge)

        let capsuleWidth = pill.widthAnchor.constraint(equalToConstant: Self.capsuleWidth)
        capsuleWidth.priority = .defaultHigh
        let pillTop = pill.topAnchor.constraint(equalTo: topAnchor)
        let pillCenterY = pill.centerYAnchor.constraint(equalTo: centerYAnchor)
        let labelZeroHeight = label.heightAnchor.constraint(equalToConstant: 0)
        self.pillTop = pillTop
        self.pillCenterY = pillCenterY
        self.labelZeroHeight = labelZeroHeight
        NSLayoutConstraint.activate([
            heightAnchor.constraint(greaterThanOrEqualToConstant: YKSpace.hitTarget),
            pillTop,
            pill.centerXAnchor.constraint(equalTo: centerXAnchor),
            capsuleWidth,
            pill.widthAnchor.constraint(lessThanOrEqualTo: widthAnchor),
            pill.heightAnchor.constraint(equalToConstant: Self.capsuleHeight),
            icon.centerXAnchor.constraint(equalTo: pill.centerXAnchor),
            icon.centerYAnchor.constraint(equalTo: pill.centerYAnchor),
            icon.widthAnchor.constraint(equalToConstant: Self.iconSize),
            icon.heightAnchor.constraint(equalToConstant: Self.iconSize),
            label.topAnchor.constraint(equalTo: pill.bottomAnchor, constant: Self.labelGap),
            label.leadingAnchor.constraint(equalTo: leadingAnchor),
            label.trailingAnchor.constraint(equalTo: trailingAnchor),
            label.bottomAnchor.constraint(lessThanOrEqualTo: bottomAnchor),
            badge.centerXAnchor.constraint(equalTo: icon.trailingAnchor, constant: 2),
            badge.centerYAnchor.constraint(equalTo: icon.topAnchor, constant: 1),
        ])
        isAccessibilityElement = true
        accessibilityLabel = item.title
        accessibilityIdentifier = "tab.\(item.id)"
        showsLargeContentViewer = true
        largeContentTitle = item.title
        addInteraction(UILargeContentViewerInteraction())
        setSelected(false)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    /// Hides the title and keeps the spoken label. The icon then sits in the middle of the item.
    func setShowsLabel(_ shows: Bool) {
        label.isHidden = !shows
        pillTop?.isActive = shows
        pillCenterY?.isActive = !shows
        labelZeroHeight?.isActive = !shows
    }

    func setSelected(_ selected: Bool) {
        let changed = isSelected != selected
        isSelected = selected
        let symbol = selected ? (item.selectedSymbol ?? item.symbol) : item.symbol
        let image = YKImage.named(symbol, configuration: UIImage.SymbolConfiguration(pointSize: Self.iconSize, weight: .regular))
        largeContentImage = image
        // ponytail: Native crossfade keeps the exact icon end states without an SVG runtime.
        if changed, window != nil, !YKMotion.reduceMotion {
            UIView.transition(with: icon, duration: Self.iconTransitionDuration,
                              options: [.transitionCrossDissolve, .beginFromCurrentState, .allowUserInteraction]) {
                self.icon.image = image
            }
        } else {
            icon.image = image
        }
        let tint = selected ? YKTokens.accent : YKTokens.muted
        icon.tintColor = tint
        label.textColor = tint
        // One font for both states: resetting it on every call only re-measures the label (audit #3).
        if changed {
            label.font = YKFont.preferredFont(forTextStyle: .caption2, maximumPointSize: Self.labelMaximumSize)
        }
        pill.backgroundColor = selected ? YKTokens.accentSoft : .clear
        accessibilityTraits = selected ? [.button, .selected] : .button
        // Subtle settle on select; Reduce Motion keeps the single cross-fade above (audit #3).
        if changed, selected, window != nil, !YKMotion.reduceMotion {
            icon.transform = CGAffineTransform(scaleX: 1.06, y: 1.06)
            UIView.animate(
                withDuration: 0.25, delay: 0, usingSpringWithDamping: 0.9, initialSpringVelocity: 0,
                options: [.beginFromCurrentState, .allowUserInteraction]
            ) {
                self.icon.transform = .identity
            }
        }
    }

    /// Shows the count. Zero or less hides the badge and clears the spoken value.
    func setBadge(_ count: Int, accessibilityValue spoken: String? = nil) {
        badge.isHidden = count <= 0
        guard count > 0 else {
            accessibilityValue = nil
            return
        }
        badge.text = count > 99 ? "99+" : String(count)
        accessibilityValue = spoken ?? String(count)
    }
}

/// A small count badge on a tab icon. It sits on the icon's top trailing corner.
/// Fill is the Mihon unread color. Text grows to 14 pt without covering the icon.
@MainActor
private final class YKBadgeLabel: UILabel {
    private let insets = UIEdgeInsets(top: 1, left: 5, bottom: 1, right: 5)

    override init(frame: CGRect) {
        super.init(frame: frame)
        backgroundColor = YKTokens.unread
        textColor = YKTokens.unreadInk
        textAlignment = .center
        numberOfLines = 1
        font = YKFont.caption(10, .semibold, maximumPointSize: 14)
        adjustsFontForContentSizeCategory = true
        layer.masksToBounds = true
        setContentHuggingPriority(.required, for: .horizontal)
        setContentCompressionResistancePriority(.required, for: .horizontal)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    override func drawText(in rect: CGRect) {
        super.drawText(in: rect.inset(by: insets))
    }

    override var intrinsicContentSize: CGSize {
        let size = super.intrinsicContentSize
        return CGSize(
            width: size.width + insets.left + insets.right,
            height: max(18, size.height + insets.top + insets.bottom))
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        layer.cornerRadius = bounds.height / 2
    }
}

extension UIViewController {
    /// The app shell that holds this screen. Tab roots use it to hide the bottom bar during a selection,
    /// and feature owners use it to set the Updates or Browse badge.
    @MainActor var ykTabShell: YKTabShell? {
        var controller: UIViewController? = self
        while let current = controller {
            if let shell = current as? YKTabShell { return shell }
            controller = current.parent
        }
        return nil
    }
}
