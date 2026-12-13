import Foundation
import UIKit

/// The Gemini API, called straight from the phone with the user's own key.
/// Model names change often, so the app asks Google which models the key can use and
/// picks the newest fast text model and the newest non-Pro image model. Both can be
/// overridden in Settings.
enum Gemini {
    static let base = "https://generativelanguage.googleapis.com/v1beta"
    static let keyAccount = "geminiKey"

    enum Failure: LocalizedError {
        case noKey
        case api(Int, String)
        case noModel(String)
        case noImage(String)
        case badReply

        var errorDescription: String? {
            switch self {
            case .noKey: "Add a Gemini API key first."
            case .api(let code, let msg):
                switch code {
                case 400 where msg.lowercased().contains("api key"): "Google rejected that API key. Check it in Settings."
                case 429: "Gemini's quota for this key is used up. Image models usually need billing turned on for the key in Google AI Studio. (\(msg))"
                case 403: "This key isn't allowed to use that model. (\(msg))"
                default: "Gemini error \(code): \(msg)"
                }
            case .noModel(let kind): "No \(kind) model is available to this key."
            case .noImage(let why): "Gemini didn't return a picture (\(why))."
            case .badReply: "Gemini's answer couldn't be read. Try again."
            }
        }
    }

    static var apiKey: String? {
        let k = Keychain.get(keyAccount)?.trimmingCharacters(in: .whitespacesAndNewlines)
        return (k?.isEmpty ?? true) ? nil : k
    }

    // MARK: models

    struct Models { var text: String; var image: String }
    private static var cached: (key: String, models: Models)?

