import UIKit

// MARK: - YKSheetController

/// A bottom sheet attached to the bottom screen edge. Up to 640 pt wide it also sits on the left and right edges;
/// a wider window centers it. Only the top corners are round (`YKRadius.sheet`).
/// Source: Minto `MintoSheetController` (edge-attached card, footer, keyboard, escape), Berry `BerrySheet` (scrim, snap).
///
/// Layout, from the top edge of the sheet:
/// - Grabber: 8 pt from the top, 36 × 5 pt.
/// - 20 pt gap, so the content starts 33 pt from the top.
/// - `stack`: your content, side margins `YKSpace.screen` (20 pt), spacing `YKSpace.base` (16 pt).
/// - Footer (optional): pinned under the scroll area, above the keyboard. A 1 pt line and 12 pt of space separate it from the content.
/// - 12 pt bottom padding plus the bottom safe area. The padding is the safe area only while the keyboard is hidden.
///
/// Height: `.fit` is the content height. `.full` and tall `.fit` content use the cap of 90% of the screen,
/// and the content scrolls. The scroll view has no bounce and no indicators.
///
/// Width: attached to the safe area on both sides, capped at 640 pt, centered in the free width. With an active
/// division band (iOS 27.1+) the sheet takes the wider side of the band. It stays attached to the bottom edge.
///
/// Dismiss: a scrim tap, a drag down (more than a third of the height, or faster than 800 pt/s) or the VoiceOver
/// escape gesture. `isModalInPresentation = true` blocks all three. Then `confirmDiscard` runs, if you set it.
///
/// Subclass it, fill `stack` in `viewDidLoad`, and show it with `YKSheetController.present(_:from:)`.
/// Use `YKResultSheetController` when the sheet returns a value.
class YKSheetController: UIViewController {
    enum Detent: Sendable {
        /// Content height, capped at 90% of the screen. Taller content scrolls.
        case fit
        /// The tallest sheet (90% of the screen). The content scrolls.
        case full
    }

    /// Vertical, spacing 16, side margins 20. Add rows here. The sheet adds the grabber gap and the bottom padding.
    let stack = UIStackView()

    /// Set before presenting.
    var detent: Detent = .fit

    /// Runs when the user tries to dismiss while `isModalInPresentation` is true (scrim tap, drag, escape).
    /// Show your own alert (`YKAlert`) and call `discard` when the user confirms. nil: the sheet only springs back.
    final var confirmDiscard: ((_ discard: @escaping @MainActor @Sendable () -> Void) -> Void)?

    static let grabberTop: CGFloat = 8
    static let grabberSize = CGSize(width: 36, height: 5)
    static let grabberGap: CGFloat = 20
    /// Distance from the top edge of the sheet to the first content row: 8 + 5 + 20.
    static let grabberZone: CGFloat = grabberTop + grabberSize.height + grabberGap
    /// Bottom padding below the content, on top of the safe area.
    static let bottomPadding: CGFloat = 12
    /// The tallest sheet, as a fraction of the container height.
    static let maxHeightFraction: CGFloat = 0.9
    /// The widest presented sheet. A wider container centers the sheet.
    static let maxWidth: CGFloat = 640

    /// Downward speed (pt/s) of the drag that dismissed the sheet. The dismiss animation uses it.
    fileprivate(set) var dismissVelocity: CGFloat = 0

    private let scrollView = UIScrollView()
    private let grabber = UIView()
    private let footer = UIStackView()
    private let footerLine = UIView()
    private let transition = YKSheetTransition()
    private var scrollBottom: NSLayoutConstraint?
    private var footerBottom: NSLayoutConstraint?
    private var scrollToFooter: NSLayoutConstraint?
    private var bottomInset: CGFloat = 0

    // MARK: View

