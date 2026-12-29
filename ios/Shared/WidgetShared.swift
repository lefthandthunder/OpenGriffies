import Foundation

/// Shared between the app and the widget extension.
enum WidgetShared {
    static let appGroup = "group.website.ctrlaltorion.opengriffies"
    static let urlScheme = "opengriffies"

    /// AltStore and SideStore rename the App Group when they sign with a free
    /// Apple ID, and write the new name into ALTAppGroups in Info.plist.
    /// Some tools only put it in the provisioning profile. Find the real group.
    static let resolvedAppGroup: String = {
        let own = Bundle.main
        let app: Bundle? = own.bundleURL.pathExtension == "appex"
            ? Bundle(url: own.bundleURL.deletingLastPathComponent().deletingLastPathComponent())
            : nil

        var raw: [String] = []
        func add(_ list: [String]) {
            for item in list {
                let group = item.trimmingCharacters(in: .whitespacesAndNewlines)
                guard group.hasPrefix("group."), !raw.contains(group) else { continue }
                raw.append(group)
            }
        }
        // AltStore and SideStore rename the group and write the new names here.
        // The app bundle and the widget bundle can disagree, so read both.
        add(altGroups(in: own))
        if let app { add(altGroups(in: app)) }
        // Other installers grant the group through the provisioning profile only.
        add(profileGroups(in: own))
        if let app { add(profileGroups(in: app)) }
        add([appGroup])

        // A renamed group extends the canonical name. Try the canonical name
        // and its renamed forms first, then any other granted group.
        let preferred = raw.filter { $0 == appGroup || $0.hasPrefix(appGroup + ".") }
        let others = raw.filter { $0 != appGroup && !$0.hasPrefix(appGroup + ".") }
        let fileManager = FileManager.default
        for group in preferred + others
        where fileManager.containerURL(forSecurityApplicationGroupIdentifier: group) != nil {
            return group
        }
        // No shared container is granted. Each process still gets a store,
        // but the widget cannot see the app data.
        return appGroup
    }()

    private static func altGroups(in bundle: Bundle) -> [String] {
        (bundle.object(forInfoDictionaryKey: "ALTAppGroups") as? [String]) ?? []
    }

    private static func profileGroups(in bundle: Bundle) -> [String] {
        guard let url = bundle.url(forResource: "embedded", withExtension: "mobileprovision"),
              let data = try? Data(contentsOf: url),
              let start = data.range(of: Data("<?xml".utf8)),
              let end = data.range(of: Data("</plist>".utf8), options: .backwards),
              start.lowerBound < end.upperBound else { return [] }
        let plist = data[start.lowerBound..<end.upperBound]
        guard let dict = try? PropertyListSerialization.propertyList(from: plist, options: [], format: nil) as? [String: Any],
              let entitlements = dict["Entitlements"] as? [String: Any],
              let groups = entitlements["com.apple.security.application-groups"] as? [String] else { return [] }
        return groups
    }
}

/// One chat row shown in a widget.
struct WidgetChat: Codable, Hashable, Identifiable {
    var id: String
    var userId: String
    var source: String
    var name: String
    var age: Int?
    var avatarFile: String?
    var unread: Int
    var preview: String
    var lastAt: Date?
    var mine: Bool
    var online: Bool

    var title: String {
        var parts: [String] = []
        if !name.isEmpty { parts.append(name) }
        if let age { parts.append("\(age)") }
        if parts.isEmpty { return source == "grindr" ? "Grindr" : "Sniffies" }
        return parts.joined(separator: ", ")
    }

    var deepLink: URL? {
        WidgetDeepLink.chatURL(source: source, conversationId: id, userId: userId, name: title)
    }
}

/// The small copy of the app state that the widgets read.
struct WidgetSnapshot: Codable {
    var updatedAt: Date = Date()
    var signedIn: Bool = false
    var conversations: [WidgetChat] = []
    var totalUnread: Int = 0

    var messagerCount: Int = 0
    var totalIncoming: Int = 0
    var averageHeightCm: Double?
    var topChatName: String = ""
    var topChatCount: Int = 0
    var aiLines: [String] = []
    var statsUpdatedAt: Date?
    var totalChats: Int = 0
    var totalMessages: Int = 0
    var averageAge: Double?
    var youngestAge: Int?
    var oldestAge: Int?
    var grindrIncoming: Int = 0
    var sniffiesIncoming: Int = 0
    var topSharePercent: Int = 0
    var tallestCm: Int?
    var shortestCm: Int?
    var unreadChats: Int = 0
    var breakdownLines: [WidgetStatLine] = []

    var locationMode: String = "home"
    var liveLat: Double?
    var liveLng: Double?
    var locationUpdatedAt: Date?
    var locationStatus: String = ""
    var refreshStatus: String = ""
    var lastRequestId: String = ""
}