    static func models() async throws -> Models {
        guard let key = apiKey else { throw Failure.noKey }
        let d = UserDefaults.standard
        let textOverride = d.string(forKey: "geminiTextModel")?.trimmingCharacters(in: .whitespaces) ?? ""
        let imageOverride = d.string(forKey: "geminiImageModel")?.trimmingCharacters(in: .whitespaces) ?? ""
        if !textOverride.isEmpty && !imageOverride.isEmpty { return Models(text: textOverride, image: imageOverride) }
        if let cached, cached.key == key {
            return Models(text: textOverride.isEmpty ? cached.models.text : textOverride,
                          image: imageOverride.isEmpty ? cached.models.image : imageOverride)
        }
        var names: [String] = []
        var token: String?
        repeat {
            var url = "\(base)/models?pageSize=200"
            if let token { url += "&pageToken=\(token)" }
            let root = try await request(URL(string: url)!, body: nil, key: key)
            for m in root["models"] as? [[String: Any]] ?? [] {
                guard let name = m["name"] as? String,
                      (m["supportedGenerationMethods"] as? [String] ?? []).contains("generateContent") else { continue }
                names.append(name.replacingOccurrences(of: "models/", with: ""))
            }
            token = root["nextPageToken"] as? String
        } while token != nil && names.count < 2000

        func version(_ n: String) -> Double {
            guard let r = n.range(of: #"gemini-(\d+(\.\d+)?)"#, options: .regularExpression) else { return 0 }
            return Double(n[r].dropFirst("gemini-".count)) ?? 0
        }
        func rank(_ list: [String], _ bonus: (String) -> Double) -> String? {
            list.max { a, b in
                let va = version(a), vb = version(b)
                if va != vb { return va < vb }
                return bonus(a) < bonus(b)
            }
        }
        let lower = names.map { $0.lowercased() }
        let imageModels = zip(names, lower).filter { $0.1.contains("gemini") && $0.1.contains("image") && !$0.1.contains("imagen") }.map(\.0)
        let textModels = zip(names, lower).filter { n, l in
            l.contains("gemini") && l.contains("flash")
                && !["image", "tts", "audio", "live", "embed", "vision", "learnlm", "robotics", "computer"].contains { l.contains($0) }
        }.map(\.0)
        // Cheapest decent: prefer Flash over Pro for images, stable over preview.
        let image = rank(imageModels) { n in
            let l = n.lowercased()
            return (l.contains("flash") ? 2 : 0) - (l.contains("pro") ? 1 : 0) - (l.contains("preview") || l.contains("exp") ? 0.5 : 0)
        }
        let text = rank(textModels) { n in
            let l = n.lowercased()
            return (l.contains("lite") ? -0.3 : 0) - (l.contains("preview") || l.contains("exp") ? 0.5 : 0) - (l.contains("latest") ? 0.1 : 0)
        }
        guard let text = text ?? names.first(where: { $0.contains("gemini") && !$0.contains("image") }) else { throw Failure.noModel("text") }
        guard let image else { throw Failure.noModel("image") }
        let found = Models(text: text, image: image)
        cached = (key, found)
        return Models(text: textOverride.isEmpty ? text : textOverride, image: imageOverride.isEmpty ? image : imageOverride)
    }

    // MARK: calls

    struct Attachment {
        var data: Data
        var mime: String
    }

    /// Ask the text model for JSON.
    static func json(_ prompt: String, attachments: [Attachment] = []) async throws -> [String: Any] {
        guard let key = apiKey else { throw Failure.noKey }
        let model = try await models().text
        var parts: [[String: Any]] = [["text": prompt]]
        parts += attachments.map { ["inlineData": ["mimeType": $0.mime, "data": $0.data.base64EncodedString()]] }
        let body: [String: Any] = [
            "contents": [["role": "user", "parts": parts]],
            "generationConfig": ["responseMimeType": "application/json", "temperature": 0.9],
        ]
        let root = try await request(URL(string: "\(base)/models/\(model):generateContent")!, body: body, key: key)
        let text = replyParts(root).compactMap { $0["text"] as? String }.joined()
        var cleaned = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if cleaned.hasPrefix("```") {
            cleaned = cleaned.replacingOccurrences(of: #"^```[a-zA-Z]*\s*"#, with: "", options: .regularExpression)
            cleaned = cleaned.replacingOccurrences(of: #"\s*```$"#, with: "", options: .regularExpression)
        }
        guard let data = cleaned.data(using: .utf8),
              let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { throw Failure.badReply }
        return obj
    }

    /// Ask the image model for one picture.
    static func image(_ prompt: String, attachments: [Attachment] = [], aspect: String) async throws -> UIImage {
        guard let key = apiKey else { throw Failure.noKey }
        let model = try await models().image
        var parts: [[String: Any]] = [["text": prompt]]
        parts += attachments.map { ["inlineData": ["mimeType": $0.mime, "data": $0.data.base64EncodedString()]] }
        func body(_ withConfig: Bool) -> [String: Any] {
            var config: [String: Any] = ["responseModalities": ["TEXT", "IMAGE"]]
            if withConfig { config["imageConfig"] = ["aspectRatio": aspect] }
            return ["contents": [["role": "user", "parts": parts]], "generationConfig": config]
        }
        let url = URL(string: "\(base)/models/\(model):generateContent")!
        var root: [String: Any]
        do {
            root = try await request(url, body: body(true), key: key)
        } catch Failure.api(400, let msg) where msg.lowercased().contains("imageconfig") || msg.lowercased().contains("aspect") {
            // Older image models don't take imageConfig: say the shape in words instead.
            parts[0] = ["text": prompt + "\nAspect ratio: \(aspect)."]
            root = try await request(url, body: body(false), key: key)
        }
        for part in replyParts(root) {
            let inline = (part["inlineData"] ?? part["inline_data"]) as? [String: Any]
            if let b64 = inline?["data"] as? String, let data = Data(base64Encoded: b64), let img = UIImage(data: data) {
                return img
            }
        }
        let candidate = (root["candidates"] as? [[String: Any]])?.first
        let why = (root["promptFeedback"] as? [String: Any])?["blockReason"] as? String
            ?? candidate?["finishReason"] as? String
            ?? replyParts(root).compactMap { $0["text"] as? String }.joined().prefix(160).description
        throw Failure.noImage(why.isEmpty ? "no reason given" : why)
    }

    private static func replyParts(_ root: [String: Any]) -> [[String: Any]] {
        let candidate = (root["candidates"] as? [[String: Any]])?.first
        return ((candidate?["content"] as? [String: Any])?["parts"] as? [[String: Any]]) ?? []
    }

    private static func request(_ url: URL, body: [String: Any]?, key: String) async throws -> [String: Any] {
        var req = URLRequest(url: url)
        req.setValue(key, forHTTPHeaderField: "x-goog-api-key")
        req.timeoutInterval = 180
        if let body {
            req.httpMethod = "POST"
            req.setValue("application/json", forHTTPHeaderField: "Content-Type")
            req.httpBody = try JSONSerialization.data(withJSONObject: body)
        }
        var attempt = 0
        while true {
            let (data, resp) = try await URLSession.shared.data(for: req)
            let status = (resp as? HTTPURLResponse)?.statusCode ?? 0
            let root = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] ?? [:]
            if (200..<300).contains(status) { return root }
            // Overloaded: wait a little and try again.
            if (status == 503 || status == 500) && attempt < 2 {
                attempt += 1
                try await Task.sleep(nanoseconds: UInt64(3_000_000_000 * attempt))
                continue
            }
            let msg = (root["error"] as? [String: Any])?["message"] as? String ?? HTTPURLResponse.localizedString(forStatusCode: status)
            throw Failure.api(status, msg)
        }
    }
}