    override func loadView() {
        let root = YKSheetRootView()
        root.accessibilityViewIsModal = true
        root.onEscape = { [weak self] in self?.attemptDismiss(velocity: 0) ?? false }
        view = root
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = YKTokens.mantle
        view.layer.cornerRadius = YKRadius.sheet
        view.layer.cornerCurve = .continuous
        view.layer.maskedCorners = [.layerMinXMinYCorner, .layerMaxXMinYCorner]

        grabber.backgroundColor = YKTokens.grabber
        grabber.layer.cornerRadius = Self.grabberSize.height / 2
        grabber.isAccessibilityElement = false
        grabber.translatesAutoresizingMaskIntoConstraints = false

        stack.axis = .vertical
        stack.spacing = YKSpace.base
        stack.isLayoutMarginsRelativeArrangement = true
        stack.directionalLayoutMargins = NSDirectionalEdgeInsets(
            top: 0, leading: YKSpace.screen, bottom: 0, trailing: YKSpace.screen)
        stack.translatesAutoresizingMaskIntoConstraints = false

        scrollView.translatesAutoresizingMaskIntoConstraints = false
        scrollView.contentInsetAdjustmentBehavior = .never
        scrollView.bounces = false
        scrollView.alwaysBounceVertical = false
        scrollView.showsVerticalScrollIndicator = false
        scrollView.showsHorizontalScrollIndicator = false
        scrollView.keyboardDismissMode = .interactive

        footer.axis = .vertical
        footer.spacing = YKSpace.md
        footer.isLayoutMarginsRelativeArrangement = true
        footer.directionalLayoutMargins = NSDirectionalEdgeInsets(
            top: YKSpace.md, leading: YKSpace.screen, bottom: 0, trailing: YKSpace.screen)
        footer.isHidden = true
        footer.translatesAutoresizingMaskIntoConstraints = false

        footerLine.backgroundColor = YKTokens.separator
        footerLine.isHidden = true
        footerLine.isAccessibilityElement = false
        footerLine.translatesAutoresizingMaskIntoConstraints = false

        view.addSubview(scrollView)
        view.addSubview(footer)
        view.addSubview(footerLine)
        view.addSubview(grabber)
        scrollView.addSubview(stack)

        let scrollBottom = scrollView.bottomAnchor.constraint(equalTo: view.bottomAnchor)
        let footerBottom = footer.bottomAnchor.constraint(equalTo: view.bottomAnchor)
        self.scrollBottom = scrollBottom
        self.footerBottom = footerBottom
        scrollToFooter = scrollView.bottomAnchor.constraint(equalTo: footer.topAnchor)
        NSLayoutConstraint.activate([
            grabber.topAnchor.constraint(equalTo: view.topAnchor, constant: Self.grabberTop),
            grabber.centerXAnchor.constraint(equalTo: view.centerXAnchor),
            grabber.widthAnchor.constraint(equalToConstant: Self.grabberSize.width),
            grabber.heightAnchor.constraint(equalToConstant: Self.grabberSize.height),
            scrollView.topAnchor.constraint(equalTo: view.topAnchor, constant: Self.grabberZone),
            scrollView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            scrollView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            scrollBottom,
            footer.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            footer.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            footerBottom,
            footerLine.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            footerLine.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            footerLine.topAnchor.constraint(equalTo: footer.topAnchor),
            footerLine.heightAnchor.constraint(equalToConstant: 1),
            stack.topAnchor.constraint(equalTo: scrollView.contentLayoutGuide.topAnchor),
            stack.leadingAnchor.constraint(equalTo: scrollView.contentLayoutGuide.leadingAnchor),
            stack.trailingAnchor.constraint(equalTo: scrollView.contentLayoutGuide.trailingAnchor),
            stack.bottomAnchor.constraint(equalTo: scrollView.contentLayoutGuide.bottomAnchor),
            stack.widthAnchor.constraint(equalTo: scrollView.frameLayoutGuide.widthAnchor),
        ])
        updateBottomConstraints()
        registerForTraitChanges([UITraitPreferredContentSizeCategory.self]) { (sheet: YKSheetController, _) in
            sheet.contentDidChange()
        }
    }

    // MARK: Content

    /// Adds a child view controller's view at the end of `stack`. Use it to host any existing screen section.
    /// The child's view must give its own height (constraints or intrinsic size), because the stack sizes the sheet.
    func host(_ child: UIViewController) {
        loadViewIfNeeded()
        addChild(child)
        stack.addArrangedSubview(child.view)
        child.didMove(toParent: self)
    }

    /// Call after the stack content changes. The sheet animates to the new height (no animation with Reduce Motion).
    func contentDidChange() {
        transition.presentation?.contentDidChange()
    }