/// A ready-made stat line for the recap widget.
struct WidgetStatLine: Codable, Hashable {
    var value: String
    var label: String
}

/// Per-person stats kept by the app. Filled in one time, then updated by counting only new chats.
struct MessagerStat: Codable {
    var name: String
    var age: Int?
    var heightCm: Int?
    var source: String
    var incoming: Int = 0
    var lastStamp: String?
    var profileCheckedAt: Date?
    var ethnicity: String? = nil
    var isCut: Bool? = nil
    var body: String? = nil
    var position: String? = nil
    var tribes: [String] = []
    var hiv: String? = nil
}

/// Per-chat stats. A chat is read only when its last message changes.
struct ChatStat: Codable {
    var stamp: String
    var incoming: Int
    var total: Int
}

struct StatsCache: Codable {
    var messagers: [String: MessagerStat] = [:]
    var chats: [String: ChatStat] = [:]
    var aiLines: [String] = []
    var aiGeneratedAt: Date?
    var aiVersion: Int = 0
    var dataVersion: Int = 0
    var updatedAt: Date?
}

struct WidgetRequest: Codable {
    var id: String
    var kind: String   // "refresh" or "location"
    var at: Date
}

// MARK: Widget style choices

/// Five neon-on-black looks for the widgets. Used by the app setting and by each widget's edit sheet.
enum WidgetThemeChoice: String, CaseIterable, Identifiable {
    case cyan
    case pink
    case violet
    case lime
    case orange

    var id: String { rawValue }

    var label: String {
        switch self {
        case .cyan: return "Neon Cyan"
        case .pink: return "Neon Pink"
        case .violet: return "Neon Violet"
        case .lime: return "Neon Lime"
        case .orange: return "Neon Orange"
        }
    }

    var detail: String {
        switch self {
        case .cyan: return "Black with electric cyan neon light."
        case .pink: return "Black with hot pink neon light."
        case .violet: return "Black with violet neon light."
        case .lime: return "Black with lime green neon light."
        case .orange: return "Black with orange neon light."
        }
    }
}

/// Four ways to tell Grindr and Sniffies apart in a chat row.
enum SourceStyleChoice: String, CaseIterable, Identifiable {
    case pill
    case stripe
    case monogram
    case tinted

    var id: String { rawValue }

    var label: String {
        switch self {
        case .pill: return "Name tag"
        case .stripe: return "Side stripe"
        case .monogram: return "Letter badge"
        case .tinted: return "Tinted row"
        }
    }

    var detail: String {
        switch self {
        case .pill: return "A small blue or orange tag with the network name."
        case .stripe: return "A blue or orange bar on the left edge."
        case .monogram: return "A round S or G badge next to the name."
        case .tinted: return "The whole row takes the network colour."
        }
    }
}

/// Four looks for the online marker.
enum OnlineStyleChoice: String, CaseIterable, Identifiable {
    case dot
    case ring
    case pill
    case signal

    var id: String { rawValue }

    var label: String {
        switch self {
        case .dot: return "Green dot"
        case .ring: return "Hollow ring"
        case .pill: return "Online pill"
        case .signal: return "Signal bars"
        }
    }

    var detail: String {
        switch self {
        case .dot: return "A small filled green dot."
        case .ring: return "A green circle outline."
        case .pill: return "A green capsule that says online."
        case .signal: return "Three green bars, like signal strength."
        }
    }
}

/// Keys in the shared App Group store, so the app and widgets read the same choice.
enum WidgetStyleKeys {
    static let theme = "widgetTheme"
    static let customColor = "widgetThemeCustom"
    static let custom = "custom"
    static let source = "sourceStyle"
    static let online = "onlineStyle"
    static let networkLogos = "networkLogos"

    static func themeChoice(_ defaults: UserDefaults = WidgetStore.defaults) -> WidgetThemeChoice {
        WidgetThemeChoice(rawValue: defaults.string(forKey: theme) ?? "") ?? .cyan
    }

    /// The custom neon color (#RRGGBB) when the app setting is "custom".
    static func customHex(_ defaults: UserDefaults = WidgetStore.defaults) -> String? {
        guard defaults.string(forKey: theme) == custom else { return nil }
        return defaults.string(forKey: customColor)
    }

    static func sourceChoice(_ defaults: UserDefaults = WidgetStore.defaults) -> SourceStyleChoice {
        SourceStyleChoice(rawValue: defaults.string(forKey: source) ?? "") ?? .pill
    }

    static func onlineChoice(_ defaults: UserDefaults = WidgetStore.defaults) -> OnlineStyleChoice {
        OnlineStyleChoice(rawValue: defaults.string(forKey: online) ?? "") ?? .dot
    }

