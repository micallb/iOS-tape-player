import Foundation
import SwiftUI

/// Show notes (or lyrics) as a file carries them, often as a web page's HTML, turned into
/// readable text: paragraphs, bullets, working links and, for an episode, timestamps you
/// can tap to wind the tape there.
enum ShowNotes {
    /// The scheme of a timestamp's link; the host is the time in seconds.
    static let seekScheme = "spindle-seek"

    static func looksLikeHTML(_ s: String) -> Bool {
        s.range(of: #"</?(p|br|a|ul|ol|li|div|span|strong|em|b|i|h[1-6])\b[^>]*>"#,
                options: [.regularExpression, .caseInsensitive]) != nil
            || s.range(of: #"&(nbsp|amp|quot|#\d+);"#, options: .regularExpression) != nil
    }

    /// The text to show. `timestamps` links "12:34" and "1:02:03" to their moment.
    static func render(_ raw: String, timestamps: Bool, linkColor: Color) -> AttributedString {
        var out = looksLikeHTML(raw) ? fromHTML(raw) : AttributedString(raw.trimmingCharacters(in: .whitespacesAndNewlines))
        linkBareURLs(&out, color: linkColor)
        if timestamps { linkTimestamps(&out, color: linkColor) }
        return out
    }

    // MARK: HTML

    private static func fromHTML(_ html: String) -> AttributedString {
        var out = AttributedString()
        var link: URL?
        var bold = 0, italic = 0
        var listDepth = 0
        // Whitespace in HTML is collapsed; only the tags make lines.
        func text(_ s: String) {
            var t = decode(s).replacingOccurrences(of: #"\s+"#, with: " ", options: .regularExpression)
            if out.characters.last.map({ $0 == "\n" }) ?? true {
                t = String(t.drop(while: { $0 == " " }))
            }
            guard !t.isEmpty else { return }
            var a = AttributedString(t)
            if let link { a.link = link }
            if bold > 0 { a.inlinePresentationIntent = .stronglyEmphasized }
            if italic > 0 { a.inlinePresentationIntent = (a.inlinePresentationIntent ?? []).union(.emphasized) }
            out += a
        }
        func newline(_ n: Int) {
            // Trim trailing spaces, then make sure there are (at least) n line breaks.
            while out.characters.last == " " { out.characters.removeLast() }
            guard !out.characters.isEmpty else { return }
            var have = 0
            for c in out.characters.reversed() { if c == "\n" { have += 1 } else { break } }
            if have < n { out += AttributedString(String(repeating: "\n", count: n - have)) }
        }

        let tag = try? NSRegularExpression(pattern: #"<(/?)([a-zA-Z0-9]+)([^>]*)>"#)
        let ns = html as NSString
        var at = 0
        for m in tag?.matches(in: html, range: NSRange(location: 0, length: ns.length)) ?? [] {
            if m.range.location > at { text(ns.substring(with: NSRange(location: at, length: m.range.location - at))) }
            at = m.range.location + m.range.length
            let closing = ns.substring(with: m.range(at: 1)) == "/"
            let name = ns.substring(with: m.range(at: 2)).lowercased()
            let attrs = ns.substring(with: m.range(at: 3))
            switch name {
            case "br": newline(1)
            case "p", "div", "h1", "h2", "h3", "h4", "h5", "h6", "blockquote":
                newline(closing ? 2 : (out.characters.isEmpty ? 0 : 2))
                if name.hasPrefix("h") && name.count == 2 { bold += closing ? -1 : 1 }
            case "ul", "ol":
                listDepth += closing ? -1 : 1
                newline(closing ? 2 : 1)
            case "li":
                if closing { newline(1) } else {
                    newline(1)
                    out += AttributedString(String(repeating: "   ", count: max(0, listDepth - 1)) + "•  ")
                }
            case "a":
                if closing { link = nil } else { link = href(attrs) }
            case "b", "strong": bold = max(0, bold + (closing ? -1 : 1))
            case "i", "em": italic = max(0, italic + (closing ? -1 : 1))
            default: break
            }
        }
        if at < ns.length { text(ns.substring(from: at)) }
        // No more than one blank line anywhere, and none at the ends.
        var s = out
        while let r = s.range(of: "\n\n\n") { s.replaceSubrange(r, with: AttributedString("\n\n")) }
        while s.characters.first == "\n" { s.characters.removeFirst() }
        while let last = s.characters.last, last == "\n" || last == " " { s.characters.removeLast() }
        return s
    }

    private static func href(_ attrs: String) -> URL? {
        guard let r = attrs.range(of: #"href\s*=\s*("[^"]*"|'[^']*'|[^\s>]+)"#, options: .regularExpression) else { return nil }
        var v = String(attrs[r])
        v = String(v[v.index(after: v.firstIndex(of: "=")!)...]).trimmingCharacters(in: .whitespaces)
        v = v.trimmingCharacters(in: CharacterSet(charactersIn: "\"'"))
        guard let url = URL(string: decode(v)), let scheme = url.scheme?.lowercased(),
              ["http", "https", "mailto"].contains(scheme) else { return nil }
        return url
    }

    private static let entities: [String: String] = [
        "nbsp": " ", "amp": "&", "lt": "<", "gt": ">", "quot": "\"", "apos": "'",
        "rsquo": "’", "lsquo": "‘", "rdquo": "”", "ldquo": "“", "mdash": "—", "ndash": "–",
        "hellip": "…", "bull": "•", "middot": "·", "copy": "©", "reg": "®", "trade": "™",
    ]

    private static func decode(_ s: String) -> String {
        guard s.contains("&") else { return s }
        var out = ""
        var i = s.startIndex
        while i < s.endIndex {
            if s[i] == "&", let semi = s[i...].prefix(12).firstIndex(of: ";") {
                let name = String(s[s.index(after: i)..<semi])
                var rep: String?
                if name.hasPrefix("#x") || name.hasPrefix("#X") {
                    rep = UInt32(name.dropFirst(2), radix: 16).flatMap { Unicode.Scalar($0) }.map { String(Character($0)) }
                } else if name.hasPrefix("#") {
                    rep = UInt32(name.dropFirst()).flatMap { Unicode.Scalar($0) }.map { String(Character($0)) }
                } else {
                    rep = entities[name.lowercased()]
                }
                if let rep {
                    out += rep
                    i = s.index(after: semi)
                    continue
                }
            }
            out.append(s[i])
            i = s.index(after: i)
        }
        return out
    }

    // MARK: links in the text

    private static func linkBareURLs(_ s: inout AttributedString, color: Color) {
        let plain = String(s.characters)
        guard let detector = try? NSDataDetector(types: NSTextCheckingResult.CheckingType.link.rawValue) else { return }
        for m in detector.matches(in: plain, range: NSRange(plain.startIndex..., in: plain)) {
            guard let url = m.url, let r = Range(m.range, in: plain),
                  let ar = attributedRange(r, in: plain, of: s), s[ar].link == nil else { continue }
            s[ar].link = url
        }
        for run in s.runs where run.link != nil {
            s[run.range].foregroundColor = color
            s[run.range].underlineStyle = Text.LineStyle.single
        }
    }

    private static func linkTimestamps(_ s: inout AttributedString, color: Color) {
        let plain = String(s.characters)
        guard let re = try? NSRegularExpression(pattern: #"(?<![\d:])(?:(\d{1,2}):)?(\d{1,2}):(\d{2})(?![\d:])"#) else { return }
        for m in re.matches(in: plain, range: NSRange(plain.startIndex..., in: plain)) {
            func n(_ i: Int) -> Int? {
                guard let r = Range(m.range(at: i), in: plain) else { return nil }
                return Int(plain[r])
            }
            guard let mm = n(2), let ss = n(3), ss < 60 else { continue }
            let hh = n(1) ?? 0
            if n(1) != nil, mm >= 60 { continue }
            let seconds = hh * 3600 + mm * 60 + ss
            guard let r = Range(m.range, in: plain), let ar = attributedRange(r, in: plain, of: s),
                  s[ar].link == nil || s[ar].link?.scheme == "http" || s[ar].link?.scheme == "https",
                  let url = URL(string: "\(seekScheme)://\(seconds)") else { continue }
            s[ar].link = url
            s[ar].foregroundColor = color
            s[ar].inlinePresentationIntent = .stronglyEmphasized
        }
    }

    private static func attributedRange(_ r: Range<String.Index>, in plain: String, of s: AttributedString) -> Range<AttributedString.Index>? {
        let lo = plain.distance(from: plain.startIndex, to: r.lowerBound)
        let len = plain.distance(from: r.lowerBound, to: r.upperBound)
        let a = s.characters.index(s.startIndex, offsetBy: lo)
        let b = s.characters.index(a, offsetBy: len)
        return a..<b
    }

    /// The moment a timestamp link points at, in seconds.
    static func seconds(in url: URL) -> Double? {
        guard url.scheme == seekScheme, let h = url.host, let s = Double(h) else { return nil }
        return s
    }
}