    /// Views pinned under the scroll area, above the 12 pt bottom padding, the safe area and the keyboard.
    /// A 1 pt line separates them from the content. The stack content scrolls above them. An empty array removes the footer.
    func setFooter(_ views: [UIView], spacing: CGFloat = YKSpace.md) {
        loadViewIfNeeded()
        footer.arrangedSubviews.forEach { $0.removeFromSuperview() }
        views.forEach { footer.addArrangedSubview($0) }
        footer.spacing = spacing
        footer.isHidden = views.isEmpty
        updateBottomConstraints()
        contentDidChange()
    }

    // MARK: Presenting and dismissing

    /// Shows `sheet` from the bottom edge. Without `presenter` it uses the top-most view controller of the key window.
    /// With a `presenter`, it uses the top-most view controller above it. The keyboard of the screen behind closes first.
    static func present(_ sheet: YKSheetController, from presenter: UIViewController? = nil) {
        guard let top = topMost(from: presenter) else { return }
        // A sheet presented while another controller leaves the screen can end up under it and take no touches.
        // Wait for that dismissal first. The document picker path depends on this.
        if let leaving = top.presentedViewController, leaving.isBeingDismissed {
            let retry: @MainActor () -> Void = {
                YKSheetController.present(sheet, from: top)
            }
            if let coordinator = leaving.transitionCoordinator {
                coordinator.animate(alongsideTransition: nil) { _ in retry() }
            } else {
                retry()
            }
            return
        }
        top.view.endEditing(true)
        sheet.modalPresentationStyle = .custom
        sheet.transitioningDelegate = sheet.transition
        top.present(sheet, animated: true)
    }

    /// The view controller to present from: follow `presentedViewController` to the end.
    static func topMost(from presenter: UIViewController?) -> UIViewController? {
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        let scene = scenes.first { $0.activationState == .foregroundActive } ?? scenes.first
        var top = presenter ?? scene?.keyWindow?.rootViewController
        while let next = top?.presentedViewController, !next.isBeingDismissed { top = next }
        return top
    }

    /// A user dismiss (scrim tap, drag, escape). Returns true when the sheet dismisses.
    /// `isModalInPresentation` blocks it and runs `confirmDiscard` instead.
    @discardableResult
    func attemptDismiss(velocity: CGFloat) -> Bool {
        if isModalInPresentation {
            confirmDiscard? { [weak self] in self?.dismissSheet() }
            return false
        }
        dismissVelocity = max(velocity, 0)
        dismiss(animated: true)
        return true
    }

    /// Dismisses with no check. Use it from your own Close or Save button.
    func dismissSheet(animated: Bool = true) {
        dismissVelocity = 0
        dismiss(animated: animated)
    }

    /// Runs once, after the sheet left the screen, for every dismiss path. Override it. Call `super`.
    func sheetDidDismiss() {}

    // MARK: Used by the presentation controller

    /// Sheet height for `width` without the bottom safe area: grabber zone + content + footer + bottom padding.
    fileprivate func fittingHeight(width: CGFloat) -> CGFloat {
        loadViewIfNeeded()
        func height(of view: UIView) -> CGFloat {
            view.systemLayoutSizeFitting(
                CGSize(width: width, height: UIView.layoutFittingCompressedSize.height),
                withHorizontalFittingPriority: .required,
                verticalFittingPriority: .fittingSizeLevel
            ).height
        }
        let footerHeight = footer.isHidden ? 0 : height(of: footer)
        return Self.grabberZone + height(of: stack) + footerHeight + Self.bottomPadding
    }

    /// Safe-area height under the bottom padding. Zero while the keyboard covers the home indicator.
    fileprivate func setBottomInset(_ inset: CGFloat) {
        loadViewIfNeeded()
        bottomInset = inset
        updateBottomConstraints()
    }

    fileprivate var isScrolledToTop: Bool { scrollView.contentOffset.y <= 0.5 }

    fileprivate func owns(_ other: UIView?) -> Bool { other === scrollView }

    fileprivate func pinScrollToTop() {
        if scrollView.contentOffset.y != 0 { scrollView.contentOffset.y = 0 }
    }

    fileprivate func isInFooter(_ view: UIView) -> Bool { view.isDescendant(of: footer) }

