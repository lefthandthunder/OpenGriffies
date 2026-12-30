import Foundation

enum Source: String, Codable, CaseIterable, Identifiable {
    case sniffies
    case grindr

    var id: String { rawValue }
    var label: String { self == .sniffies ? "Sniffies" : "Grindr" }
}

struct ApiError: LocalizedError, Equatable {
    let status: Int
    let message: String

    var errorDescription: String? { message }

    static func signIn(_ source: Source) -> ApiError {
        ApiError(status: 401, message: "Sign in to \(source.label).")
    }
}

/// One person in Grindr's Recent Views list. Locked rows are the ones Grindr blurs for the plan.
struct ProfileViewer: Identifiable, Hashable {
    let id: String
    let name: String
    let age: Int?
    let photo: [URL]
    let online: Bool
    let locked: Bool
    let viewedCount: Int?
    let distanceMiles: Double?
    /// Grindr photo hash, used to match this viewer to a profile already in the grid.
    var photoHash: String? = nil
    /// True when the details came from a grid profile with the same photo.
    var matched: Bool = false
}

struct GrindrViews {
    let total: Int
    let unlocked: [ProfileViewer]
    let locked: [ProfileViewer]
}

/// One person on the grid.
struct Card: Identifiable, Hashable {
    let id: String              // Sniffies: 24-hex user id. Grindr: "g:<profileId>".
    let source: Source
    var name: String
    var age: Int?
    var distanceMiles: Double?
    var online: Bool
    var photo: [URL]            // Candidate URLs for one image, best first.
    var blurb: String
    var conversationId: String?
    var unread: Int
    var traits = Traits()
    /// Grindr already applied these filter keys server-side, so a missing value still counts.
    var serverFiltered: Set<FilterKey> = []
    /// Sniffies account slot that fetched this profile ("s1"..."s7" or "anon").
    var accountKey: String = ""
    /// Grindr Right Now state: "HOSTING", "NOT_HOSTING" or "NOT_ACTIVE".
    var rightNow: String? = nil
}

/// Body, position and tribe as the desktop app's shared slugs, so one filter fits both networks.
struct Traits: Hashable {
    var heightCm: Int?
    var weightKg: Double?
    var body: String?
    var position: String?
    var tribes: [String] = []
}

enum FilterKey: String, Codable, Hashable {
    case age, height, weight, bodies, positions, tribes
}

enum Choices {
    static let bodies: [(id: Int, slug: String, label: String)] = [
        (5, "slim", "Slim"), (2, "average", "Average"), (1, "toned", "Toned"),
        (4, "muscular", "Muscular"), (6, "stocky", "Stocky"), (3, "large", "Large"),
    ]
    static let positions: [(id: Int, slug: String, label: String)] = [
        (1, "top", "Top"), (5, "vers-top", "Vers top"), (3, "versatile", "Versatile"),
        (4, "vers-bottom", "Vers bottom"), (2, "bottom", "Bottom"), (6, "side", "Side"),
    ]
    static let tribes: [(id: Int, slug: String, label: String)] = [
        (1, "bear", "Bear"), (2, "clean-cut", "Clean-cut"), (3, "daddy", "Daddy"), (4, "discreet", "Discreet"),
        (5, "geek", "Geek"), (6, "jock", "Jock"), (7, "leather", "Leather"), (8, "otter", "Otter"),
        (9, "poz", "Poz"), (10, "rugged", "Rugged"), (11, "trans", "Trans"), (12, "twink", "Twink"), (13, "sober", "Sober"),
    ]

    static func slug(_ table: [(id: Int, slug: String, label: String)], id: Int) -> String? {
        table.first { $0.id == id }?.slug
    }

    static func ids(_ table: [(id: Int, slug: String, label: String)], slugs: Set<String>) -> [Int] {
        table.filter { slugs.contains($0.slug) }.map(\.id).sorted()
    }

    static func label(_ table: [(id: Int, slug: String, label: String)], slug: String) -> String {
        table.first { $0.slug == slug }?.label ?? slug
    }
}

/// The grid's filters. Saved between launches.
struct GridFilters: Codable, Equatable {
    static let ageLo = 18
    static let ageHi = 99

    var photoOnly = false
    var onlineOnly = false
    var source: Source?
    var ageMin = ageLo
    var ageMax = ageHi
    var maxMiles: Double?
    var heightMinCm: Int?
    var heightMaxCm: Int?
    var weightMinKg: Double?
    var weightMaxKg: Double?
    var bodies: Set<String> = []
    var positions: Set<String> = []
    var tribes: Set<String> = []

