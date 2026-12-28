import Foundation
import UIKit
import WidgetKit

/// Keeps the widget snapshot and the small stats cache up to date.
/// Stats are incremental: a chat is read only when its last message changes,
/// and a profile is fetched one time per new person.
@MainActor
final class WidgetSync {
    static let shared = WidgetSync()

    private weak var model: AppModel?
    private var pollTask: Task<Void, Never>?
    private var statsBusy = false
    private var aiBusy = false
    private var avatarBusy: Set<String> = []

    /// Start listening for widget button requests. Call once from AppModel.init.
    func start(model: AppModel) {
        self.model = model
        guard pollTask == nil else { return }
        pollTask = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(1))
                await self?.handleRequest()
            }
        }
    }

    // MARK: Widget buttons

    private func handleRequest() async {
        guard let model, let request = WidgetStore.takeRequest() else { return }
        switch request.kind {
        case "refresh":
            await model.refreshChats()
            await model.refreshGrid()
            let stamp = Self.timeText(Date())
            await syncSnapshot(model: model, refreshStatus: "Updated \(stamp)", requestId: request.id)
        case "location":
            await model.useLiveLocation()
            var status = "Live now"
            if let notice = model.notice, !notice.isEmpty { status = notice }
            else if model.locationMode != .live { status = "Open fagbook to allow location" }
            await syncSnapshot(model: model, locationStatus: status, locationUpdatedAt: Date(), requestId: request.id)
        default:
            break
        }
        WidgetCenter.shared.reloadAllTimelines()
    }

    // MARK: Chat refresh hook

    /// Called after each inbox refresh in the app.
    func handle(conversations: [Conversation], model: AppModel, generation: UInt64) async {
        guard generation == model.sniffiesInboxGeneration else { return }
        self.model = model
        await syncSnapshot(model: model)
        guard generation == model.sniffiesInboxGeneration else { return }
        await updateStats(conversations: conversations, model: model, generation: generation)
        guard generation == model.sniffiesInboxGeneration else { return }
        await syncSnapshot(model: model)
        await generateAIStats(model: model)
        await syncSnapshot(model: model)
        WidgetCenter.shared.reloadAllTimelines()
    }

    /// Write the snapshot (for example after sign out or a location change).
    func syncNow(model: AppModel) async {
        self.model = model
        await syncSnapshot(model: model)
        WidgetCenter.shared.reloadAllTimelines()
    }

    // MARK: Snapshot

    private func syncSnapshot(
        model: AppModel,
        refreshStatus: String? = nil,
        locationStatus: String? = nil,
        locationUpdatedAt: Date? = nil,
        requestId: String? = nil
    ) async {
        let generation = model.sniffiesInboxGeneration
        let old = WidgetStore.loadSnapshot()
        let cache = WidgetStore.loadStats()
        var snap = WidgetSnapshot()
        snap.signedIn = model.signedInAnywhere
        snap.totalUnread = model.conversations.reduce(0) { $0 + $1.unread }

        let chats = Array(model.conversations.prefix(10))
        await downloadAvatars(for: chats)
        guard generation == model.sniffiesInboxGeneration else { return }

        snap.conversations = chats.map { convo in
            let photo = convo.photo.first?.absoluteString
            let file = WidgetStore.avatarFileName(source: convo.source.rawValue, userId: convo.userId, photo: photo)
            let exists = WidgetStore.avatarURL(file).map { FileManager.default.fileExists(atPath: $0.path) } ?? false
            return WidgetChat(
                id: convo.conversationId,
                userId: convo.userId,
                source: convo.source.rawValue,
                name: convo.name,
                age: convo.age,
                avatarFile: exists ? file : nil,
                unread: convo.unread,
                preview: convo.preview,
                lastAt: convo.lastAt,
                mine: convo.mine,
                online: convo.online
            )
        }

        let heights = cache.messagers.values.compactMap { $0.heightCm }.map(Double.init)
        snap.messagerCount = cache.messagers.count
        snap.totalIncoming = cache.messagers.values.reduce(0) { $0 + $1.incoming }
        snap.averageHeightCm = heights.isEmpty ? nil : heights.reduce(0, +) / Double(heights.count)
        if let top = cache.messagers.values.max(by: { $0.incoming < $1.incoming }), top.incoming > 0 {
            snap.topChatName = top.name.isEmpty ? "someone" : top.name
            snap.topChatCount = top.incoming
            let all = cache.messagers.values.reduce(0) { $0 + $1.incoming }
            snap.topSharePercent = all > 0 ? Int((Double(top.incoming) / Double(all) * 100).rounded()) : 0
        }
        snap.grindrIncoming = cache.messagers.values.filter { $0.source == "grindr" }.reduce(0) { $0 + $1.incoming }
        snap.sniffiesIncoming = cache.messagers.values.filter { $0.source == "sniffies" }.reduce(0) { $0 + $1.incoming }
        let ages = cache.messagers.values.compactMap { $0.age }
        if !ages.isEmpty {
            snap.averageAge = Double(ages.reduce(0, +)) / Double(ages.count)
            snap.youngestAge = ages.min()
            snap.oldestAge = ages.max()
        }
        snap.tallestCm = cache.messagers.values.compactMap { $0.heightCm }.max()
        snap.shortestCm = cache.messagers.values.compactMap { $0.heightCm }.min()
        snap.totalChats = cache.chats.count
        snap.totalMessages = cache.chats.values.reduce(0) { $0 + $1.total }
        snap.unreadChats = model.conversations.filter { $0.unread > 0 }.count
        snap.breakdownLines = Self.breakdown(Array(cache.messagers.values))
        snap.aiLines = cache.aiLines
        snap.statsUpdatedAt = cache.updatedAt

        snap.locationMode = model.locationMode.rawValue
        snap.liveLat = model.livePoint?.lat
        snap.liveLng = model.livePoint?.lng
        snap.locationUpdatedAt = locationUpdatedAt ?? old.locationUpdatedAt
        snap.locationStatus = locationStatus ?? old.locationStatus
        snap.refreshStatus = refreshStatus ?? old.refreshStatus
        snap.lastRequestId = requestId ?? old.lastRequestId
        snap.updatedAt = Date()

        WidgetStore.saveSnapshot(snap)
    }

    // MARK: Incremental stats

    private func updateStats(conversations: [Conversation], model: AppModel, generation: UInt64) async {
        guard !statsBusy else { return }
        statsBusy = true
        defer { statsBusy = false }

        var cache = WidgetStore.loadStats()
        var changed = false
        var seen = Set<String>()

        for convo in conversations {
            guard generation == model.sniffiesInboxGeneration else { return }
            let key = "\(convo.source.rawValue):\(convo.userId)"
            seen.insert(key)
            let stamp = "\(convo.lastAt?.timeIntervalSince1970 ?? 0)|\(convo.preview)|\(convo.unread)|\(convo.mine)"
            var person = cache.messagers[key] ?? MessagerStat(name: convo.name, age: convo.age, heightCm: nil, source: convo.source.rawValue)
            if !convo.name.isEmpty, person.name != convo.name {
                person.name = convo.name
                changed = true
            }
            if person.age == nil, let age = convo.age {
                person.age = age
                changed = true
            }

            // Read this chat only when its last message changed.
            if cache.chats[convo.conversationId]?.stamp != stamp {
                let target = ChatTarget(
                    conversationId: convo.conversationId,
                    userId: convo.userId,
                    source: convo.source,
                    title: convo.name,
                    photo: convo.photo
                )
                if let thread = try? await model.thread(target) {
                    let incoming = thread.messages.filter { !$0.mine }.count
                    person.incoming = incoming
                    person.lastStamp = stamp
                    cache.chats[convo.conversationId] = ChatStat(stamp: stamp, incoming: incoming, total: thread.messages.count)
                    changed = true
                }
            }

            guard generation == model.sniffiesInboxGeneration else { return }
            // Fetch this person's profile one time for height, retry once a day at most.
            let retryOK = person.profileCheckedAt.map { Date().timeIntervalSince($0) > 24 * 60 * 60 } ?? true
            if person.heightCm == nil, retryOK {
                person.profileCheckedAt = Date()
                let card = model.card(for: convo)
                if let profile = try? await model.profile(for: card) {
                    if person.heightCm == nil {
                        person.heightCm = Self.heightCm(from: profile.stats)
                    }
                    if !profile.name.isEmpty { person.name = profile.name }
                    if person.age == nil { person.age = profile.age }
                    let attrs = Self.attributes(from: profile.stats)
                    if let value = attrs.ethnicity { person.ethnicity = value }
                    if let value = attrs.isCut { person.isCut = value }
                    if let value = attrs.body { person.body = value }
                    if let value = attrs.position { person.position = value }
                    if !attrs.tribes.isEmpty { person.tribes = attrs.tribes }
                    if let value = attrs.hiv { person.hiv = value }
                }
                changed = true
            }

            cache.messagers[key] = person
        }

        guard generation == model.sniffiesInboxGeneration else { return }
        let stale = cache.messagers.keys.filter { !seen.contains($0) }
        for key in stale {
            cache.messagers.removeValue(forKey: key)
            changed = true
        }

        if changed {
            cache.dataVersion += 1
            cache.updatedAt = Date()
            WidgetStore.saveStats(cache)
        }
    }

    private static func heightCm(from stats: [StatRow]) -> Int? {
        guard let row = stats.first(where: { $0.label.lowercased() == "height" }) else { return nil }
        let text = row.value
        // Format from Units.height: 5′10″
        let feetPart = text.split(separator: "′").first.map(String.init) ?? ""
        let inchPart = text.split(separator: "′").dropFirst().first?.split(separator: "″").first.map(String.init) ?? ""
        guard let feet = Int(feetPart.trimmingCharacters(in: CharacterSet.decimalDigits.inverted)),
              let inches = Int(inchPart.trimmingCharacters(in: CharacterSet.decimalDigits.inverted)) else { return nil }
        let cm = Int(((Double(feet) * 12 + Double(inches)) * 2.54).rounded())
        return (120...230).contains(cm) ? cm : nil
    }

    /// Pull group traits out of the profile's stat rows.
    private static func attributes(from stats: [StatRow]) -> (ethnicity: String?, isCut: Bool?, body: String?, position: String?, tribes: [String], hiv: String?) {
        var ethnicity: String?
        var isCut: Bool?
        var body: String?
        var position: String?
        var tribes: [String] = []
        var hiv: String?
        for row in stats {
            let label = row.label.lowercased()
            let value = row.value.trimmingCharacters(in: .whitespacesAndNewlines)
            if label.contains("ethnic") {
                let first = value.split(separator: ",").first.map(String.init) ?? value
                let clean = first.trimmingCharacters(in: .whitespaces)
                if !clean.isEmpty { ethnicity = clean }
            } else if label.contains("endowment") || label == "cut" {
                let lower = value.lowercased()
                if lower.contains("uncut") { isCut = false }
                else if lower.contains("cut") { isCut = true }
            } else if label == "body" || label == "body type" {
                let clean = value.lowercased()
                if !clean.isEmpty { body = clean == "athletic" ? "toned" : clean }
            } else if label == "position" || label == "attitude" {
                let clean = value.lowercased()
                if clean.contains("vers") { position = "vers" }
                else if clean.contains("top") { position = "top" }
                else if clean.contains("bottom") { position = "bottom" }
                else if clean.contains("side") { position = "side" }
            } else if label == "tribes" || label == "my tribes" || label == "i am" {
                let list = value.split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces).lowercased() }
                    .filter { !$0.isEmpty }
                for item in list where !tribes.contains(item) { tribes.append(item) }
            } else if label.contains("hiv") {
                if !value.isEmpty { hiv = value.lowercased() }
            }
        }
        return (ethnicity, isCut, body, position, tribes, hiv)
    }

    /// Build extra recap stats from the profile traits people shared.
    static func breakdown(_ people: [MessagerStat]) -> [WidgetStatLine] {
        let total = people.reduce(0) { $0 + $1.incoming }
        guard total > 0 else { return [] }
        var lines: [WidgetStatLine] = []

        func pct(_ part: Int) -> Int { Int((Double(part) / Double(total) * 100).rounded()) }
        func add(_ value: String, _ label: String) {
            if !lines.contains(where: { $0.value == value && $0.label == label }) {
                lines.append(WidgetStatLine(value: value, label: label))
            }
        }
        func countLabel(_ count: Int, _ noun: String) -> String {
            "\(count) \(noun) \(count == 1 ? "guy messaged you" : (noun.hasSuffix("s") ? "messaged you" : "guys messaged you"))"
        }

        // Ethnicity: share of messages and head count per group.
        var ethCount: [String: Int] = [:]
        var ethMsgs: [String: Int] = [:]
        for person in people {
            guard let raw = person.ethnicity, !raw.isEmpty else { continue }
            let key = raw.split(separator: ",").first.map { String($0).trimmingCharacters(in: .whitespaces) } ?? raw
            guard !key.isEmpty else { continue }
            ethCount[key, default: 0] += 1
            ethMsgs[key, default: 0] += person.incoming
        }
        let topEth = ethCount.keys.sorted { (ethMsgs[$0] ?? 0) > (ethMsgs[$1] ?? 0) }
        for key in topEth.prefix(3) {
            let count = ethCount[key] ?? 0
            let msgs = ethMsgs[key] ?? 0
            if msgs > 0, pct(msgs) >= 5 {
                add("\(pct(msgs))%", "of your messages are from \(key) men")
            }
            if count > 0 {
                add("\(count)", count == 1 ? "\(key) guy messaged you" : "\(key) guys messaged you")
            }
        }

        // Cut and uncut, when a profile shares it.
        let uncut = people.filter { $0.isCut == false }
        let cut = people.filter { $0.isCut == true }
        if !uncut.isEmpty {
            let msgs = uncut.reduce(0) { $0 + $1.incoming }
            add("\(uncut.count)", uncut.count == 1 ? "uncut guy messaged you" : "uncut guys messaged you")
            if msgs > 0 { add("\(pct(msgs))%", "of your messages come from uncut guys") }
        }
        if !cut.isEmpty {
            add("\(cut.count)", cut.count == 1 ? "cut guy messaged you" : "cut guys messaged you")
        }

        // Body type groups.
        var bodyCount: [String: Int] = [:]
        var bodyMsgs: [String: Int] = [:]
        for person in people {
            guard let key = person.body, !key.isEmpty else { continue }
            bodyCount[key, default: 0] += 1
            bodyMsgs[key, default: 0] += person.incoming
        }
        if let top = bodyCount.keys.sorted(by: { (bodyMsgs[$0] ?? 0) > (bodyMsgs[$1] ?? 0) }).first {
            let count = bodyCount[top] ?? 0
            let msgs = bodyMsgs[top] ?? 0
            if msgs > 0, pct(msgs) >= 10 { add("\(pct(msgs))%", "of your messages come from \(top) guys") }
            if count > 1 { add("\(count)", "\(top) guys messaged you") }
        }

        // Tribe nicknames.
        let plural: [String: String] = [
            "bear": "bears", "clean-cut": "clean-cut guys", "daddy": "daddies",
            "discreet": "discreet guys", "geek": "geeks", "jock": "jocks",
            "leather": "leather guys", "otter": "otters", "poz": "poz guys",
            "rugged": "rugged guys", "trans": "trans guys", "twink": "twinks", "sober": "sober guys",
        ]
        var tribeCount: [String: Int] = [:]
        var tribeMsgs: [String: Int] = [:]
        for person in people {
            for tribe in Set(person.tribes) {
                let key = tribe.lowercased()
                guard plural[key] != nil else { continue }
                tribeCount[key, default: 0] += 1
                tribeMsgs[key, default: 0] += person.incoming
            }
        }
        for key in tribeCount.keys.sorted(by: { (tribeMsgs[$0] ?? 0) > (tribeMsgs[$1] ?? 0) }).prefix(2) {
            let count = tribeCount[key] ?? 0
            let noun = plural[key] ?? key
            if let msgs = tribeMsgs[key], msgs > 0, pct(msgs) >= 10 {
                add("\(pct(msgs))%", "of your messages come from \(noun)")
            }
            if count > 1 { add("\(count)", "\(noun) messaged you") }
        }

        // Position groups.
        var posCount: [String: Int] = [:]
        for person in people {
            guard let pos = person.position else { continue }
            posCount[pos, default: 0] += 1
        }
        let posNames = ["top": "tops", "bottom": "bottoms", "vers": "vers guys", "side": "side guys"]
        if let top = posCount.keys.sorted(by: { (posCount[$0] ?? 0) > (posCount[$1] ?? 0) }).first,
           let count = posCount[top], count > 1, let noun = posNames[top] {
            add("\(count)", "\(noun) messaged you")
        }

        // Health groups.
        let prep = people.filter { $0.hiv?.contains("prep") == true }.count
        if prep > 0 { add("\(prep)", prep == 1 ? "guy on PrEP messaged you" : "guys on PrEP messaged you") }
        let undetectable = people.filter { $0.hiv?.contains("undetectable") == true }.count
        if undetectable > 0 { add("\(undetectable)", undetectable == 1 ? "undetectable guy messaged you" : "undetectable guys messaged you") }

        return Array(lines.prefix(14))
    }

    // MARK: AI stat lines

    private func generateAIStats(model: AppModel) async {
        guard !aiBusy else { return }
        guard let settings = model.awaySettings(enabledOnly: false) else { return }

        var cache = WidgetStore.loadStats()
        let stale = cache.aiGeneratedAt.map { Date().timeIntervalSince($0) > 4 * 60 * 60 } ?? true
        let newData = cache.aiVersion != cache.dataVersion
        guard newData || stale || cache.aiLines.isEmpty else { return }
        guard cache.messagers.values.contains(where: { $0.incoming > 0 }) else { return }

        aiBusy = true
        defer { aiBusy = false }

        let summary = statsSummary(cache)
        let previous = cache.aiLines.isEmpty ? "none" : cache.aiLines.joined(separator: " / ")
        let request = """
        Write tiny bold and funny facts for a dating app home screen widget.
        Use only these anonymous chat stats. You may do simple arithmetic with them, but never invent people or numbers.
        \(summary)
        Do not repeat these earlier lines: \(previous)
        Write 8 very short lines. One per line, no numbering, no quotes. Each line must be 2 to 8 words. Make them witty, flirty, and varied. Use the group stats when they exist, like "62% of your DMs are from Latino men" or "4 uncut guys messaged you". Mix hype, jokes, comparisons, and nicknames. Not explicit. Use a different fresh angle from the earlier lines.
        """
        let cleanSettings = AwaySettings(
            key: settings.key,
            provider: settings.provider,
            model: settings.model,
            customBase: settings.customBase,
            prompt: ""
        )
        guard let reply = try? await AwayAI.reply(to: [AwayTurn(role: "user", content: request)], settings: cleanSettings, maxTokens: 320) else {
            return
        }
        let lines = reply
            .split(separator: "\n")
            .map { Self.cleanLine(String($0)) }
            .filter { !$0.isEmpty }
            .prefix(10)
        guard !lines.isEmpty else { return }

        cache.aiLines = Array(lines)
        cache.aiGeneratedAt = Date()
        cache.aiVersion = cache.dataVersion
        WidgetStore.saveStats(cache)
    }

    private func statsSummary(_ cache: StatsCache) -> String {
        var lines: [String] = []
        lines.append("People who messaged me: \(cache.messagers.count)")
        lines.append("Messages from them: \(cache.messagers.values.reduce(0) { $0 + $1.incoming })")
        let heights = cache.messagers.values.compactMap { $0.heightCm }.map(Double.init)
        if !heights.isEmpty {
            let avg = heights.reduce(0, +) / Double(heights.count)
            lines.append("Average height: \(Units.height(cm: avg))")
        }
        if let top = cache.messagers.values.max(by: { $0.incoming < $1.incoming }), top.incoming > 0 {
            let name = top.name.isEmpty ? "someone" : top.name
            lines.append("Top chatter: \(name), \(top.incoming) messages")
        }
        let groupStats = Self.breakdown(Array(cache.messagers.values))
        if !groupStats.isEmpty {
            lines.append("Group stats: " + groupStats.map { "\($0.value) \($0.label)" }.joined(separator: "; "))
        }
        let ages = cache.messagers.values.compactMap { $0.age }
        if !ages.isEmpty {
            lines.append("Average age: \(ages.reduce(0, +) / ages.count)")
            lines.append("Age range: \(ages.min() ?? 0) to \(ages.max() ?? 0)")
        }
        let incoming = cache.messagers.values.reduce(0) { $0 + $1.incoming }
        if let top = cache.messagers.values.max(by: { $0.incoming < $1.incoming }), top.incoming > 0, incoming > 0 {
            let share = Int((Double(top.incoming) / Double(incoming) * 100).rounded())
            lines.append("Top chatter share: \(share)% of all messages")
        }
        let grindr = cache.messagers.values.filter { $0.source == "grindr" }.reduce(0) { $0 + $1.incoming }
        let sniffies = cache.messagers.values.filter { $0.source == "sniffies" }.reduce(0) { $0 + $1.incoming }
        lines.append("Messages from Grindr: \(grindr)")
        lines.append("Messages from Sniffies: \(sniffies)")
        let total = cache.chats.values.reduce(0) { $0 + $1.total }
        lines.append("Messages in all chats: \(total)")
        lines.append("Active chats: \(cache.chats.count)")
        return lines.joined(separator: "\n")
    }

    private static func cleanLine(_ raw: String) -> String {
        var line = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        line = line.trimmingCharacters(in: CharacterSet(charactersIn: "\"“”"))
        for prefix in ["- ", "* ", "• "] where line.hasPrefix(prefix) {
            line = String(line.dropFirst(prefix.count))
        }
        var number = ""
        var rest = Substring(line)
        while let c = rest.first, c.isNumber || c == "." || c == ")" {
            number.append(c)
            rest = rest.dropFirst()
        }
        if !number.isEmpty { line = rest.trimmingCharacters(in: .whitespaces) }
        return String(line.prefix(60))
    }

    // MARK: Avatars

    private func downloadAvatars(for conversations: [Conversation]) async {
        for convo in conversations.prefix(8) {
            guard let url = convo.photo.first,
                  let dir = WidgetStore.avatarsURL else { continue }
            let file = WidgetStore.avatarFileName(source: convo.source.rawValue, userId: convo.userId, photo: url.absoluteString)
            let path = dir.appendingPathComponent(file)
            guard !FileManager.default.fileExists(atPath: path.path) else { continue }
            guard !avatarBusy.contains(file) else { continue }
            avatarBusy.insert(file)
            defer { avatarBusy.remove(file) }
            var request = URLRequest(url: url)
            request.timeoutInterval = 15
            request.setValue("fagbook/1.0", forHTTPHeaderField: "User-Agent")
            guard let (data, response) = try? await URLSession.shared.data(for: request),
                  let http = response as? HTTPURLResponse, (200...299).contains(http.statusCode),
                  let image = UIImage(data: data) else { continue }
            Self.writeAvatar(image, to: path)
        }
    }

    private static func writeAvatar(_ image: UIImage, to url: URL) {
        let side: CGFloat = 180
        let size = CGSize(width: side, height: side)
        let renderer = UIGraphicsImageRenderer(size: size)
        let square = renderer.image { _ in
            let scale = max(side / max(image.size.width, 1), side / max(image.size.height, 1))
            let w = image.size.width * scale
            let h = image.size.height * scale
            image.draw(in: CGRect(x: (side - w) / 2, y: (side - h) / 2, width: w, height: h))
        }
        try? square.jpegData(compressionQuality: 0.8)?.write(to: url, options: .atomic)
    }

    private static func timeText(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.timeStyle = .short
        formatter.dateStyle = .none
        return formatter.string(from: date)
    }
}