    /// With a footer, the scroll view ends at the footer and the footer sits above the bottom padding.
    private func updateBottomConstraints() {
        let hasFooter = !footer.isHidden
        let padding = -(Self.bottomPadding + bottomInset)
        stack.directionalLayoutMargins.bottom = hasFooter ? YKSpace.md : 0
        scrollBottom?.constant = padding
        scrollBottom?.isActive = !hasFooter
        scrollToFooter?.isActive = hasFooter
        footerBottom?.constant = padding
        footerLine.isHidden = !hasFooter
    }
}

/// Root view of a sheet. Handles the VoiceOver escape gesture.
private final class YKSheetRootView: UIView {
    var onEscape: (() -> Bool)?

    override func accessibilityPerformEscape() -> Bool {
        onEscape?() ?? false
    }
}

// MARK: - YKResultSheetController

/// A sheet that returns a typed value. Call `finish(_:)` to dismiss with a value.
/// `onResult` runs once after the sheet left the screen: the value after `finish`, nil after any other dismiss.
///
///     final class PickerSheet: YKResultSheetController<Int> { … finish(3) … }
///     let sheet = PickerSheet()
///     sheet.onResult = { value in … }
///     YKSheetController.present(sheet)
class YKResultSheetController<Value>: YKSheetController {
    final var onResult: (@MainActor @Sendable (Value?) -> Void)?
    private var result: Value?

    /// Stores `value` and dismisses. `isModalInPresentation` does not block it.
    func finish(_ value: Value) {
        result = value
        dismissSheet()
    }

    override func sheetDidDismiss() {
        super.sheetDidDismiss()
        let handler = onResult
        onResult = nil
        handler?(result)
    }
}

// MARK: - YKSheetHeader

/// The one sheet header (INDEX `qaFjp`): a 20/600 title, an optional disclosed trailing
/// text action, a 44 pt disc close (`surface` + 1 pt `separator` ring, as `YKIconButton`),
/// and a hairline under the header. Sheets paint `m-mantle`; fields inside use `m-surface`.
@MainActor
final class YKSheetHeader: UIView {
    let titleLabel = UILabel()
    private let closeButton = UIButton(type: .custom)
    private let divider = UIView()

