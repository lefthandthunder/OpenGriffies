import Foundation

/// Providers supported by away messages. "auto" picks one from the key shape.
enum AwayProvider: String, CaseIterable, Identifiable {
    case auto
    case mistral
    case openai
    case anthropic
    case google
    case groq
    case openrouter
    case deepseek
    case together
    case custom

    var id: String { rawValue }

    var label: String {
        switch self {
        case .auto: return "Auto (detect from key)"
        case .mistral: return "Mistral"
        case .openai: return "OpenAI"
        case .anthropic: return "Anthropic"
        case .google: return "Google Gemini"
        case .groq: return "Groq"
        case .openrouter: return "OpenRouter"
        case .deepseek: return "DeepSeek"
        case .together: return "Together"
        case .custom: return "Custom (OpenAI-compatible)"
        }
    }

    var defaultModel: String {
        switch self {
        case .auto, .mistral: return "mistral-small-latest"
        case .openai: return "gpt-4o-mini"
        case .anthropic: return "claude-3-5-haiku-latest"
        case .google: return "gemini-2.5-flash"
        case .groq: return "llama-3.3-70b-versatile"
        case .openrouter: return "openrouter/auto"
        case .deepseek: return "deepseek-chat"
        case .together: return "meta-llama/Meta-Llama-3.1-8B-Instruct-Turbo"
        case .custom: return ""
        }
    }

    /// Base URL for OpenAI-compatible providers.
    var baseURL: String {
        switch self {
        case .auto, .mistral: return "https://api.mistral.ai/v1"
        case .openai: return "https://api.openai.com/v1"
        case .groq: return "https://api.groq.com/openai/v1"
        case .openrouter: return "https://openrouter.ai/api/v1"
        case .deepseek: return "https://api.deepseek.com/v1"
        case .together: return "https://api.together.xyz/v1"
        case .anthropic, .google, .custom: return ""
        }
    }
}

struct AwaySettings {
    let key: String
    let provider: AwayProvider
    let model: String
    let customBase: String
    let prompt: String
}

struct AwayTurn {
    let role: String   // "user" for them, "assistant" for you
    let content: String
}

/// Text generation for away messages. There is no built-in prompt: the custom
/// prompt is sent only when the user writes one, plus the chat messages.
enum AwayAI {
    static func detect(_ key: String) -> AwayProvider {
        let k = key.trimmingCharacters(in: .whitespacesAndNewlines)
        if k.hasPrefix("sk-ant-") { return .anthropic }
        if k.hasPrefix("AIza") { return .google }
        if k.hasPrefix("gsk_") { return .groq }
        if k.hasPrefix("sk-or-") { return .openrouter }
        if k.hasPrefix("sk-") { return .openai }
        return .mistral
    }

    static func resolve(_ provider: AwayProvider, key: String) -> AwayProvider {
        provider == .auto ? detect(key) : provider
    }

