import Foundation

/// Port of server.py's _sniffies_traits / _grindr_traits: both networks' body,
/// position and tribe values mapped onto one set of slugs.
enum TraitParsing {
    private static let bodyAlias: [String: String] = [
        "slim": "slim", "skinny": "slim", "thin": "slim",
        "toned": "toned", "athletic": "toned", "fit": "toned",
        "average": "average",
        "muscular": "muscular", "muscle": "muscular",
        "stocky": "stocky",
        "large": "large",
    ]
    private static let positionAlias: [String: String] = [
        "top": "top", "bottom": "bottom", "side": "side",
        "vers": "versatile", "versatile": "versatile",
        "vers top": "vers-top", "vers-top": "vers-top", "versatile top": "vers-top",
        "vers bottom": "vers-bottom", "vers-bottom": "vers-bottom", "versatile bottom": "vers-bottom",
    ]
    private static let tribeAlias: [String: String] = {
        var map = Dictionary(uniqueKeysWithValues: Choices.tribes.map { ($0.slug, $0.slug) })
        map["clean cut"] = "clean-cut"
        return map
    }()

    private static func normalize(_ text: String) -> String {
        text.lowercased()
            .replacingOccurrences(of: "_", with: " ")
            .split(whereSeparator: \.isWhitespace)
            .joined(separator: " ")
    }

    private static func choice(_ value: Any?, _ aliases: [String: String]) -> String? {
        let raw: String
        if let text = value as? String { raw = text }
        else if let n = JSONValue.number(value) { raw = String(n) }
        else { return nil }
        let text = normalize(raw.replacingOccurrences(of: "-", with: " "))
        return aliases[text] ?? aliases[text.replacingOccurrences(of: " ", with: "-")]
    }

    private static func labels(_ value: Any?) -> [String] {
        let list: [Any] = (value as? String).map { [$0] } ?? (value as? [Any] ?? [])
        var out: [String] = []
        for item in list {
            guard let text = item as? String else { continue }
            let clean = normalize(text)
            if !clean.isEmpty, !out.contains(clean) { out.append(clean) }
        }
        return out
    }

    /// Kilograms from kg or grams; nil when out of a human range.
    static func weightKg(_ value: Any?) -> Double? {
        guard var n = JSONValue.bounded(value, 40, 400_000) else { return nil }
        if n > 400 { n /= 1000 }
        return (40...320).contains(n) ? (n * 10).rounded() / 10 : nil
    }

    static func sniffies(_ person: JSONObject) -> Traits {
        let extended = person.obj("profile")?.obj("extended") ?? [:]
        let stats = extended.obj("stats") ?? [:]
        let sexuality = extended.obj("sexuality") ?? [:]
        let identity = extended.obj("identity") ?? [:]
        let scene = extended.obj("scene") ?? [:]
        var tags: [String] = []
        var sources = labels(identity["ethnicity"]) + labels(identity["gender"])
        for key in ["hosting", "public", "attraction", "fetishes", "kinks", "action", "interaction"] {
            sources += labels(scene[key])
        }
        sources += labels(sexuality["expression"])
        for label in sources {
            if let tribe = tribeAlias[label] ?? tribeAlias[label.replacingOccurrences(of: " ", with: "-")], !tags.contains(tribe) {
                tags.append(tribe)
            }
        }
        return Traits(
            heightCm: JSONValue.bounded(stats["heightInCm"], 120, 230).map { Int($0.rounded()) },
            weightKg: weightKg(stats["weightInKg"]),
            body: choice(stats["body"], bodyAlias),
            position: choice(sexuality["attitude"] ?? sexuality["position"], positionAlias),
            tribes: tags
        )
    }

    private static func slugs(_ value: Any?, _ table: [(id: Int, slug: String, label: String)]) -> [String] {
        let list: [Any] = (value as? [Any]) ?? (value.map { [$0] } ?? [])
        var out: [String] = []
        for item in list {
            if let n = JSONValue.number(item), let slug = Choices.slug(table, id: Int(n)), !out.contains(slug) {
                out.append(slug)
            }
        }
        return out
    }

    static func grindr(_ person: JSONObject) -> Traits {
        let height = JSONValue.bounded(person["heightCm"] ?? person["height"], 120, 230)
        let tribes = person["tribes"] as? [Any] ?? person["grindrTribes"]
        return Traits(
            heightCm: height.map { Int($0.rounded()) },
            weightKg: weightKg(person["weightGrams"] ?? person["weight"]),
            body: slugs(person["bodyType"], Choices.bodies).first,
            position: slugs(person["sexualPosition"], Choices.positions).first,
            tribes: slugs(tribes, Choices.tribes)
        )
    }
}