    init(title: String, trailingTitle: String? = nil, trailingLabel: String? = nil,
         onTrailing: (@MainActor () -> Void)? = nil,
         close: @escaping @MainActor () -> Void) {
        super.init(frame: .zero)
        titleLabel.text = title
        titleLabel.font = YKFont.title(20, .semibold)
        titleLabel.adjustsFontForContentSizeCategory = true
        titleLabel.textColor = YKTokens.textPrimary
        titleLabel.numberOfLines = 0
        titleLabel.accessibilityTraits = .header
        titleLabel.translatesAutoresizingMaskIntoConstraints = false
        addSubview(titleLabel)

        closeButton.setImage(UIImage(systemName: "xmark", withConfiguration: UIImage.SymbolConfiguration(pointSize: 14, weight: .semibold)), for: .normal)
        closeButton.tintColor = YKTokens.textPrimary
        closeButton.backgroundColor = YKTokens.surface
        closeButton.layer.cornerRadius = YKSpace.hitTarget / 2
        closeButton.layer.borderWidth = 1
        closeButton.accessibilityLabel = YKText("Close")
        closeButton.accessibilityIdentifier = "sheet.close"
        closeButton.translatesAutoresizingMaskIntoConstraints = false
        closeButton.addAction(UIAction { _ in YKMotion.press(self.closeButton, pressed: true) }, for: .touchDown)
        closeButton.addAction(UIAction { _ in
            YKMotion.press(self.closeButton, pressed: false)
            close()
        }, for: .touchUpInside)
        closeButton.addAction(UIAction { _ in YKMotion.press(self.closeButton, pressed: false) }, for: [.touchUpOutside, .touchCancel])
        addSubview(closeButton)

        divider.backgroundColor = YKTokens.separator
        divider.isUserInteractionEnabled = false
        divider.translatesAutoresizingMaskIntoConstraints = false
        addSubview(divider)

        var trailing: NSLayoutConstraint?
        if let trailingTitle {
            let button = UIButton(type: .system)
            button.setTitle(trailingTitle, for: .normal)
            button.titleLabel?.font = YKFont.body(16, .medium)
            button.titleLabel?.adjustsFontSizeToFitWidth = false
            button.setTitleColor(YKTokens.textPrimary, for: .normal)
            button.accessibilityLabel = trailingLabel ?? trailingTitle
            button.translatesAutoresizingMaskIntoConstraints = false
            button.addAction(UIAction { _ in onTrailing?() }, for: .touchUpInside)
            addSubview(button)
            trailing = button.leadingAnchor.constraint(equalTo: titleLabel.trailingAnchor, constant: YKSpace.sm)
            NSLayoutConstraint.activate([
                button.widthAnchor.constraint(greaterThanOrEqualToConstant: YKSpace.hitTarget),
                button.heightAnchor.constraint(greaterThanOrEqualToConstant: YKSpace.hitTarget),
                button.centerYAnchor.constraint(equalTo: centerYAnchor),
                button.trailingAnchor.constraint(equalTo: closeButton.leadingAnchor, constant: -YKSpace.xs),
            ])
        }
        NSLayoutConstraint.activate([
            titleLabel.topAnchor.constraint(equalTo: topAnchor, constant: YKSpace.xs),
            titleLabel.leadingAnchor.constraint(equalTo: leadingAnchor),
            titleLabel.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -YKSpace.xs),
            closeButton.trailingAnchor.constraint(equalTo: trailingAnchor),
            closeButton.topAnchor.constraint(equalTo: topAnchor),
            closeButton.widthAnchor.constraint(equalToConstant: YKSpace.hitTarget),
            closeButton.heightAnchor.constraint(equalToConstant: YKSpace.hitTarget),
            divider.leadingAnchor.constraint(equalTo: leadingAnchor),
            divider.trailingAnchor.constraint(equalTo: trailingAnchor),
            divider.topAnchor.constraint(equalTo: bottomAnchor),
            divider.heightAnchor.constraint(equalToConstant: 1),
            heightAnchor.constraint(greaterThanOrEqualToConstant: YKSpace.hitTarget),
        ])
        if let trailing { trailing.isActive = true }
        if trailing == nil {
            titleLabel.trailingAnchor.constraint(equalTo: closeButton.leadingAnchor, constant: -YKSpace.sm).isActive = true
        }
        updateBorder()
        registerForTraitChanges([UITraitUserInterfaceStyle.self, YKThemeTrait.self, YKTrueBlackTrait.self]) { (header: YKSheetHeader, _) in header.updateBorder() }
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    private func updateBorder() {
        closeButton.layer.borderColor = YKTokens.separator.resolvedColor(with: traitCollection).cgColor
    }
}

// MARK: - Transitioning delegate

@MainActor
private final class YKSheetTransition: NSObject, UIViewControllerTransitioningDelegate {
    weak var presentation: YKSheetPresentationController?

    func presentationController(
        forPresented presented: UIViewController, presenting: UIViewController?, source: UIViewController
    ) -> UIPresentationController? {
        let controller = YKSheetPresentationController(presentedViewController: presented, presenting: presenting)
        presentation = controller
        return controller
    }

    func animationController(
        forPresented presented: UIViewController, presenting: UIViewController, source: UIViewController
    ) -> UIViewControllerAnimatedTransitioning? {
        YKSheetAnimator(isPresenting: true)
    }

    func animationController(forDismissed dismissed: UIViewController) -> UIViewControllerAnimatedTransitioning? {
        YKSheetAnimator(isPresenting: false)
    }
}

// MARK: - Animator

/// Slides the sheet in from the bottom (`YKMotion.standard`, no overshoot, so no gap opens under the sheet)
/// and out again. A fast drag keeps its speed. Reduce Motion: a cross-fade of `YKMotion.quick`.
@MainActor
private final class YKSheetAnimator: NSObject, UIViewControllerAnimatedTransitioning {
    private let isPresenting: Bool

    init(isPresenting: Bool) {
        self.isPresenting = isPresenting
    }

    func transitionDuration(using transitionContext: UIViewControllerContextTransitioning?) -> TimeInterval {
        if YKMotion.reduceMotion { return YKMotion.quick }
        return isPresenting ? YKMotion.standard : YKMotion.quick
    }