    var ageActive: Bool { ageMin > Self.ageLo || ageMax < Self.ageHi }
    var isActive: Bool { self != GridFilters() }

    /// Number of filters in use, for the toolbar badge.
    var count: Int {
        [photoOnly, onlineOnly, source != nil, ageActive, maxMiles != nil,
         heightMinCm != nil || heightMaxCm != nil, weightMinKg != nil || weightMaxKg != nil,
         !bodies.isEmpty, !positions.isEmpty, !tribes.isEmpty].filter { $0 }.count
    }

    /// The part Grindr's grid request can apply. Changing these means fetching Grindr again.
    var grindrKey: String {
        [photoOnly ? "p" : "", onlineOnly ? "o" : "", "\(ageMin)-\(ageMax)",
         "\(heightMinCm ?? 0)-\(heightMaxCm ?? 0)", "\(weightMinKg ?? 0)-\(weightMaxKg ?? 0)",
         bodies.sorted().joined(separator: ","), positions.sorted().joined(separator: ","),
         tribes.sorted().joined(separator: ",")].joined(separator: "|")
    }

    func matches(_ card: Card) -> Bool {
        if let source, card.source != source { return false }
        if photoOnly && card.photo.isEmpty { return false }
        if onlineOnly && !card.online { return false }
        if let maxMiles, (card.distanceMiles ?? .infinity) > maxMiles { return false }
        let t = card.traits
        if ageActive && !inRange(card.age.map(Double.init), Double(ageMin), Double(ageMax), .age, card) { return false }
        if heightMinCm != nil || heightMaxCm != nil,
           !inRange(t.heightCm.map(Double.init), heightMinCm.map(Double.init), heightMaxCm.map(Double.init), .height, card) { return false }
        if weightMinKg != nil || weightMaxKg != nil,
           !inRange(t.weightKg, weightMinKg, weightMaxKg, .weight, card) { return false }
        if !anyOf(t.body.map { [$0] } ?? [], bodies, .bodies, card) { return false }
        if !anyOf(t.position.map { [$0] } ?? [], positions, .positions, card) { return false }
        if !anyOf(t.tribes, tribes, .tribes, card) { return false }
        return true
    }

    private func inRange(_ value: Double?, _ lo: Double?, _ hi: Double?, _ key: FilterKey, _ card: Card) -> Bool {
        guard let value else { return card.serverFiltered.contains(key) }
        if let lo, value < lo { return false }
        if let hi, value > hi { return false }
        return true
    }

    private func anyOf(_ have: [String], _ wanted: Set<String>, _ key: FilterKey, _ card: Card) -> Bool {
        guard !wanted.isEmpty else { return true }
        guard !have.isEmpty else { return card.serverFiltered.contains(key) }
        return have.contains(where: wanted.contains)
    }
}

struct StatRow: Hashable, Codable {
    let label: String
    let value: String
}

/// One profile saved in the Harem. Photos are local file names in the Harem folder,
/// so the profile still opens if the account is gone or blocked.
struct HaremProfile: Identifiable, Hashable, Codable {
    var id: String { "\(source.rawValue):\(userId)" }
    let userId: String
    let source: Source
    var name: String
    var age: Int?
    var distanceMiles: Double?
    var online: Bool
    var blurb: String
    var stats: [StatRow]
    var photos: [String]
    var savedAt: Date
}

/// One photo in the shared photo drawer (Sniffies saved chat photos and the
/// Grindr drawer). Tapping it sends it again without uploading a new copy.
struct DrawerPhoto: Identifiable, Hashable {
    let id: String
    let source: Source
    let urls: [URL]
    let sniffiesFile: String?
    let grindrMediaId: String?
    var sniffiesGeneration: UInt64? = nil
}

struct Profile: Identifiable {
    let id: String
    let source: Source
    var name: String
    var age: Int?
    var distanceMiles: Double?
    var online: Bool
    var photos: [[URL]]
    var blurb: String
    var stats: [StatRow]
    var conversationId: String?
    /// Neighborhood (and city, when known) from the profile's shared location.
    var neighborhood: String = ""
    /// Shared or approximate coordinates, when the network sends them.
    var latitude: Double? = nil
    var longitude: Double? = nil
    /// Grindr Right Now state: "HOSTING", "NOT_HOSTING" or "NOT_ACTIVE".
    var rightNow: String? = nil
}

