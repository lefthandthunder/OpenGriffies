import Foundation

/// Sniffies and Grindr answers are loosely shaped, so they are read the same
/// way the desktop server reads them: as dictionaries, checking each type.
typealias JSONObject = [String: Any]

enum JSON {
    static func object(_ data: Data) -> JSONObject? {
        (try? JSONSerialization.jsonObject(with: data)) as? JSONObject
    }

    static func encode(_ value: Any) -> Data? {
        guard JSONSerialization.isValidJSONObject(value) else { return nil }
        return try? JSONSerialization.data(withJSONObject: value)
    }
}

extension Dictionary where Key == String, Value == Any {
    func obj(_ key: String) -> JSONObject? { self[key] as? JSONObject }
    func arr(_ key: String) -> [Any] { self[key] as? [Any] ?? [] }
    func objs(_ key: String) -> [JSONObject] { arr(key).compactMap { $0 as? JSONObject } }

    func str(_ key: String) -> String? {
        guard let value = self[key] as? String else { return nil }
        return value
    }

    /// A number that is not a JSON boolean.
    func num(_ key: String) -> Double? { JSONValue.number(self[key]) }

    /// An id that may arrive as a number or a digit string.
    func digits(_ key: String) -> String? {
        if let number = self[key] as? NSNumber, !JSONValue.isBool(number) {
            return String(number.int64Value)
        }
        if let text = self[key] as? String, !text.isEmpty, text.allSatisfy(\.isASCIIDigit) {
            return text
        }
        return nil
    }
}

enum JSONValue {
    static func isBool(_ number: NSNumber) -> Bool {
        CFGetTypeID(number) == CFBooleanGetTypeID()
    }

    static func number(_ value: Any?) -> Double? {
        if let number = value as? NSNumber, !isBool(number) { return number.doubleValue }
        if let text = value as? String, let parsed = Double(text.trimmingCharacters(in: .whitespaces)) { return parsed }
        return nil
    }

    static func bounded(_ value: Any?, _ lo: Double, _ hi: Double) -> Double? {
        guard let n = number(value), n >= lo, n <= hi else { return nil }
        return n
    }

    static func age(_ value: Any?) -> Int? {
        guard let n = bounded(value, 18, 120) else { return nil }
        return Int(n)
    }
}

extension Character {
    var isASCIIDigit: Bool { isASCII && isNumber }
}

enum Dates {
    // ISO8601DateFormatter is thread-safe; both clients parse dates at once.
    nonisolated(unsafe) private static let iso: ISO8601DateFormatter = {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return f
    }()
    nonisolated(unsafe) private static let isoPlain: ISO8601DateFormatter = {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime]
        return f
    }()

    /// ISO text or an epoch in seconds or milliseconds, like the server's _epoch_ms.
    static func parse(_ value: Any?) -> Date? {
        if let number = value as? NSNumber {
            if JSONValue.isBool(number) { return nil }
            var n = number.doubleValue
            guard n > 0 else { return nil }
            if n < 10_000_000_000 { n *= 1000 }
            return Date(timeIntervalSince1970: n / 1000)
        }
        guard let text = (value as? String)?.trimmingCharacters(in: .whitespaces), !text.isEmpty else { return nil }
        if text.allSatisfy(\.isASCIIDigit), let n = Double(text) {
            return parse(NSNumber(value: n))
        }
        return iso.date(from: text) ?? isoPlain.date(from: text)
    }
}

enum IDs {
    /// A Sniffies object id: 24 lowercase hex characters.
    static func isSniffies(_ value: String?) -> Bool {
        guard let value, value.count == 24 else { return false }
        return value.allSatisfy { ("0"..."9").contains($0) || ("a"..."f").contains($0) }
    }

    /// A Grindr conversation id: "<profileId>:<profileId>".
    static func isGrindrConversation(_ value: String?) -> Bool {
        guard let value else { return false }
        let parts = value.split(separator: ":", omittingEmptySubsequences: false)
        return parts.count == 2 && parts.allSatisfy { !$0.isEmpty && $0.allSatisfy(\.isASCIIDigit) }
    }

    static func isGrindrHash(_ value: String?) -> Bool {
        guard let value, (6...128).contains(value.count) else { return false }
        return value.allSatisfy { $0.isASCII && ($0.isLetter || $0.isNumber || $0 == "_" || $0 == "-") }
    }

    /// A short file name such as a Sniffies photo path.
    static func isFileName(_ value: String?) -> Bool {
        guard let value, (1...96).contains(value.count) else { return false }
        return value.allSatisfy { $0.isASCII && ($0.isLetter || $0.isNumber || $0 == "." || $0 == "_" || $0 == "-") }
    }
}
