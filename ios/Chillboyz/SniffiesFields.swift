import Foundation

/// The editable Sniffies profile fields, ported from server.py's SNIFFIES_FIELDS.
struct SniffiesField: Identifiable {
    enum Kind {
        case number(min: Int, max: Int)
        case one([String])
        case many([String], max: Int?)
        case date
        case endowment(min: Int, max: Int)
    }

    let key: String          // "section.name" inside the extended profile.
    let label: String
    let section: String
    let kind: Kind

    var id: String { key }

    static let guyTypes = ["bear", "biker", "bro", "clean-cut", "corporate", "curious", "daddy", "discreet", "femme", "ftm", "gaymer", "geek", "goth", "guy-nextdoor", "jock", "leather", "masc", "mtf", "nudist", "otter", "poz", "punk", "pup", "rugged", "skater", "son", "sporty", "surfer", "swinger", "trans", "trendy", "trucker", "twink", "poz-undetectable"]

    static let all: [SniffiesField] = [
        .init(key: "stats.age", label: "Age", section: "Stats", kind: .number(min: 18, max: 99)),
        .init(key: "stats.heightInCm", label: "Height", section: "Stats", kind: .number(min: 120, max: 230)),
        .init(key: "stats.weightInKg", label: "Weight", section: "Stats", kind: .number(min: 35, max: 250)),
        .init(key: "stats.body", label: "Body", section: "Stats", kind: .one(["slim", "athletic", "muscular", "average", "stocky", "chubby", "large"])),
        .init(key: "stats.endowment", label: "Endowment", section: "Stats", kind: .endowment(min: 5, max: 35)),
        .init(key: "sexuality.gender", label: "Gender", section: "Sexuality", kind: .one(["man", "woman", "nonbinary"])),
        .init(key: "sexuality.spectrum", label: "Orientation", section: "Sexuality", kind: .one(["straight", "straight-curious", "bicurious", "bi", "gay"])),
        .init(key: "sexuality.attitude", label: "Position", section: "Sexuality", kind: .one(["side", "bottom-sub", "bottom", "bottom-power", "vers-bottom", "vers", "vers-top", "top-sub", "top", "top-dom"])),
        .init(key: "sexuality.expression", label: "I am", section: "Sexuality", kind: .many(guyTypes, max: 2)),
        .init(key: "scene.attraction", label: "Into", section: "Scene", kind: .many(guyTypes, max: 3)),
        .init(key: "scene.hosting", label: "Hosting", section: "Scene", kind: .many(["host", "travel"], max: nil)),
        .init(key: "scene.public", label: "Public places", section: "Scene", kind: .many(["arcade", "bar", "bathhouse", "beach", "car", "event", "gym", "outdoor", "park", "restroom", "sauna", "truckstop"], max: nil)),
        .init(key: "scene.action", label: "Action", section: "Scene", kind: .many(["ball-play", "cuddle", "fingering", "fisting", "frotting", "fucking", "jerk-off", "rimming", "massage", "makeout", "oral", "oral-giving", "oral-receiving", "oral-swallow"], max: 3)),
        .init(key: "scene.interaction", label: "Interaction", section: "Scene", kind: .many(["anonymous", "blindfolded", "bukkake", "cum-and-go", "dirty-talk", "door-open", "drop-pants", "edging", "eye-contact", "flip", "gloryhole", "gooning", "no-recip", "mild-to-wild", "mutual", "pump-and-dump", "rough", "understall", "vanilla", "watch-only", "worship"], max: 3)),
        .init(key: "scene.fetishes", label: "Fetishes", section: "Scene", kind: .many(["body-armpits", "body-ass", "body-body-hair", "body-bulges", "body-cocks-hard", "body-cocks-soft", "body-cocks-hung", "body-cum", "body-facial-hair", "body-feet", "body-hands", "body-happy-trail", "body-long-hair", "body-muscles", "body-musk", "body-nipples", "body-pecs", "body-piercings", "body-pubes-natural", "body-pubes-shaved", "body-pubes-trimmed", "body-scars", "body-spit", "body-tatoos", "clothing-baseball-caps", "clothing-boots", "clothing-denim", "clothing-leather", "clothing-lingerie", "clothing-masks", "clothing-onsies", "clothing-rubber", "clothing-sagging", "clothing-singlets", "clothing-sneakers", "clothing-socks", "clothing-spandex-lycra", "clothing-speedos", "clothing-sports-uniforms", "clothing-sports-gear", "clothing-suits", "clothing-uniforms", "clothing-underwear", "clothing-underwear-boxers", "clothing-underwear-boxer-briefs", "clothing-underwear-briefs", "clothing-underwear-jockstraps", "clothing-underwear-mesh", "clothing-underwear-nylons", "clothing-underwear-panties", "clothing-underwear-used", "clothing-underwear-tighty-whities"], max: 6)),
        .init(key: "scene.kinks", label: "Kinks", section: "Scene", kind: .many(["BDSM", "bondage", "chastity", "CMNM", "cum-play", "edging", "enimas", "exhibitionism", "facials", "ffm", "fisting", "freeballing", "fleshlights", "gags-tape", "gas-masks", "gloryholes", "groups", "humiliation", "mirror-play", "mmf", "pig-play", "porn", "sex-toys", "sex-dolls", "shaving", "sounding", "spanking", "voyeurism", "watersports", "wedgies", "whipping", "age-play", "classrooms", "costume-play", "cucking", "delivery-guy", "doctor-patient", "first-time", "furry", "handy-man", "public-locker-rooms", "public-nudity", "public-restrooms", "public-showers", "pup-play", "slave-master", "sleep-play", "slumber-party", "superhero"], max: 6)),
        .init(key: "health.hivStatus", label: "HIV status", section: "Health", kind: .one(["negative", "prep", "positive", "undetectable", "unknown", "private"])),
        .init(key: "health.hivTestedDate", label: "Last HIV test", section: "Health", kind: .date),
        .init(key: "health.stdTestedDate", label: "Last STI test", section: "Health", kind: .date),
        .init(key: "health.protection", label: "Protection", section: "Health", kind: .one(["bareback", "bareback-prep", "safe", "safer-only", "safe-or-bareback", "lets-talk"])),
        .init(key: "health.immunizations", label: "Vaccines and prevention", section: "Health", kind: .many(["covid-1", "monkeypox-1", "doxypep", "condoms"], max: nil)),
        .init(key: "health.drugAbuse", label: "Substances", section: "Health", kind: .many(["alcohol", "cannabis", "tobacco", "poppers", "pnp", "other", "discuss"], max: nil)),
        .init(key: "health.carrying", label: "Carrying", section: "Health", kind: .many(["condoms", "lube", "naloxone", "drug-test-strips", "discuss"], max: nil)),
    ]