    func animateTransition(using transitionContext: UIViewControllerContextTransitioning) {
        let controllerKey: UITransitionContextViewControllerKey = isPresenting ? .to : .from
        let viewKey: UITransitionContextViewKey = isPresenting ? .to : .from
        guard let controller = transitionContext.viewController(forKey: controllerKey),
              let view = transitionContext.view(forKey: viewKey) else {
            transitionContext.completeTransition(false)
            return
        }
        let container = transitionContext.containerView
        let reduceMotion = YKMotion.reduceMotion
        let offscreen = CGAffineTransform(translationX: 0, y: container.bounds.height)
        let finish: @MainActor (Bool) -> Void = { _ in
            transitionContext.completeTransition(!transitionContext.transitionWasCancelled)
        }

        if isPresenting {
            if view.superview == nil {
                container.addSubview(view)
                view.frame = transitionContext.finalFrame(for: controller)
            }
            container.layoutIfNeeded()
            view.transform = reduceMotion ? .identity : offscreen
            view.alpha = reduceMotion ? 0 : 1
            UIView.animate(
                withDuration: transitionDuration(using: transitionContext), delay: 0, usingSpringWithDamping: 1,
                initialSpringVelocity: 0, options: [.curveEaseOut, .beginFromCurrentState, .allowUserInteraction],
                animations: {
                    view.transform = .identity
                    view.alpha = 1
                }, completion: finish)
        } else {
            var duration = transitionDuration(using: transitionContext)
            let velocity = (controller as? YKSheetController)?.dismissVelocity ?? 0
            if !reduceMotion, velocity > 0 {
                let remaining = max(container.bounds.height - view.frame.minY, 1)
                duration = min(max(remaining / velocity, 0.12), YKMotion.quick)
            }
            UIView.animate(
                withDuration: duration, delay: 0, options: [.curveEaseIn, .beginFromCurrentState],
                animations: {
                    if reduceMotion { view.alpha = 0 } else { view.transform = offscreen }
                }, completion: finish)
        }
    }
}

// MARK: - Presentation controller

/// Owns the scrim, the sheet frame (left, right and bottom edges of the container), the keyboard and the drag.
@MainActor
private final class YKSheetPresentationController: UIPresentationController, UIGestureRecognizerDelegate {
    /// A drag dismisses after a third of the height, or faster than this speed (pt/s).
    private static let dismissDistanceFraction: CGFloat = 1.0 / 3
    private static let dismissVelocity: CGFloat = 800

    private let scrim = UIView()
    private var heightConstraint: NSLayoutConstraint?
    private var widthConstraint: NSLayoutConstraint?
    private var leadingConstraint: NSLayoutConstraint?
    private var keyboardCovered: CGFloat = 0
    private var lastSize = CGSize.zero

    private var sheet: YKSheetController? { presentedViewController as? YKSheetController }

