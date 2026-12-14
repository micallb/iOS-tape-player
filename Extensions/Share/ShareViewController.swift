import UIKit
import UniformTypeIdentifiers

/// Spindle in the share sheet. Takes the link that was shared (Apple Podcasts shares an
/// episode or a show as a podcasts.apple.com link) and hands it to Spindle, which
/// records the episode onto a tape in the podcasts crate.
final class ShareViewController: UIViewController {
    private let card = UIView()
    private let label = UILabel()
    private var handled = false

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .clear
        card.backgroundColor = UIColor(white: 0.08, alpha: 0.96)
        card.layer.cornerRadius = 18
        card.translatesAutoresizingMaskIntoConstraints = false
        label.text = "Recording to Spindle…"
        label.textColor = .white
        label.font = .preferredFont(forTextStyle: .headline)
        label.numberOfLines = 0
        label.textAlignment = .center
        label.translatesAutoresizingMaskIntoConstraints = false
        card.addSubview(label)
        view.addSubview(card)
        NSLayoutConstraint.activate([
            card.centerXAnchor.constraint(equalTo: view.centerXAnchor),
            card.centerYAnchor.constraint(equalTo: view.centerYAnchor),
            card.widthAnchor.constraint(lessThanOrEqualToConstant: 300),
            card.leadingAnchor.constraint(greaterThanOrEqualTo: view.leadingAnchor, constant: 24),
            label.topAnchor.constraint(equalTo: card.topAnchor, constant: 18),
            label.bottomAnchor.constraint(equalTo: card.bottomAnchor, constant: -18),
            label.leadingAnchor.constraint(equalTo: card.leadingAnchor, constant: 22),
            label.trailingAnchor.constraint(equalTo: card.trailingAnchor, constant: -22),
        ])
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        guard !handled else { return }
        handled = true
        sharedText { [weak self] text in
            DispatchQueue.main.async { self?.hand(text) }
        }
    }

    /// The shared link (or text) as a string.
    private func sharedText(_ done: @escaping (String?) -> Void) {
        let providers = (extensionContext?.inputItems as? [NSExtensionItem] ?? [])
            .flatMap { $0.attachments ?? [] }
        if let p = providers.first(where: { $0.hasItemConformingToTypeIdentifier(UTType.url.identifier) }) {
            p.loadItem(forTypeIdentifier: UTType.url.identifier, options: nil) { item, _ in
                if let url = item as? URL { done(url.absoluteString) }
                else if let s = item as? String { done(s) }
                else if let d = item as? Data { done(String(data: d, encoding: .utf8)) }
                else { done(nil) }
            }
        } else if let p = providers.first(where: { $0.hasItemConformingToTypeIdentifier(UTType.plainText.identifier) }) {
            p.loadItem(forTypeIdentifier: UTType.plainText.identifier, options: nil) { item, _ in
                done(item as? String)
            }
        } else {
            done(nil)
        }
    }

    private func hand(_ text: String?) {
        guard let text, !text.isEmpty,
              let encoded = text.addingPercentEncoding(withAllowedCharacters: .alphanumerics),
              let url = URL(string: "spindle://podcast?url=" + encoded) else {
            finish("Nothing here Spindle can record")
            return
        }
        guard open(url) else {
            finish("Open Spindle and paste the link into podcast search")
            return
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { [weak self] in
            self?.extensionContext?.completeRequest(returningItems: nil)
        }
    }

    /// Open Spindle with the link, through the application object at the end of the
    /// responder chain (looked up by name: the extension-only API set leaves it out).
    private func open(_ url: URL) -> Bool {
        let sel = NSSelectorFromString("openURL:options:completionHandler:")
        var responder: UIResponder? = self
        while let r = responder {
            if r.responds(to: sel), let imp = r.method(for: sel) {
                typealias Open = @convention(c) (AnyObject, Selector, NSURL, NSDictionary, AnyObject?) -> Void
                let call = unsafeBitCast(imp, to: Open.self)
                call(r, sel, url as NSURL, NSDictionary(), nil)
                return true
            }
            responder = r.next
        }
        return false
    }

    private func finish(_ message: String) {
        label.text = message
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.6) { [weak self] in
            self?.extensionContext?.completeRequest(returningItems: nil)
        }
    }
}