/// Your own Grindr Right Now post. `postStatus` is ACTIVE, HIDDEN, EXPIRED and so on.
struct RightNowPost: Equatable {
    let id: Int64
    var text: String
    var hosting: Bool
    var postStatus: String
    var expiration: Date?
    var isActive: Bool { postStatus != "HIDDEN" && postStatus != "EXPIRED" }
}

/// What Grindr hands back after a Right Now photo upload.
struct RightNowMedia: Equatable {
    let mediaId: Int64
    let thumbnailUrl: String
}

/// One album another profile shared with you (POST /v3/pressie-albums/feed).
struct OwnedAlbum: Identifiable {
    let id: Int64
    let name: String
    let count: Int
    let shareable: Bool
    var title: String { name.isEmpty ? "Untitled album" : name }
}

enum AlbumShareExpiry: String, CaseIterable, Identifiable {
    case day = "ONE_DAY", hour = "ONE_HOUR", tenMinutes = "TEN_MINUTES", once = "ONCE", indefinite = "INDEFINITE"
    var id: Self { self }
    var label: String {
        switch self {
        case .day: "24 hours"
        case .hour: "1 hour"
        case .tenMinutes: "10 minutes"
        case .once: "View once"
        case .indefinite: "No expiration"
        }
    }
}


struct SharedAlbum: Identifiable, Hashable {
    let albumId: Int64
    let name: String
    let viewable: Bool
    let unseen: Bool
    let ownerId: Int64?
    let ownerName: String
    let ownerPhoto: URL?
    let cover: URL?
    let imageCount: Int
    let videoCount: Int
    let online: Bool
    var id: Int64 { albumId }
}

struct AlbumContent: Identifiable, Hashable {
    let contentId: Int64
    let contentType: String
    let url: URL
    let thumbUrl: URL
    let isVideo: Bool
    var id: Int64 { contentId }
}

/// An album ready to show. `locked` means these are only blurred paywall previews.
struct AlbumDetail: Identifiable {
    let albumId: Int64
    let name: String
    let profileId: Int64?
    let content: [AlbumContent]
    let locked: Bool
    var id: Int64 { albumId }
}

/// One Sniffies blocked pair: the blocked user id, plus the profile pulled with the anonymous burner.
struct BlockedPairProfile: Identifiable {
    let userId: String
    var profile: Profile?
    var error: String?
    /// Account that could still load this blocked profile ("anon" or "s1"..."s7").
    var accountKey: String? = nil
    var id: String { userId }
}

/// Where a profile is, for the map and Get directions screen.
struct ProfileSpot: Hashable {
    let name: String
    let neighborhood: String
    let distanceMiles: Double?
    let latitude: Double?
    let longitude: Double?
}

/// Reads a neighborhood label and coordinates from a profile's location block.
enum ProfileGeo {
    private static func clean(_ value: Any?) -> String {
        guard let text = value as? String else { return "" }
        return text.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// First non-empty neighborhood and city as "Neighborhood, City".
    static func label(hood: [Any?], city: [Any?], name: [Any?]) -> String {
        func first(_ list: [Any?]) -> String {
            for item in list {
                let text = clean(item)
                if !text.isEmpty { return String(text.prefix(80)) }
            }
            return ""
        }
        let h = first(hood)
        let c = first(city)
        if !h.isEmpty && !c.isEmpty {
            return h.caseInsensitiveCompare(c) == .orderedSame ? h : "\(h), \(c)"
        }
        if !h.isEmpty { return h }
        if !c.isEmpty { return c }
        return first(name)
    }

    /// Coordinates from [lng, lat], lat/lng keys, or a nested location block.
    static func point(_ info: JSONObject?) -> (lat: Double, lng: Double)? {
        guard let info else { return nil }
        func valid(_ lat: Double, _ lng: Double) -> (lat: Double, lng: Double)? {
            guard (-90...90).contains(lat), (-180...180).contains(lng), !(lat == 0 && lng == 0) else { return nil }
            return (lat, lng)
        }
        func read(_ block: JSONObject) -> (lat: Double, lng: Double)? {
            if let arr = block["coordinates"] as? [Any], arr.count >= 2,
               let lng = JSONValue.number(arr[0]), let lat = JSONValue.number(arr[1]),
               let point = valid(lat, lng) {
                return point
            }
            if let lat = JSONValue.number(block["lat"] ?? block["latitude"]),
               let lng = JSONValue.number(block["lng"] ?? block["longitude"]),
               let point = valid(lat, lng) {
                return point
            }
            return nil
        }
        if let point = read(info) { return point }
        for key in ["location", "geo", "point"] {
            if let point = info.obj(key).flatMap(read) { return point }
        }
        return nil
    }
}

/// One post in the Sniffies community chat.
struct CommunityPost: Identifiable, Hashable {
    let id: String
    let author: String
    let mine: Bool
    let body: String
    let image: [URL]
    let at: Date?
    let deleted: Bool
    let photo: [URL]
    let age: Int?
    let online: Bool
}

/// One Sniffies place near you.
struct Place: Identifiable, Hashable {
    let id: String
    let name: String
    let type: String
    let distanceMiles: Double?
    let photo: [URL]
    let visitors: Int
    let visits: Int
    let campus: Bool
    let darkroom: Bool
    var address: String = ""
    var latitude: Double? = nil
    var longitude: Double? = nil

