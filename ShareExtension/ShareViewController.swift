import UIKit
import UniformTypeIdentifiers

/// Share › Spindle: an album, song, playlist or artist shared from the Music app (or any
/// music.apple.com link), or a show or episode from the Podcasts app, is handed to Spindle,
/// which opens and offers to record it. In the App Store build, where a share extension isn't allowed
/// to open its app, the link is copied, ready for Paste a link in Spindle.
final class ShareViewController: UIViewController {
    private let titleLabel = UILabel()
    private let messageLabel = UILabel()
    private let doneButton = UIButton(type: .system)

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .systemBackground
        titleLabel.text = "Spindle"
        titleLabel.font = .preferredFont(forTextStyle: .headline)
        #if !APPSTORE
        messageLabel.text = "Opening Spindle…"
        #endif
        messageLabel.font = .preferredFont(forTextStyle: .body)
        messageLabel.textColor = .secondaryLabel
        messageLabel.numberOfLines = 0
        messageLabel.textAlignment = .center
        var config = UIButton.Configuration.filled()
        config.title = "Done"
        config.cornerStyle = .capsule
        doneButton.configuration = config
        doneButton.addTarget(self, action: #selector(finish), for: .touchUpInside)
        doneButton.isHidden = true
        let stack = UIStackView(arrangedSubviews: [titleLabel, messageLabel, doneButton])
        stack.axis = .vertical
        stack.alignment = .center
        stack.spacing = 14
        stack.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(stack)
        NSLayoutConstraint.activate([
            stack.centerYAnchor.constraint(equalTo: view.centerYAnchor),
            stack.leadingAnchor.constraint(equalTo: view.layoutMarginsGuide.leadingAnchor, constant: 12),
            stack.trailingAnchor.constraint(equalTo: view.layoutMarginsGuide.trailingAnchor, constant: -12),
        ])
        Task { @MainActor in await handOver() }
    }

    private func handOver() async {
        guard let link = await sharedLink() else {
            show("Spindle takes links to music from Apple Music, and to shows and episodes from Apple Podcasts.")
            return
        }
        #if !APPSTORE
        var c = URLComponents()
        c.scheme = "spindle"
        c.host = "share"
        c.queryItems = [URLQueryItem(name: "url", value: link.absoluteString)]
        if let target = c.url, openContainingApp(target) {
            extensionContext?.completeRequest(returningItems: nil)
            return
        }
        #endif
        UIPasteboard.general.url = link
        if link.host?.lowercased().hasSuffix("podcasts.apple.com") == true {
            show("The link is copied. Open Spindle, choose Record a tape, then Apple Podcasts, and paste it into the search.")
        } else {
            show("The link is copied. Open Spindle, start a new tape from Apple Music, and tap the button beside Paste a link.")
        }
    }

    private func show(_ text: String) {
        messageLabel.text = text
        doneButton.isHidden = false
    }

    @objc private func finish() {
        extensionContext?.completeRequest(returningItems: nil)
    }

    /// The Apple Music or Apple Podcasts link in what was shared: a link, or text with one in it.
    private func sharedLink() async -> URL? {
        let items = (extensionContext?.inputItems as? [NSExtensionItem]) ?? []
        let providers = items.flatMap { $0.attachments ?? [] }
        for p in providers where p.hasItemConformingToTypeIdentifier(UTType.url.identifier) {
            if let item = try? await p.loadItem(forTypeIdentifier: UTType.url.identifier, options: nil), let url = item as? URL,
               Self.isTaken(url) { return url }
        }
        var texts: [String] = items.compactMap { $0.attributedContentText?.string }
        for p in providers where p.hasItemConformingToTypeIdentifier(UTType.plainText.identifier) {
            if let item = try? await p.loadItem(forTypeIdentifier: UTType.plainText.identifier, options: nil), let s = item as? String {
                texts.append(s)
            }
        }
        for t in texts {
            if let url = Self.firstLink(in: t), Self.isTaken(url) { return url }
        }
        return nil
    }

    private static func isTaken(_ url: URL) -> Bool {
        guard let host = url.host?.lowercased() else { return false }
        return host.hasSuffix("music.apple.com") || host.hasSuffix("podcasts.apple.com") || host.hasSuffix("itunes.apple.com") || host.hasSuffix("apple.co")
    }

    private static func firstLink(in text: String) -> URL? {
        guard let detector = try? NSDataDetector(types: NSTextCheckingResult.CheckingType.link.rawValue) else { return nil }
        return detector.matches(in: text, options: [], range: NSRange(text.startIndex..., in: text)).compactMap(\.url).first
    }

    #if !APPSTORE
    /// Sideloaded builds only: App Review rejects this. Ask the system to open Spindle. A share extension has no direct way to open its
    /// own app; the application object up the responder chain still answers the same
    /// open request an app makes. False if it isn't there to ask.
    private func openContainingApp(_ url: URL) -> Bool {
        let selector = NSSelectorFromString("openURL:options:completionHandler:")
        var responder: UIResponder? = self
        while let r = responder {
            if r.responds(to: selector), r is UIApplication {
                typealias Open = @convention(c) (AnyObject, Selector, NSURL, NSDictionary, AnyObject?) -> Void
                let open = unsafeBitCast(r.method(for: selector), to: Open.self)
                open(r, selector, url as NSURL, NSDictionary(), nil)
                return true
            }
            responder = r.next
        }
        return false
    }
    #endif
}