    override init(presentedViewController: UIViewController, presenting presentingViewController: UIViewController?) {
        super.init(presentedViewController: presentedViewController, presenting: presentingViewController)
        scrim.backgroundColor = YKTokens.scrim
        scrim.isAccessibilityElement = false
        scrim.addGestureRecognizer(UITapGestureRecognizer(target: self, action: #selector(scrimTapped)))
    }

    // MARK: Size

    override var frameOfPresentedViewInContainerView: CGRect {
        sheetFrame()
    }

    /// The horizontal strip that the sheet takes: the safe area, narrowed to the wider side of a division band.
    /// The sheet centers in this strip. A band comes from `ykUsableRegions()`, which reports nothing before iOS 27.1.
    private func sheetRegion() -> CGRect {
        guard let container = containerView, !container.bounds.isEmpty else { return .zero }
        let safe = container.bounds.inset(by: container.safeAreaInsets)
        guard !safe.isEmpty else { return container.bounds }
        let usable = container.ykUsableRegions()
            .map { $0.intersection(safe) }
            .filter { $0.width > 1 && $0.height > 1 }
        return usable.max { $0.width < $1.width } ?? safe
    }

    private func sheetWidth() -> CGFloat {
        min(sheetRegion().width, YKSheetController.maxWidth)
    }

    private func sheetFrame() -> CGRect {
        guard let container = containerView, !container.bounds.isEmpty else { return .zero }
        let region = sheetRegion()
        let width = min(region.width, YKSheetController.maxWidth)
        let height = sheetHeight(width: width)
        return CGRect(
            x: region.midX - width / 2, y: container.bounds.height - keyboardCovered - height,
            width: width, height: height)
    }

    private func sheetHeight() -> CGFloat {
        sheetHeight(width: sheetWidth())
    }

    /// Content height, capped at 90% of the container (less when the keyboard is up). Taller content scrolls.
    private func sheetHeight(width: CGFloat) -> CGFloat {
        guard let container = containerView, let sheet else { return 0 }
        let bottomInset = keyboardCovered > 0 ? 0 : (container.window?.safeAreaInsets.bottom ?? container.safeAreaInsets.bottom)
        sheet.setBottomInset(bottomInset)
        let natural = sheet.detent == .full
            ? CGFloat.greatestFiniteMagnitude
            : sheet.fittingHeight(width: width) + bottomInset
        var limit = container.bounds.height * YKSheetController.maxHeightFraction
        if keyboardCovered > 0 {
            limit = min(limit, container.bounds.height - keyboardCovered - container.safeAreaInsets.top - YKSpace.sm)
        }
        return min(natural, max(limit, 0))
    }

    func contentDidChange() {
        guard let container = containerView else { return }
        let duration = YKMotion.reduceMotion ? 0 : YKMotion.quick
        UIView.animate(withDuration: duration, delay: 0, options: [.beginFromCurrentState, .curveEaseInOut]) {
            self.heightConstraint?.constant = self.sheetHeight()
            container.layoutIfNeeded()
        }
    }

    private func updateHorizontalConstraints() {
        let frame = sheetFrame()
        if leadingConstraint?.constant != frame.minX { leadingConstraint?.constant = frame.minX }
        if widthConstraint?.constant != frame.width { widthConstraint?.constant = frame.width }
    }

    override func containerViewWillLayoutSubviews() {
        super.containerViewWillLayoutSubviews()
        guard let container = containerView, container.bounds.size != lastSize else { return }
        lastSize = container.bounds.size
        heightConstraint?.constant = sheetHeight()
        updateHorizontalConstraints()
    }

    // MARK: Transition

    override func presentationTransitionWillBegin() {
        guard let container = containerView, let presented = presentedView else { return }
        container.keyboardLayoutGuide.usesBottomSafeArea = false
        scrim.frame = container.bounds
        scrim.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        scrim.alpha = 0
        container.addSubview(scrim)

        presented.translatesAutoresizingMaskIntoConstraints = false
        container.addSubview(presented)
        let frame = sheetFrame()
        let height = presented.heightAnchor.constraint(equalToConstant: frame.height)
        let width = presented.widthAnchor.constraint(equalToConstant: frame.width)
        let leading = presented.leadingAnchor.constraint(equalTo: container.leadingAnchor, constant: frame.minX)
        heightConstraint = height
        widthConstraint = width
        leadingConstraint = leading
        NSLayoutConstraint.activate([
            leading,
            width,
            presented.bottomAnchor.constraint(equalTo: container.keyboardLayoutGuide.topAnchor),
            height,
        ])
        let pan = UIPanGestureRecognizer(target: self, action: #selector(handlePan(_:)))
        pan.delegate = self
        presented.addGestureRecognizer(pan)
        NotificationCenter.default.addObserver(
            self, selector: #selector(keyboardWillChange(_:)), name: UIResponder.keyboardWillChangeFrameNotification,
            object: nil)
        container.layoutIfNeeded()

        if let coordinator = presentedViewController.transitionCoordinator {
            coordinator.animate(alongsideTransition: { _ in self.scrim.alpha = 1 })
        } else {
            scrim.alpha = 1
        }
    }

    override func presentationTransitionDidEnd(_ completed: Bool) {
        if !completed { tearDown() }
    }

    override func dismissalTransitionWillBegin() {
        if let coordinator = presentedViewController.transitionCoordinator {
            coordinator.animate(alongsideTransition: { _ in self.scrim.alpha = 0 })
        } else {
            scrim.alpha = 0
        }
    }

    override func dismissalTransitionDidEnd(_ completed: Bool) {
        if completed {
            tearDown()
            sheet?.sheetDidDismiss()
        } else {
            scrim.alpha = 1
        }
    }

    private func tearDown() {
        NotificationCenter.default.removeObserver(self)
        scrim.removeFromSuperview()
    }

    // MARK: Keyboard

    @objc private func keyboardWillChange(_ note: Notification) {
        guard let container = containerView, let info = note.userInfo,
              let screen = container.window?.screen,
              let end = (info[UIResponder.keyboardFrameEndUserInfoKey] as? NSValue)?.cgRectValue else { return }
        let local = container.convert(end, from: screen.coordinateSpace)
        keyboardCovered = max(0, container.bounds.maxY - local.minY)
        let duration = (info[UIResponder.keyboardAnimationDurationUserInfoKey] as? Double) ?? 0.25
        let curve = (info[UIResponder.keyboardAnimationCurveUserInfoKey] as? Int) ?? 7
        UIView.animate(
            withDuration: duration, delay: 0,
            options: [UIView.AnimationOptions(rawValue: UInt(curve) << 16), .beginFromCurrentState]
        ) {
            self.heightConstraint?.constant = self.sheetHeight()
            container.layoutIfNeeded()
        }
    }

    // MARK: Dismiss

    @objc private func scrimTapped() {
        sheet?.attemptDismiss(velocity: 0)
    }

    /// The drag moves the sheet down with the finger. A release past a third of the height, or faster than
    /// 800 pt/s, dismisses. Any other release springs back. The inner scroll view hands the drag to the sheet
    /// when its content is at the top (see `gestureRecognizerShouldBegin`).
    @objc private func handlePan(_ pan: UIPanGestureRecognizer) {
        guard let presented = presentedView, let container = containerView else { return }
        let dy = max(0, pan.translation(in: container).y)
        switch pan.state {
        case .changed:
            presented.transform = CGAffineTransform(translationX: 0, y: dy)
            scrim.alpha = 1 - min(dy / max(presented.bounds.height, 1), 1)
            if dy > 0 { sheet?.pinScrollToTop() }
        case .ended:
            let velocity = pan.velocity(in: container).y
            // Projected release point: a flick that would carry past a third dismisses (audit #8).
            let projected = dy + max(velocity, 0) * 0.18
            let past = projected > presented.bounds.height * Self.dismissDistanceFraction || velocity > Self.dismissVelocity
            if !past || sheet?.attemptDismiss(velocity: velocity) != true { springBack() }
        case .cancelled, .failed:
            springBack()
        default:
            break
        }
    }

    private func springBack() {
        // Shorter return from a travelling drag; damping 0.9 per YKMotion.spring (audit #8).
        let distance = max(presentedView?.transform.ty ?? 0, 0)
        let duration = YKMotion.reduceMotion ? YKMotion.quick : min(max(distance / 1200, 0.12), YKMotion.standard)
        UIView.animate(
            withDuration: duration, delay: 0,
            usingSpringWithDamping: 0.9, initialSpringVelocity: 0, options: [.beginFromCurrentState, .allowUserInteraction]
        ) {
            self.presentedView?.transform = .identity
            self.scrim.alpha = 1
        }
    }

    // MARK: Gestures

    func gestureRecognizerShouldBegin(_ gestureRecognizer: UIGestureRecognizer) -> Bool {
        guard let pan = gestureRecognizer as? UIPanGestureRecognizer, let presented = presentedView, let sheet else {
            return true
        }
        let velocity = pan.velocity(in: presented)
        guard velocity.y > 0, abs(velocity.y) > abs(velocity.x) else { return false }
        let point = pan.location(in: presented)
        if point.y <= YKSheetController.grabberZone { return true }
        var hit = presented.hitTest(point, with: nil)
        if let hit, sheet.isInFooter(hit) { return true }
        // Pickers and nested scroll views keep their own vertical drags.
        while let view = hit, view !== presented {
            if view is UIPickerView || view is UIDatePicker { return false }
            if let scroll = view as? UIScrollView, !sheet.owns(scroll) { return false }
            hit = view.superview
        }
        return sheet.isScrolledToTop
    }

    func gestureRecognizer(
        _ gestureRecognizer: UIGestureRecognizer, shouldRecognizeSimultaneouslyWith other: UIGestureRecognizer
    ) -> Bool {
        sheet?.owns(other.view) ?? false
    }
}
