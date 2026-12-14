import UIKit

/// Komikku's panorama cover: the whole cover on a dark canvas, pinch and double tap to zoom,
/// with Close and Share. The app's cover sheet keeps the file actions; this view shows the art.
final class YKCoverViewerController: UIViewController, UIScrollViewDelegate {
    private let image: UIImage
    private let caption: String
    private let scroll = UIScrollView()
    private let imageView = UIImageView()
    private let closeButton = UIButton(type: .system)
    private let shareButton = UIButton(type: .system)

    init(image: UIImage, caption: String) {
        self.image = image
        self.caption = caption
        super.init(nibName: nil, bundle: nil)
        modalPresentationStyle = .fullScreen
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    override var preferredStatusBarStyle: UIStatusBarStyle { .lightContent }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .black

        scroll.frame = view.bounds
        scroll.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        scroll.delegate = self
        scroll.minimumZoomScale = 1
        scroll.maximumZoomScale = 4
        // House rule: no overscroll. disableOverscroll also clears the zoom bounce.
        scroll.disableOverscroll()
        scroll.bouncesZoom = false
        scroll.contentInsetAdjustmentBehavior = .never
        view.addSubview(scroll)

        imageView.image = image
        imageView.contentMode = .scaleToFill
        imageView.isUserInteractionEnabled = true
        imageView.accessibilityLabel = caption
        imageView.accessibilityTraits = .image
        scroll.addSubview(imageView)

        let doubleTap = UITapGestureRecognizer(target: self, action: #selector(toggleZoom(_:)))
        doubleTap.numberOfTapsRequired = 2
        scroll.addGestureRecognizer(doubleTap)

        configure(closeButton, symbol: "xmark", label: YKText("Close", key: "action_close"))
        closeButton.addAction(UIAction { [weak self] _ in self?.dismiss(animated: true) }, for: .touchUpInside)
        configure(shareButton, symbol: "square.and.arrow.up", label: YKText("Share", key: "action_share"))
        shareButton.addAction(UIAction { [weak self] _ in self?.share() }, for: .touchUpInside)
        view.addSubview(closeButton)
        view.addSubview(shareButton)

        NSLayoutConstraint.activate([
            closeButton.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor, constant: YKSpace.xs),
            closeButton.leadingAnchor.constraint(equalTo: view.safeAreaLayoutGuide.leadingAnchor, constant: YKSpace.screen),
            shareButton.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor, constant: YKSpace.xs),
            shareButton.trailingAnchor.constraint(equalTo: view.safeAreaLayoutGuide.trailingAnchor, constant: -YKSpace.screen),
        ])
    }

    private func configure(_ button: UIButton, symbol: String, label: String) {
        button.setImage(UIImage(systemName: symbol,
                                withConfiguration: UIImage.SymbolConfiguration(pointSize: 17, weight: .semibold)),
                        for: .normal)
        button.tintColor = .white
        button.backgroundColor = UIColor.white.withAlphaComponent(0.16)
        button.layer.cornerRadius = 22
        button.layer.cornerCurve = .continuous
        button.translatesAutoresizingMaskIntoConstraints = false
        button.widthAnchor.constraint(equalToConstant: 44).isActive = true
        button.heightAnchor.constraint(equalToConstant: 44).isActive = true
        button.accessibilityLabel = label
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        guard scroll.zoomScale == 1, scroll.bounds.width > 0, scroll.bounds.height > 0 else { return }
        layoutFittedImage()
    }

    /// Sizes the image view to the aspect-fitted image, centred in the scroll bounds, so
    /// zoom rects are computed in displayed-image coordinates, not letterbox coordinates.
    private func layoutFittedImage() {
        guard image.size.width > 0, image.size.height > 0 else { return }
        let scale = min(scroll.bounds.width / image.size.width, scroll.bounds.height / image.size.height)
        let size = CGSize(width: image.size.width * scale, height: image.size.height * scale)
        imageView.frame = CGRect(origin: .zero, size: size)
        scroll.contentSize = size
        // Centre the fitted image with insets, keeping the image view at the content origin.
        scroll.contentInset = UIEdgeInsets(
            top: (scroll.bounds.height - size.height) / 2,
            left: (scroll.bounds.width - size.width) / 2,
            bottom: (scroll.bounds.height - size.height) / 2,
            right: (scroll.bounds.width - size.width) / 2)
    }

    @objc private func toggleZoom(_ gesture: UITapGestureRecognizer) {
        if scroll.zoomScale > 1 {
            scroll.setZoomScale(1, animated: true)
            return
        }
        let point = gesture.location(in: imageView)
        let size = CGSize(width: imageView.bounds.width / 2.5, height: imageView.bounds.height / 2.5)
        scroll.zoom(to: CGRect(x: point.x - size.width / 2, y: point.y - size.height / 2,
                               width: size.width, height: size.height), animated: true)
    }

    func viewForZooming(in scrollView: UIScrollView) -> UIView? { imageView }

    private func share() {
        let controller = UIActivityViewController(activityItems: [image], applicationActivities: nil)
        controller.popoverPresentationController?.sourceView = shareButton
        controller.popoverPresentationController?.sourceRect = shareButton.bounds
        present(controller, animated: true)
    }

    /// Escape and the system dismiss gesture close the viewer, as any modal must.
    override func accessibilityPerformEscape() -> Bool {
        dismiss(animated: true)
        return true
    }
}