    var directionsURL: URL? {
        Directions.url(name: name, address: address, latitude: latitude, longitude: longitude)
    }
}

/// A Sniffies place with its Place Wall chat and the people checked in.
struct PlaceDetail: Hashable {
    let id: String
    let name: String
    let type: String
    let photos: [[URL]]
    let address: String
    let description: String
    let summary: String
    let campus: Bool
    let darkroom: Bool
    let visitors: Int
    let visits: Int
    let latitude: Double?
    let longitude: Double?
    let people: [PlacePerson]
    let messages: [CommunityPost]

    var directionsURL: URL? {
        Directions.url(name: name, address: address, latitude: latitude, longitude: longitude)
    }
}

struct PlacePerson: Identifiable, Hashable {
    let id: String
    let photo: [URL]
    let age: Int?
    let online: Bool
}

/// Apple Maps links. dirflg=r opens transit directions.
enum Directions {
    static func url(name: String, address: String, latitude: Double?, longitude: Double?, mode: String = "r") -> URL? {
        var items: [URLQueryItem] = []
        if let latitude, let longitude {
            items.append(URLQueryItem(name: "daddr", value: String(format: "%.6f,%.6f", latitude, longitude)))
        } else if !address.isEmpty {
            items.append(URLQueryItem(name: "daddr", value: address))
        } else {
            items.append(URLQueryItem(name: "q", value: name))
        }
        items.append(URLQueryItem(name: "dirflg", value: mode))
        var comps = URLComponents()
        comps.scheme = "https"
        comps.host = "maps.apple.com"
        comps.queryItems = items
        return comps.url
    }
}

enum PlaceSort: String, CaseIterable, Identifiable {
    case popular
    case closest

    var id: String { rawValue }
    var label: String { self == .popular ? "Most popular" : "Closest" }
}

struct Conversation: Identifiable, Hashable {
    var id: String { conversationId }
    let conversationId: String
    let userId: String
    let source: Source
    var name: String
    var age: Int?
    var photo: [URL]
    var online: Bool
    var unread: Int
    var preview: String
    var lastAt: Date?
    var mine: Bool
    /// Account slot that owns this conversation ("s1"..."s7", "anon" or "grindr").
    var accountKey: String = ""
}

struct Message: Identifiable, Hashable {
    let id: String
    var text: String?
    var image: [URL]
    var mine: Bool
    var at: Date?
    /// Opt in only when the server identifies a regular, non-expiring photo.
    var canAppearInPhotoGallery = false
}

/// Where a chat screen points. A new chat has no conversation id yet.
struct ChatTarget: Hashable {
    var conversationId: String?
    let userId: String
    let source: Source
    var title: String
    var photo: [URL]
    var sniffiesGeneration: UInt64? = nil
    /// Sniffies account slot that sends and reads this chat ("s1"..."s7" or "anon").
    var accountKey: String? = nil
}

struct Thread {
    var messages: [Message]
    var theirReadId: String?
}

enum Units {
    static func miles(_ value: Double?) -> String? {
        guard let value else { return nil }
        if value < 0.1 { return "< 0.1 mi" }
        return String(format: value < 10 ? "%.1f mi" : "%.0f mi", value)
    }

    static func height(cm: Double) -> String {
        let inches = Int((cm / 2.54).rounded())
        return "\(inches / 12)′\(inches % 12)″"
    }

    static func weight(kg: Double) -> String {
        "\(Int((kg * 2.20462).rounded())) lb"
    }
}
