import Foundation

struct HTTPResult {
    let status: Int
    let data: Data
    let headers: [String: String]
    let url: URL

    func header(_ name: String) -> String? {
        headers.first { $0.key.caseInsensitiveCompare(name) == .orderedSame }?.value
    }

    /// Cloudflare answers with an HTML page instead of JSON when it refuses a request.
    var looksBlocked: Bool {
        let sample = String(decoding: data.prefix(600), as: UTF8.self)
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased()
        return sample.hasPrefix("<") || sample.contains("cloudflare")
    }

    /// Cookies set by this response, by name.
    var cookies: [String: String] {
        var jar: [String: String] = [:]
        for cookie in HTTPCookie.cookies(withResponseHeaderFields: headers, for: url) {
            jar[cookie.name] = cookie.value
        }
        return jar
    }
}

/// Sniffies and Grindr both expect redirects to be returned, not followed.
private final class NoRedirects: NSObject, URLSessionTaskDelegate {
    func urlSession(
        _ session: URLSession,
        task: URLSessionTask,
        willPerformHTTPRedirection response: HTTPURLResponse,
        newRequest request: URLRequest,
        completionHandler: @escaping (URLRequest?) -> Void
    ) {
        completionHandler(nil)
    }
}

enum HTTP {
    private static let delegate = NoRedirects()

    /// No shared cookie storage: each client keeps its own session cookies.
    static let session: URLSession = {
        let config = URLSessionConfiguration.ephemeral
        config.httpShouldSetCookies = false
        config.httpCookieAcceptPolicy = .never
        config.httpCookieStorage = nil
        config.urlCache = nil
        config.requestCachePolicy = .reloadIgnoringLocalCacheData
        config.timeoutIntervalForRequest = 25
        return URLSession(configuration: config, delegate: delegate, delegateQueue: nil)
    }()

    /// Uploads get their own session: a longer timeout for big photos and no
    /// shared state with the API calls.
    static let uploadSession: URLSession = {
        let config = URLSessionConfiguration.ephemeral
        config.httpShouldSetCookies = false
        config.httpCookieAcceptPolicy = .never
        config.httpCookieStorage = nil
        config.urlCache = nil
        config.requestCachePolicy = .reloadIgnoringLocalCacheData
        config.timeoutIntervalForRequest = 90
        config.timeoutIntervalForResource = 180
        return URLSession(configuration: config, delegate: delegate, delegateQueue: nil)
    }()

    static func send(
        _ method: String,
        _ url: URL,
        headers: [(String, String)],
        body: Data? = nil,
        service: String
    ) async throws -> HTTPResult {
        try await send(method, url, headers: headers, body: body, service: service, using: session)
    }

    /// Send a photo upload body. Uses the longer-timeout upload session.
    static func upload(
        _ method: String,
        _ url: URL,
        headers: [(String, String)],
        body: Data,
        service: String
    ) async throws -> HTTPResult {
        try await send(method, url, headers: headers, body: body, service: service, using: uploadSession)
    }

    private static func send(
        _ method: String,
        _ url: URL,
        headers: [(String, String)],
        body: Data?,
        service: String,
        using session: URLSession
    ) async throws -> HTTPResult {
        var request = URLRequest(url: url)
        request.httpMethod = method
        for (name, value) in headers {
            request.setValue(value, forHTTPHeaderField: name)
        }
        request.httpBody = body
        do {
            let (data, response) = try await session.data(for: request)
            guard let http = response as? HTTPURLResponse else {
                throw ApiError(status: 502, message: "Could not reach \(service).")
            }
            var flat: [String: String] = [:]
            for (key, value) in http.allHeaderFields {
                if let key = key as? String { flat[key] = "\(value)" }
            }
            return HTTPResult(status: http.statusCode, data: data, headers: flat, url: url)
        } catch let error as ApiError {
            throw error
        } catch {
            throw ApiError(status: 502, message: "Could not reach \(service).")
        }
    }

    static func url(_ base: String, _ path: String, query: [(String, String)] = []) throws -> URL {
        guard var parts = URLComponents(string: base + path) else {
            throw ApiError(status: 400, message: "Bad request.")
        }
        if !query.isEmpty {
            parts.queryItems = (parts.queryItems ?? []) + query.map { URLQueryItem(name: $0.0, value: $0.1) }
        }
        guard let url = parts.url else { throw ApiError(status: 400, message: "Bad request.") }
        return url
    }
}
