import UIKit

/// Komikku page previews: the first pages of one chapter, on demand.
/// The sheet asks the engine for the page list and paints the first nine thumbnails.
@MainActor
final class YKPagePreviewsSheet: YKDetailSheet {
    private let context: YKAppContext
    private let manga: YKManga
    private let chapter: YKChapter
    private let spinner = UIActivityIndicatorView(style: .medium)
    private let statusLabel = UILabel()
    private let grid = UIStackView()
    private var loadTask: Task<Void, Never>?
    private static let limit = 9

    init(context: YKAppContext, manga: YKManga, chapter: YKChapter) {
        self.context = context
        self.manga = manga
        self.chapter = chapter
        super.init(title: YKText("Page previews"))
        detent = .full
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    override func viewDidLoad() {
        super.viewDidLoad()
        let subtitle = UILabel()
        subtitle.text = chapter.name
        subtitle.font = YKFont.caption()
        subtitle.adjustsFontForContentSizeCategory = true
        subtitle.textColor = YKTokens.textSecondary
        subtitle.numberOfLines = 2
        stack.addArrangedSubview(subtitle)

        spinner.color = YKTokens.muted
        spinner.hidesWhenStopped = true
        spinner.startAnimating()
        spinner.accessibilityLabel = YKText("Loading pages")
        stack.addArrangedSubview(spinner)

        statusLabel.font = YKFont.caption()
        statusLabel.adjustsFontForContentSizeCategory = true
        statusLabel.textColor = YKTokens.textSecondary
        statusLabel.numberOfLines = 0
        statusLabel.isHidden = true
        stack.addArrangedSubview(statusLabel)

        grid.axis = .vertical
        grid.spacing = YKSpace.sm
        stack.addArrangedSubview(grid)

        let done = Self.filledButton(YKText("Done"))
        done.addAction(UIAction { [weak self] _ in self?.dismissSheet() }, for: .touchUpInside)
        setFooter([UIView(), done])
        load()
    }

    override func viewDidDisappear(_ animated: Bool) {
        super.viewDidDisappear(animated)
        loadTask?.cancel()
    }

    private func load() {
        loadTask?.cancel()
        loadTask = Task { [weak self] in
            guard let self else { return }
            do {
                let response = try await EngineClient.call("pages", [self.manga.sourceID, self.chapter.url])
                let raw = response["pages"] as? [[String: Any]] ?? []
                let urls = raw.compactMap { item -> String? in
                    (item["pageUrl"] as? String).flatMap { $0.isEmpty ? nil : $0 }
                        ?? (item["url"] as? String).flatMap { $0.isEmpty ? nil : $0 }
                }
                guard urls.isEmpty == false else {
                    self.finish(message: YKText("The chapter has no pages."))
                    return
                }
                self.buildRows(urls: Array(urls.prefix(Self.limit)), total: urls.count)
                self.finish(message: nil)
            } catch is CancellationError {
                return
            } catch {
                self.finish(message: error.localizedDescription)
            }
        }
    }

    private func finish(message: String?) {
        spinner.stopAnimating()
        if let message {
            statusLabel.text = message
            statusLabel.isHidden = false
        }
    }

    /// Three thumbnails in a row, then the next row, so the sheet stays readable at largest text.
    private func buildRows(urls: [String], total: Int) {
        if total > urls.count {
            statusLabel.text = String(format: YKText("First %1$d of %2$d pages"), urls.count, total)
            statusLabel.isHidden = false
        }
        var index = 0
        while index < urls.count {
            let slice = Array(urls[index..<min(index + 3, urls.count)])
            let row = UIStackView()
            row.axis = .horizontal
            row.spacing = YKSpace.sm
            row.distribution = .fillEqually
            for (offset, url) in slice.enumerated() {
                row.addArrangedSubview(thumbnail(url: url, number: index + offset + 1))
            }
            while row.arrangedSubviews.count < 3 {
                let filler = UIView()
                row.addArrangedSubview(filler)
            }
            grid.addArrangedSubview(row)
            index += 3
        }
    }

    private func thumbnail(url: String, number: Int) -> UIView {
        let holder = UIView()
        holder.backgroundColor = YKTokens.surface
        holder.layer.cornerRadius = YKRadius.card
        holder.layer.cornerCurve = .continuous
        holder.clipsToBounds = true
        holder.translatesAutoresizingMaskIntoConstraints = false
        holder.heightAnchor.constraint(equalTo: holder.widthAnchor, multiplier: 4.0 / 3.0).isActive = true

        let imageView = UIImageView()
        imageView.contentMode = .scaleAspectFill
        imageView.clipsToBounds = true
        imageView.translatesAutoresizingMaskIntoConstraints = false
        imageView.isAccessibilityElement = false
        holder.addSubview(imageView)
        NSLayoutConstraint.activate([
            imageView.topAnchor.constraint(equalTo: holder.topAnchor),
            imageView.leadingAnchor.constraint(equalTo: holder.leadingAnchor),
            imageView.trailingAnchor.constraint(equalTo: holder.trailingAnchor),
            imageView.bottomAnchor.constraint(equalTo: holder.bottomAnchor),
        ])

        let badge = UILabel()
        badge.text = String(number)
        badge.font = YKFont.caption(11, .semibold)
        badge.adjustsFontForContentSizeCategory = true
        badge.textColor = YKTokens.textPrimary
        badge.backgroundColor = YKTokens.background.withAlphaComponent(0.75)
        badge.textAlignment = .center
        badge.layer.cornerRadius = 9
        badge.layer.cornerCurve = .continuous
        badge.clipsToBounds = true
        badge.translatesAutoresizingMaskIntoConstraints = false
        holder.addSubview(badge)
        NSLayoutConstraint.activate([
            badge.leadingAnchor.constraint(equalTo: holder.leadingAnchor, constant: YKSpace.xs),
            badge.bottomAnchor.constraint(equalTo: holder.bottomAnchor, constant: -YKSpace.xs),
            badge.widthAnchor.constraint(greaterThanOrEqualToConstant: 22),
            badge.heightAnchor.constraint(equalToConstant: 18),
        ])

        holder.isAccessibilityElement = true
        holder.accessibilityTraits = .image
        holder.accessibilityLabel = YKText("Page %@").replacingOccurrences(of: "%@", with: String(number))

        Task { [weak self] in
            guard let self else { return }
            let image = try? await self.context.images.image(
                sourceID: self.manga.sourceID, url: url, kind: .page, maximumPixel: 480)
            guard let image, self.view.window != nil else { return }
            imageView.image = image
        }
        return holder
    }
}