    /// Chat history as model turns, oldest first, ending with the incoming message.
    static func turns(from messages: [Message], limit: Int = 16) -> [AwayTurn] {
        var out: [AwayTurn] = []
        for m in messages.suffix(limit) {
            let text = (m.text ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            let content = text.isEmpty ? (m.image.isEmpty ? "" : "[sent a photo]") : text
            guard !content.isEmpty else { continue }
            let role = m.mine ? "assistant" : "user"
            if let last = out.last, last.role == role {
                out[out.count - 1] = AwayTurn(role: role, content: last.content + "\n" + content)
            } else {
                out.append(AwayTurn(role: role, content: content))
            }
        }
        while let first = out.first, first.role != "user" { out.removeFirst() }
        return out
    }

    static func reply(to turns: [AwayTurn], settings: AwaySettings, maxTokens: Int = 256) async throws -> String {
        guard !turns.isEmpty else {
            throw ApiError(status: 400, message: "Nothing to reply to.")
        }
        let provider = resolve(settings.provider, key: settings.key)
        switch provider {
        case .anthropic:
            return try await anthropic(turns, settings: settings, provider: provider, maxTokens: maxTokens)
        case .google:
            return try await gemini(turns, settings: settings, provider: provider, maxTokens: maxTokens)
        default:
            return try await openAICompat(turns, settings: settings, provider: provider, maxTokens: maxTokens)
        }
    }

    private static func openAICompat(_ turns: [AwayTurn], settings: AwaySettings, provider: AwayProvider, maxTokens: Int) async throws -> String {
        let model = settings.model.isEmpty ? provider.defaultModel : settings.model
        guard !model.isEmpty else {
            throw ApiError(status: 400, message: "Enter a model name for the custom provider.")
        }
        var base: String
        if provider == .custom {
            base = settings.customBase.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !base.isEmpty else {
                throw ApiError(status: 400, message: "Enter the API base URL for the custom provider.")
            }
            let lower = base.lowercased()
            guard lower.hasPrefix("https://") || lower.hasPrefix("http://127.0.0.1") || lower.hasPrefix("http://localhost") else {
                throw ApiError(status: 400, message: "The custom base URL must start with https:// (or a local http:// server).")
            }
        } else {
            base = provider.baseURL
        }
        while base.hasSuffix("/") { base.removeLast() }
        guard let url = URL(string: base + "/chat/completions") else {
            throw ApiError(status: 400, message: "The API base URL is not valid.")
        }
        var messages: [[String: String]] = []
        if !settings.prompt.isEmpty {
            messages.append(["role": "system", "content": settings.prompt])
        }
        for turn in turns {
            messages.append(["role": turn.role == "assistant" ? "assistant" : "user", "content": turn.content])
        }
        let payload: [String: Any] = [
            "model": model,
            "messages": messages,
            "max_tokens": maxTokens,
            "temperature": 0.75,
        ]
        let json = try await post(url, headers: [("Authorization", "Bearer " + settings.key)], payload: payload, service: provider.label)
        guard let choices = json["choices"] as? [[String: Any]],
              let message = choices.first?["message"] as? [String: Any],
              let content = message["content"] as? String else {
            throw ApiError(status: 502, message: "\(provider.label) returned an unexpected response.")
        }
        return try clean(content)
    }

    private static func anthropic(_ turns: [AwayTurn], settings: AwaySettings, provider: AwayProvider, maxTokens: Int) async throws -> String {
        let model = settings.model.isEmpty ? provider.defaultModel : settings.model
        guard let url = URL(string: "https://api.anthropic.com/v1/messages") else {
            throw ApiError(status: 400, message: "Bad request.")
        }
        var payload: [String: Any] = [
            "model": model,
            "max_tokens": maxTokens,
            "temperature": 0.75,
            "messages": turns.map { ["role": $0.role == "assistant" ? "assistant" : "user", "content": $0.content] },
        ]
        if !settings.prompt.isEmpty { payload["system"] = settings.prompt }
        let json = try await post(
            url,
            headers: [("x-api-key", settings.key), ("anthropic-version", "2023-06-01")],
            payload: payload,
            service: provider.label
        )
        guard let blocks = json["content"] as? [[String: Any]] else {
            throw ApiError(status: 502, message: "\(provider.label) returned an unexpected response.")
        }
        let text = blocks.compactMap { block -> String? in
            block["type"] as? String == "text" ? block["text"] as? String : nil
        }.joined()
        return try clean(text)
    }

    private static func gemini(_ turns: [AwayTurn], settings: AwaySettings, provider: AwayProvider, maxTokens: Int) async throws -> String {
        let model = settings.model.isEmpty ? provider.defaultModel : settings.model
        let encoded = model.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? model
        guard let url = URL(string: "https://generativelanguage.googleapis.com/v1beta/models/\(encoded):generateContent") else {
            throw ApiError(status: 400, message: "Bad request.")
        }
        var payload: [String: Any] = [
            "contents": turns.map {
                ["role": $0.role == "assistant" ? "model" : "user", "parts": [["text": $0.content]]]
            },
            "generationConfig": ["maxOutputTokens": maxTokens, "temperature": 0.75],
        ]
        if !settings.prompt.isEmpty {
            payload["systemInstruction"] = ["parts": [["text": settings.prompt]]]
        }
        let json = try await post(url, headers: [("x-goog-api-key", settings.key)], payload: payload, service: provider.label)
        guard let candidates = json["candidates"] as? [[String: Any]],
              let content = candidates.first?["content"] as? [String: Any],
              let parts = content["parts"] as? [[String: Any]] else {
            throw ApiError(status: 502, message: "\(provider.label) returned an unexpected response.")
        }
        let text = parts.compactMap { $0["text"] as? String }.joined()
        return try clean(text)
    }

    private static func post(
        _ url: URL,
        headers: [(String, String)],
        payload: [String: Any],
        service: String
    ) async throws -> [String: Any] {
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.timeoutInterval = 45
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        request.setValue("opengriffies/1.0", forHTTPHeaderField: "User-Agent")
        for (name, value) in headers {
            request.setValue(value, forHTTPHeaderField: name)
        }
        do {
            request.httpBody = try JSONSerialization.data(withJSONObject: payload)
        } catch {
            throw ApiError(status: 400, message: "Could not build the request.")
        }
        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await URLSession.shared.data(for: request)
        } catch {
            throw ApiError(status: 502, message: "Could not reach \(service): \(error.localizedDescription)")
        }
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        let json = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] ?? [:]
        if status == 200 || status == 201 {
            return json
        }
        let detail = apiMessage(json)
        if status == 401 || status == 403 {
            throw ApiError(status: status, message: "\(service) refused the API key. Check the key in Away messages. \(detail)")
        }
        if !detail.isEmpty {
            throw ApiError(status: status == 0 ? 502 : status, message: "\(service): \(detail)")
        }
        throw ApiError(status: status == 0 ? 502 : status, message: "\(service) returned an error (HTTP \(status)).")
    }

    private static func apiMessage(_ json: [String: Any]) -> String {
        if let err = json["error"] as? [String: Any], let message = err["message"] as? String, !message.isEmpty {
            return String(message.prefix(200))
        }
        if let err = json["error"] as? String, !err.isEmpty {
            return String(err.prefix(200))
        }
        for key in ["message", "detail", "msg"] {
            if let message = json[key] as? String, !message.isEmpty {
                return String(message.prefix(200))
            }
        }
        return ""
    }

    private static func clean(_ raw: String) throws -> String {
        var reply = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        for prefix in ["assistant:", "assistant -", "user:", "ai:"] {
            if reply.lowercased().hasPrefix(prefix) {
                reply = String(reply.dropFirst(prefix.count)).trimmingCharacters(in: .whitespacesAndNewlines)
            }
        }
        guard !reply.isEmpty else {
            throw ApiError(status: 502, message: "The AI returned an empty reply.")
        }
        return String(reply.prefix(2000))
    }
}