    static let sections = ["Stats", "Sexuality", "Scene", "Health"]

    /// "vers-top" -> "Vers top", "body-happy-trail" -> "Body happy trail".
    static func optionLabel(_ value: String) -> String {
        switch value {
        case "prep": return "Negative, on PrEP"
        case "covid-1": return "COVID-19"
        case "monkeypox-1": return "Mpox"
        case "doxypep": return "DoxyPEP"
        case "pnp": return "PnP"
        case "ftm": return "FTM"
        case "mtf": return "MTF"
        case "ffm": return "FFM"
        case "mmf": return "MMF"
        case "lets-talk": return "Let's talk"
        default: break
        }
        if value == value.uppercased() { return value }   // BDSM, CMNM
        let words = value.replacingOccurrences(of: "-", with: " ")
        return words.prefix(1).uppercased() + words.dropFirst()
    }
}

/// One field's value, as the editor holds it.
enum FieldValue: Equatable {
    case number(Int?)
    case one(String?)
    case many([String])
    case date(Date?)
    case endowment(lengthCm: Int?, isCut: Bool?)

    var isSet: Bool {
        switch self {
        case .number(let n): return n != nil
        case .one(let s): return s != nil
        case .many(let list): return !list.isEmpty
        case .date(let d): return d != nil
        case .endowment(let length, _): return length != nil
        }
    }

    static func empty(_ kind: SniffiesField.Kind) -> FieldValue {
        switch kind {
        case .number: return .number(nil)
        case .one: return .one(nil)
        case .many: return .many([])
        case .date: return .date(nil)
        case .endowment: return .endowment(lengthCm: nil, isCut: nil)
        }
    }

    private static let dayFormat: DateFormatter = {
        let f = DateFormatter()
        f.calendar = Calendar(identifier: .gregorian)
        f.locale = Locale(identifier: "en_US_POSIX")
        f.timeZone = TimeZone(identifier: "UTC")
        f.dateFormat = "yyyy-MM-dd"
        return f
    }()

    /// Read a stored Sniffies value, keeping only what the field allows.
    static func read(_ raw: Any?, kind: SniffiesField.Kind) -> FieldValue {
        switch kind {
        case .number(let lo, let hi):
            return .number(JSONValue.bounded(raw, Double(lo), Double(hi)).map { Int($0.rounded()) })
        case .one(let options):
            return .one((raw as? String).flatMap { options.contains($0) ? $0 : nil })
        case .many(let options, _):
            let list = (raw as? [Any] ?? []).compactMap { $0 as? String }.filter(options.contains)
            return .many(Array(NSOrderedSet(array: list)) as? [String] ?? list)
        case .date:
            guard let text = raw as? String, text.count >= 10 else { return .date(nil) }
            return .date(dayFormat.date(from: String(text.prefix(10))))
        case .endowment(let lo, let hi):
            let block = raw as? JSONObject ?? [:]
            let length = JSONValue.bounded(block["lengthInCm"], Double(lo), Double(hi)).map { Int($0.rounded()) }
            return .endowment(lengthCm: length, isCut: block["isCut"] as? Bool)
        }
    }

    /// The JSON Sniffies stores, like server.py's _clean_sniffies_value.
    var json: Any {
        switch self {
        case .number(let n): return n.map { $0 as Any } ?? NSNull()
        case .one(let s): return s.map { $0 as Any } ?? NSNull()
        case .many(let list): return list
        case .date(let d): return d.map { FieldValue.dayFormat.string(from: $0) + "T00:00:00.000Z" } ?? NSNull()
        case .endowment(let length, let cut):
            guard let length else { return ["lengthInCm": NSNull(), "isCut": NSNull()] as JSONObject }
            return ["lengthInCm": length, "isCut": cut.map { $0 as Any } ?? NSNull()] as JSONObject
        }
    }

    /// Empty value of the same shape, for a field hidden from the public profile.
    var unsetJSON: Any {
        switch self {
        case .many: return [String]()
        case .endowment: return ["lengthInCm": NSNull(), "isCut": NSNull()] as JSONObject
        default: return NSNull()
        }
    }
}

struct OwnPhoto: Identifiable, Hashable {
    var id: String { path }
    let path: String
    let isPrimary: Bool
    let pending: Bool
    let urls: [URL]
}

/// Your own Sniffies profile, as the editor loads it.
struct SniffiesMyProfile {
    var userId: String
    var aboutMe: String
    var values: [String: FieldValue]
    /// Whether each set field shows on your public profile.
    var visible: [String: Bool]
    var photos: [OwnPhoto]
}