    /// Tiny Sniffies and Grindr logos are on unless the user turns them off.
    static func networkLogosOn(_ defaults: UserDefaults = WidgetStore.defaults) -> Bool {
        if defaults.object(forKey: networkLogos) == nil { return true }
        return defaults.bool(forKey: networkLogos)
    }
}

/// App Group storage. If the App Group is not available, the app still works with its own defaults.
enum WidgetStore {
    private static let snapshotKey = "widgetSnapshot"
    private static let statsKey = "widgetStatsCache"
    private static let requestKey = "widgetRequest"

    static var defaults: UserDefaults {
        UserDefaults(suiteName: WidgetShared.resolvedAppGroup) ?? .standard
    }

    static var containerURL: URL? {
        FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: WidgetShared.resolvedAppGroup)
    }

    static var avatarsURL: URL? {
        guard let base = containerURL else { return nil }
        let dir = base.appendingPathComponent("Avatars", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    static func avatarURL(_ file: String) -> URL? {
        avatarsURL?.appendingPathComponent(file)
    }

    static func loadSnapshot() -> WidgetSnapshot {
        guard let data = defaults.data(forKey: snapshotKey),
              let snap = try? JSONDecoder().decode(WidgetSnapshot.self, from: data) else {
            return WidgetSnapshot()
        }
        return snap
    }

    static func saveSnapshot(_ snap: WidgetSnapshot) {
        if let data = try? JSONEncoder().encode(snap) {
            defaults.set(data, forKey: snapshotKey)
            defaults.synchronize()
        }
    }

    static func loadStats() -> StatsCache {
        guard let data = defaults.data(forKey: statsKey),
              let cache = try? JSONDecoder().decode(StatsCache.self, from: data) else {
            return StatsCache()
        }
        return cache
    }

    static func saveStats(_ cache: StatsCache) {
        if let data = try? JSONEncoder().encode(cache) {
            defaults.set(data, forKey: statsKey)
            defaults.synchronize()
        }
    }

    @discardableResult
    static func sendRequest(_ kind: String) -> String {
        let request = WidgetRequest(id: UUID().uuidString, kind: kind, at: Date())
        if let data = try? JSONEncoder().encode(request) {
            defaults.set(data, forKey: requestKey)
            defaults.synchronize()
        }
        return request.id
    }

    static func takeRequest() -> WidgetRequest? {
        guard let data = defaults.data(forKey: requestKey),
              let request = try? JSONDecoder().decode(WidgetRequest.self, from: data) else {
            return nil
        }
        defaults.removeObject(forKey: requestKey)
        defaults.synchronize()
        return request
    }

    private static let statsStepKey = "widgetStatsStep"

    /// Which recap stat to start on. Tapping the recap widget moves it forward.
    static func statsStep() -> Int {
        max(0, defaults.integer(forKey: statsStepKey))
    }

    static func advanceStatsStep() {
        defaults.set(statsStep() + 1, forKey: statsStepKey)
        defaults.synchronize()
    }

    /// Stable file name for a chat photo, so the widget can show it from disk.
    static func avatarFileName(source: String, userId: String, photo: String?) -> String {
        let base = source + "-" + userId + "-" + (photo ?? "")
        var hash: UInt64 = 1469598103934665603
        for byte in base.utf8 {
            hash ^= UInt64(byte)
            hash = hash &* 1099511628211
        }
        return "av-\(String(hash, radix: 16)).jpg"
    }
}

/// Links from widgets back into the app: opengriffies://chat?source=...&userId=...&conversationId=...&name=...
enum WidgetDeepLink {
    static func chatURL(source: String, conversationId: String, userId: String, name: String) -> URL? {
        var comps = URLComponents()
        comps.scheme = WidgetShared.urlScheme
        comps.host = "chat"
        comps.queryItems = [
            URLQueryItem(name: "source", value: source),
            URLQueryItem(name: "conversationId", value: conversationId),
            URLQueryItem(name: "userId", value: userId),
            URLQueryItem(name: "name", value: name),
        ]
        return comps.url
    }

    static func chatTarget(from url: URL) -> ChatTarget? {
        guard url.scheme?.lowercased() == WidgetShared.urlScheme,
              url.host?.lowercased() == "chat" else { return nil }
        let items = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems ?? []
        func value(_ name: String) -> String {
            items.first { $0.name == name }?.value ?? ""
        }
        let userId = value("userId")
        guard !userId.isEmpty else { return nil }
        let source = Source(rawValue: value("source")) ?? .sniffies
        let convo = value("conversationId")
        let name = value("name")
        return ChatTarget(
            conversationId: convo.isEmpty ? nil : convo,
            userId: userId,
            source: source,
            title: name.isEmpty ? source.label : name,
            photo: []
        )
    }
}
