// xcode: set sdk=iOS

import Foundation
import SwiftUI

enum LocationMode: String {
    case home   // The Sniffies account's saved location.
    case live   // This phone's GPS, also written to both accounts.
    case pin    // A point chosen on the map, also written to both accounts.
}

@MainActor
final class AppModel: ObservableObject {
    @Published private(set) var sniffiesEmail: String?
    @Published private(set) var grindrEmail: String?

    @Published private(set) var cards: [Card] = []
    @Published private(set) var conversations: [Conversation] = []
    @Published private(set) var gridWarnings: [String] = []
    @Published private(set) var chatWarnings: [String] = []
    @Published private(set) var loadingGrid = false
    @Published private(set) var loadingChats = false
    @Published private(set) var gridLoadedOnce = false
    @Published private(set) var communityPosts: [CommunityPost] = []
    @Published private(set) var communityWarnings: [String] = []
    @Published private(set) var loadingCommunity = false
    @Published private(set) var places: [Place] = []
    @Published private(set) var placeWarnings: [String] = []
    @Published private(set) var loadingPlaces = false
    @Published private(set) var harem: [HaremProfile] = []
    @Published private(set) var grindrViews: GrindrViews?
    @Published private(set) var loadingViews = false
    @Published private(set) var viewsWarning: String?
    private var rawViews: GrindrViews?
    private var viewsFetchedAt: Date?
    private var viewsTask: Task<Void, Never>?
    /// Conversation ids with their own AI auto-reply switch turned on.
    @Published private(set) var individualChats: Set<String> = []

    @Published private(set) var locationMode: LocationMode
    /// The live or pinned point. nil in home mode.
    @Published private(set) var livePoint: (lat: Double, lng: Double)?
    @Published private(set) var updatingLocation = false
    @Published var notice: String?
    /// A chat that a widget link asked the app to open.
    @Published var pendingChat: ChatTarget?
    @Published var filters: GridFilters {
        didSet { filtersChanged(from: oldValue) }
    }
    private var grindrFilterKey = GridFilters().grindrKey
    private var filterRefetch: Task<Void, Never>?

    let sniffies: SniffiesClient
    let grindr: GrindrClient
    private let locator = LocationProvider()
    private let defaults = UserDefaults.standard

    init() {
        sniffies = SniffiesClient(session: Keychain.load(SniffiesSession.self, as: "sniffies")) { Keychain.save($0, as: "sniffies") }
        grindr = GrindrClient(session: Keychain.load(GrindrSession.self, as: "grindr")) { Keychain.save($0, as: "grindr") }
        filters = defaults.data(forKey: "gridFilters").flatMap { try? JSONDecoder().decode(GridFilters.self, from: $0) } ?? GridFilters()
        locationMode = LocationMode(rawValue: defaults.string(forKey: "locationMode") ?? "") ?? .home
        if locationMode != .home,
           let lat = defaults.object(forKey: "liveLat") as? Double,
           let lng = defaults.object(forKey: "liveLng") as? Double {
            livePoint = (lat, lng)
        } else {
            locationMode = .home
        }
        loadHarem()
        individualChats = Set(defaults.stringArray(forKey: "individualAIOn") ?? [])
        Task { await syncAccounts() }
        startInboxPolling()
        WidgetSync.shared.start(model: self)
    }

    /// Poll the inbox while the app runs, including in the background.
    /// Refresh sends Bark alerts and triggers Away AI replies.
    private func startInboxPolling() {
        Task { [weak self] in
            while !Task.isCancelled {
                if let self, await self.signedInAnywhere {
                    await self.refreshChats()
                    try? await Task.sleep(for: .seconds(20))
                } else {
                    try? await Task.sleep(for: .seconds(2))
                }
            }
        }
    }

    var signedInAnywhere: Bool { sniffiesEmail != nil || grindrEmail != nil }
    var unreadTotal: Int { conversations.reduce(0) { $0 + $1.unread } }
    var visibleCards: [Card] { cards.filter(filters.matches) }

    private func filtersChanged(from old: GridFilters) {
        guard filters != old else { return }
        defaults.set(try? JSONEncoder().encode(filters), forKey: "gridFilters")
        // Grindr applies most filters itself. Fetch it again, after typing settles.
        guard filters.grindrKey != grindrFilterKey, grindrEmail != nil else { return }
        filterRefetch?.cancel()
        filterRefetch = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(600))
            guard !Task.isCancelled else { return }
            await self?.refreshGrid()
        }
    }

    private func syncAccounts() async {
        sniffiesEmail = await sniffies.signedIn ? await sniffies.email : nil
        grindrEmail = await grindr.signedIn ? await grindr.email : nil
    }

    /// A call that came back 401 means that account's session is gone.
    private func noteAuthFailure(_ error: Error, _ source: Source) async {
        guard let api = error as? ApiError, api.status == 401 else { return }
        if source == .sniffies { await sniffies.logout() } else { await grindr.logout() }
        await syncAccounts()
    }

    // MARK: Accounts

    func signIn(_ source: Source, email: String, password: String) async throws {
        switch source {
        case .sniffies: try await sniffies.login(email: email, password: password)
        case .grindr: try await grindr.login(email: email, password: password)
        }
        await finishSignIn(source)
    }

    /// Send the text code Grindr asked for when an account needs a phone check.
    func sendGrindrCode(countryCode: String, phoneNumber: String) async throws -> String {
        try await grindr.sendVerificationCode(countryCode: countryCode, phoneNumber: phoneNumber)
    }

    /// Check the code Grindr texted, then finish the Grindr sign-in.
    func verifyGrindrCode(countryCode: String, phoneNumber: String, code: String) async throws {
        try await grindr.verifyCode(countryCode: countryCode, phoneNumber: phoneNumber, code: code)
        await finishSignIn(.grindr)
    }

    func cancelGrindrVerification() async {
        await grindr.clearVerification()
    }

    private func finishSignIn(_ source: Source) async {
        await syncAccounts()
        if source == .grindr, locationMode != .home, let point = livePoint {
            _ = try? await moveGrindr(lat: point.lat, lng: point.lng)
        }
        await refreshAll()
    }

    func signOut(_ source: Source) async {
        switch source {
        case .sniffies: await sniffies.logout()
        case .grindr: await grindr.logout()
        }
        await syncAccounts()
        cards.removeAll { $0.source == source }
        conversations.removeAll { $0.source == source }
        Task { await WidgetSync.shared.syncNow(model: self) }
    }

    // MARK: Location

    /// The point the grid is centred on, as (lat, lng).
    private func gridPoint() async -> (Double, Double)? {
        if locationMode != .home, let point = livePoint { return (point.lat, point.lng) }
        return await sniffies.homeCoords
    }

    private func grindrGeohash() async throws -> String {
        if let point = await gridPoint() {
            let (lat, lng) = point
            if await sniffies.country == "GB" || Geohash.inUK(lat: lat, lng: lng) {
                throw ApiError(status: 400, message: "Grindr locks accounts when a location is set in the UK, so those profiles stay off this grid.")
            }
            return Geohash.encode(lat: lat, lng: lng)
        }
        if let saved = await grindr.savedGeohash { return saved }
        throw ApiError(status: 400, message: "Turn on Live location so Grindr knows where you are.")
    }

    private func moveGrindr(lat: Double, lng: Double) async throws -> String? {
        guard await grindr.signedIn else { return nil }
        if await sniffies.country == "GB" || Geohash.inUK(lat: lat, lng: lng) {
            return "Grindr locks accounts when a location is set in the UK, so Grindr stays where it was."
        }
        try await grindr.moveAccount(geohash: Geohash.encode(lat: lat, lng: lng))
        return nil
    }

    /// Use this phone's GPS and move both accounts there.
    func useLiveLocation() async {
        updatingLocation = true
        defer { updatingLocation = false }
        do {
            let here = try await locator.current()
            try await move(to: here.latitude, here.longitude, mode: .live)
        } catch {
            notice = error.localizedDescription
        }
    }

    /// Use a point chosen on the map, like the desktop app's map pin.
    func usePinnedLocation(lat: Double, lng: Double) async throws {
        updatingLocation = true
        defer { updatingLocation = false }
        guard (-90...90).contains(lat), (-180...180).contains(lng) else {
            throw ApiError(status: 400, message: "That point is not on the map.")
        }
        try await move(to: lat, lng, mode: .pin)
    }

    /// Move both accounts to a point and centre the grid there.
    private func move(to lat: Double, _ lng: Double, mode: LocationMode) async throws {
        if await sniffies.signedIn {
            try await sniffies.moveAccount(lat: lat, lng: lng)
        }
        let warning = try await moveGrindr(lat: lat, lng: lng)
        livePoint = (lat, lng)
        locationMode = mode
        defaults.set(mode.rawValue, forKey: "locationMode")
        defaults.set(lat, forKey: "liveLat")
        defaults.set(lng, forKey: "liveLng")
        notice = warning
        await refreshGrid()
        Task { await WidgetSync.shared.syncNow(model: self) }
    }

    /// Where the map should open: the current point, else the account location.
    func mapStart() async -> (lat: Double, lng: Double)? {
        guard let point = await gridPoint() else { return nil }
        return (point.0, point.1)
    }

    /// Go back to the Sniffies account's own location.
    func useHomeLocation() async {
        locationMode = .home
        livePoint = nil
        defaults.set(LocationMode.home.rawValue, forKey: "locationMode")
        defaults.removeObject(forKey: "liveLat")
        defaults.removeObject(forKey: "liveLng")
        if let home = await sniffies.homeCoords {
            let (lat, lng) = home
            notice = (try? await moveGrindr(lat: lat, lng: lng)) ?? nil
        }
        await refreshGrid()
        Task { await WidgetSync.shared.syncNow(model: self) }
    }

    // MARK: Grid and chats

    func refreshAll() async {
        async let grid: Void = refreshGrid()
        async let chats: Void = refreshChats()
        _ = await (grid, chats)
    }

    func refreshGrid() async {
        guard signedInAnywhere else { return }
        guard !loadingGrid else {
            gridAgain = true   // e.g. filters changed mid-load: load once more when this one ends.
            return
        }
        repeat {
            gridAgain = false
            await loadGrid()
        } while gridAgain
    }

    private var gridAgain = false

    private func loadGrid() async {
        loadingGrid = true
        defer { loadingGrid = false; gridLoadedOnce = true }
        let previous = cards
        var all: [Card] = []
        var warnings: [String] = []
        let point = await gridPoint()
        if await sniffies.signedIn {
            do { all += try await sniffies.grid(at: point) }
            catch {
                warnings.append("Sniffies: " + error.localizedDescription)
                await noteAuthFailure(error, .sniffies)
                // Keep the last grid instead of clearing it when a refresh fails.
                all += previous.filter { $0.source == .sniffies }
            }
        }
        if await grindr.signedIn {
            let wanted = filters
            do {
                all += try await grindr.grid(geohash: try await grindrGeohash(), filters: wanted)
                grindrFilterKey = wanted.grindrKey
            }
            catch {
                warnings.append("Grindr: " + error.localizedDescription)
                await noteAuthFailure(error, .grindr)
                all += previous.filter { $0.source == .grindr }
            }
        }
        all.sort { ($0.distanceMiles ?? .infinity) < ($1.distanceMiles ?? .infinity) }
        cards = all
        gridWarnings = warnings
        regrindViews()
    }

    func refreshChats() async {
        guard signedInAnywhere, !loadingChats else { return }
        loadingChats = true
        defer { loadingChats = false }
        var all: [Conversation] = []
        var warnings: [String] = []
        if await sniffies.signedIn {
            do { all += try await sniffies.conversations() }
            catch { warnings.append("Sniffies: " + error.localizedDescription); await noteAuthFailure(error, .sniffies) }
        }
        if await grindr.signedIn {
            do { all += try await grindr.conversations() }
            catch { warnings.append("Grindr: " + error.localizedDescription); await noteAuthFailure(error, .grindr) }
        }
        all.sort { ($0.lastAt ?? .distantPast) > ($1.lastAt ?? .distantPast) }
        conversations = all
        chatWarnings = warnings
        regrindViews()
        await notifyNewMessages(all)
        await checkAway(all)
        Task { await WidgetSync.shared.handle(conversations: all, model: self) }
    }

    /// Load Grindr's Recent Views list. Grindr decides what each plan can see.
    /// The list is cached for 30 seconds so opening the sheet does not refetch.
    func refreshGrindrViews(force: Bool = false) async {
        guard await grindr.signedIn else {
            rawViews = nil
            grindrViews = nil
            viewsWarning = nil
            viewsFetchedAt = nil
            return
        }
        if !force, let raw = rawViews, let at = viewsFetchedAt, Date().timeIntervalSince(at) < 30 {
            regrindViews()
            return
        }
        if loadingViews {
            // Wait for the request already running instead of returning empty.
            for _ in 0..<40 where loadingViews {
                try? await Task.sleep(for: .seconds(0.15))
            }
            regrindViews()
            return
        }
        loadingViews = true
        defer { loadingViews = false }
        do {
            rawViews = try await grindr.views()
            viewsFetchedAt = Date()
            viewsWarning = nil
            regrindViews()
        } catch {
            viewsWarning = error.localizedDescription
            await noteAuthFailure(error, .grindr)
        }
    }

    /// Re-run matching when the grid or chats change, so new profiles count
    /// even if they loaded after the views list.
    private func regrindViews() {
        guard let raw = rawViews else { return }
        grindrViews = matchedViews(raw)
    }

    /// Match locked viewers to Grindr profiles already loaded in the app.
    /// A match needs the same photo hash or the same profile id. It uses only
    /// data the app already fetched for the grid and chats. It does not fetch
    /// locked profiles by id.
    private func matchedViews(_ views: GrindrViews) -> GrindrViews {
        guard !views.locked.isEmpty else { return views }
        var byHash: [String: Card] = [:]
        var byId: [String: Card] = [:]
        let chatCards = conversations.filter { $0.source == .grindr }.map { card(for: $0) }
        let known = cards.filter { $0.source == .grindr } + chatCards
        for card in known {
            byId[card.id] = card
            for url in card.photo {
                let hash = url.lastPathComponent
                if !hash.isEmpty, byHash[hash] == nil { byHash[hash] = card }
            }
        }
        guard !byHash.isEmpty || !byId.isEmpty else { return views }
        var unlocked = views.unlocked
        var stillLocked: [ProfileViewer] = []
        for viewer in views.locked {
            let card = (viewer.photoHash.flatMap { byHash[$0] }) ?? byId[viewer.id]
            guard let card else {
                stillLocked.append(viewer)
                continue
            }
            unlocked.append(makeViewer(from: viewer, card: card,
                photo: viewer.photo.isEmpty ? card.photo : viewer.photo,
                distance: card.distanceMiles ?? viewer.distanceMiles))
        }
        return GrindrViews(total: views.total, unlocked: unlocked, locked: stillLocked)
    }

    private func makeViewer(from viewer: ProfileViewer, card: Card, photo: [URL], distance: Double?) -> ProfileViewer {
        ProfileViewer(
            id: card.id,
            name: card.name,
            age: card.age,
            photo: photo,
            online: card.online,
            locked: false,
            viewedCount: viewer.viewedCount,
            distanceMiles: distance,
            photoHash: viewer.photoHash,
            matched: true
        )
    }

    // MARK: Places and community

    func refreshPlaces() async {
        guard await sniffies.signedIn else {
            places = []
            placeWarnings = []
            return
        }
        guard !loadingPlaces else { return }
        loadingPlaces = true
        defer { loadingPlaces = false }
        do {
            places = try await sniffies.places(at: await gridPoint())
            placeWarnings = []
        } catch {
            placeWarnings = ["Sniffies: " + error.localizedDescription]
            await noteAuthFailure(error, .sniffies)
        }
    }

    func refreshCommunity() async {
        guard await sniffies.signedIn else {
            communityPosts = []
            communityWarnings = []
            return
        }
        guard !loadingCommunity else { return }
        loadingCommunity = true
        defer { loadingCommunity = false }
        do {
            let fetched = try await sniffies.community()
            // Global Chat pulls back recent messages when a new one is added.
            // Keep the last two hours of posts we already showed too, so an
            // earlier "hey" stays above a later "hello" from the same person.
            let cutoff = Date().addingTimeInterval(-2 * 60 * 60)
            var byId: [String: CommunityPost] = [:]
            for post in communityPosts where (post.at ?? .distantPast) >= cutoff {
                byId[post.id] = post
            }
            for post in fetched {
                byId[post.id] = post
            }
            communityPosts = byId.values.sorted { ($0.at ?? .distantPast) < ($1.at ?? .distantPast) }
            communityWarnings = []
        } catch {
            communityWarnings = ["Sniffies: " + error.localizedDescription]
            await noteAuthFailure(error, .sniffies)
        }
    }

    func sendCommunity(_ text: String) async throws {
        try await sniffies.sendCommunity(text: text)
        await refreshCommunity()
    }

    /// One place with its Place Wall chat and checked-in people.
    func place(_ id: String) async throws -> PlaceDetail {
        try await sniffies.place(id)
    }

    func sendPlaceMessage(_ placeId: String, text: String) async throws -> PlaceDetail {
        try await sniffies.sendPlaceMessage(placeId: placeId, text: text)
    }

    // MARK: Away messages

    /// Away mode: when on, the AI answers incoming messages. There is no
    /// built-in prompt. Only the optional custom prompt and chat history go
    /// to the AI provider.
    private var awayInFlight: Set<String> = []

    func armAway() {
        defaults.set(Date().timeIntervalSince1970, forKey: "awayStart")
        defaults.removeObject(forKey: "awayHandled")
        defaults.removeObject(forKey: "awayStamps")
    }

    func disarmAway() {
        defaults.removeObject(forKey: "awayStart")
        defaults.removeObject(forKey: "awayHandled")
        defaults.removeObject(forKey: "awayStamps")
    }

    func awaySettings(enabledOnly: Bool = true) -> AwaySettings? {
        let d = UserDefaults.standard
        if enabledOnly && !d.bool(forKey: "awayEnabled") { return nil }
        let key = (Keychain.load(String.self, as: "awayKey") ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        guard !key.isEmpty else { return nil }
        let raw = d.string(forKey: "awayProvider") ?? AwayProvider.auto.rawValue
        return AwaySettings(
            key: key,
            provider: AwayProvider(rawValue: raw) ?? .auto,
            model: (d.string(forKey: "awayModel") ?? "").trimmingCharacters(in: .whitespacesAndNewlines),
            customBase: (d.string(forKey: "awayBase") ?? "").trimmingCharacters(in: .whitespacesAndNewlines),
            prompt: (d.string(forKey: "awayPrompt") ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        )
    }

    private func awayStart() -> Date? {
        let d = UserDefaults.standard
        guard awaySettings() != nil else { return nil }
        if let t = d.object(forKey: "awayStart") as? Double {
            return Date(timeIntervalSince1970: t)
        }
        // First check after turning away mode on: start now, never answer old mail.
        d.set(Date().timeIntervalSince1970, forKey: "awayStart")
        d.removeObject(forKey: "awayHandled")
        d.removeObject(forKey: "awayStamps")
        return nil
    }

    func testAway() async {
        guard let settings = awaySettings(enabledOnly: false) else {
            notice = "Add your AI API key first."
            return
        }
        do {
            let reply = try await AwayAI.reply(to: [AwayTurn(role: "user", content: "Hello")], settings: settings)
            notice = "AI reply works: \(reply)"
        } catch {
            notice = "AI reply failed: \(error.localizedDescription)"
        }
    }

    // MARK: Individual AI toggle

    /// True when this chat's own AI switch is on. The individual master
    /// switch only shows the per-chat switches; this remembers each one.
    func isIndividualAI(_ conversationId: String?) -> Bool {
        guard let conversationId else { return false }
        return individualChats.contains(conversationId)
    }

    /// Turn the per-chat AI switch on or off for one conversation.
    func toggleIndividualAI(_ conversationId: String) {
        let d = UserDefaults.standard
        var on = individualChats
        var starts = d.dictionary(forKey: "individualAIStart") as? [String: Double] ?? [:]
        var handled = d.dictionary(forKey: "awayHandled") as? [String: String] ?? [:]
        if on.contains(conversationId) {
            on.remove(conversationId)
            starts.removeValue(forKey: conversationId)
        } else {
            on.insert(conversationId)
            // Start from now: do not answer old mail in this chat.
            starts[conversationId] = Date().timeIntervalSince1970
            handled.removeValue(forKey: conversationId)
        }
        individualChats = on
        d.set(Array(on).sorted(), forKey: "individualAIOn")
        d.set(starts, forKey: "individualAIStart")
        d.set(handled, forKey: "awayHandled")
    }

    /// Restart the clock for every per-chat AI switch when the individual
    /// master switch is turned on. Old messages stay unanswered.
    func rearmIndividualAI() {
        let d = UserDefaults.standard
        let now = Date().timeIntervalSince1970
        var starts = d.dictionary(forKey: "individualAIStart") as? [String: Double] ?? [:]
        var handled = d.dictionary(forKey: "awayHandled") as? [String: String] ?? [:]
        for id in individualChats {
            starts[id] = now
            handled.removeValue(forKey: id)
        }
        d.set(starts, forKey: "individualAIStart")
        d.set(handled, forKey: "awayHandled")
    }

    private func individualAwayStart(_ conversationId: String) -> Date? {
        let d = UserDefaults.standard
        guard d.bool(forKey: "individualAIEnabled"), isIndividualAI(conversationId) else { return nil }
        if let t = (d.dictionary(forKey: "individualAIStart") as? [String: Double])?[conversationId] {
            return Date(timeIntervalSince1970: t)
        }
        // No timestamp: start now, never answer old mail.
        var starts = d.dictionary(forKey: "individualAIStart") as? [String: Double] ?? [:]
        starts[conversationId] = Date().timeIntervalSince1970
        d.set(starts, forKey: "individualAIStart")
        return nil
    }

    private var individualAIOn: Bool {
        let d = UserDefaults.standard
        return d.bool(forKey: "individualAIEnabled") && awaySettings(enabledOnly: false) != nil
    }

    /// Check the inbox for new incoming messages and let the AI answer them.
    private func checkAway(_ list: [Conversation]) async {
        let d = UserDefaults.standard
        let globalOn = awaySettings() != nil
        let individualOn = individualAIOn
        guard globalOn || individualOn else { return }
        if globalOn, awayStart() == nil { return }
        var stamps = d.dictionary(forKey: "awayStamps") as? [String: String] ?? [:]
        var changed = false
        for convo in list {
            let convoId = convo.conversationId
            let individual = individualOn && isIndividualAI(convoId)
            guard individual || globalOn else { continue }
            let stamp = "\(convo.lastAt?.timeIntervalSince1970 ?? 0)|\(convo.preview)|\(convo.unread)|\(convo.mine)"
            guard stamps[convoId] != stamp else { continue }
            stamps[convoId] = stamp
            changed = true
            guard !convo.mine else { continue }
            let target = chatTarget(for: convo)
            do {
                let thread = try await self.thread(target)
                await awayReply(conversationId: convoId, target: target, messages: thread.messages)
            } catch {
                // Try this chat again on the next inbox poll.
                stamps.removeValue(forKey: convoId)
                changed = true
            }
        }
        if changed { d.set(stamps, forKey: "awayStamps") }
    }

    /// Called by an open chat too, so a reply goes out without waiting for
    /// the 20-second inbox poll.
    func awayRespond(target: ChatTarget, messages: [Message]) async {
        guard let convoId = target.conversationId else { return }
        let individual = individualAIOn && isIndividualAI(convoId)
        guard individual || awaySettings() != nil else { return }
        await awayReply(conversationId: convoId, target: target, messages: messages)
    }

    private func awayReply(conversationId: String, target: ChatTarget, messages: [Message]) async {
        let d = UserDefaults.standard
        let individual = individualAIOn && isIndividualAI(conversationId)
        let settings: AwaySettings?
        let start: Date?
        if individual {
            // Per-chat AI works even when Away messages is off. It uses the
            // same provider, key, model and custom prompt.
            settings = awaySettings(enabledOnly: false)
            start = individualAwayStart(conversationId)
        } else {
            settings = awaySettings()
            start = awayStart()
        }
        guard let settings, let start else { return }
        guard !awayInFlight.contains(conversationId) else { return }
        guard let lastIncoming = messages.last(where: { !$0.mine }) else { return }
        if let at = lastIncoming.at, at < start { return }
        let handled = d.dictionary(forKey: "awayHandled") as? [String: String] ?? [:]
        guard handled[conversationId] != lastIncoming.id else { return }
        let turns = AwayAI.turns(from: messages)
        guard !turns.isEmpty else { return }
        awayInFlight.insert(conversationId)
        defer { awayInFlight.remove(conversationId) }
        do {
            let reply = try await AwayAI.reply(to: turns, settings: settings)
            _ = try await send(reply, to: target)
            var updated = handled
            updated[conversationId] = lastIncoming.id
            d.set(updated, forKey: "awayHandled")
            if let index = conversations.firstIndex(where: { $0.conversationId == conversationId }) {
                conversations[index].preview = reply
                conversations[index].lastAt = Date()
                conversations[index].mine = true
                conversations[index].unread = 0
            }
        } catch {
            notice = "Away reply failed: \(error.localizedDescription)"
        }
    }

    private func chatTarget(for convo: Conversation) -> ChatTarget {
        ChatTarget(
            conversationId: convo.conversationId,
            userId: convo.userId,
            source: convo.source,
            title: convo.name.isEmpty ? convo.source.label : convo.name,
            photo: convo.photo
        )
    }

    // MARK: Bark alerts

    /// Send a Bark push alert for each new incoming message. The first inbox
    /// load is a quiet seed, so old chats do not notify.
    private func notifyNewMessages(_ list: [Conversation]) async {
        let defaults = UserDefaults.standard
        let seen = defaults.dictionary(forKey: "barkSeen") as? [String: String] ?? [:]
        let seeded = defaults.bool(forKey: "barkSeeded")
        var updated = seen
        var fresh: [Conversation] = []
        for convo in list {
            let stamp = "\(convo.lastAt?.timeIntervalSince1970 ?? 0)|\(convo.preview)|\(convo.unread)|\(convo.mine)"
            guard seen[convo.conversationId] != stamp else { continue }
            if seeded && !convo.mine && convo.unread > 0 { fresh.append(convo) }
            updated[convo.conversationId] = stamp
        }
        if updated != seen { defaults.set(updated, forKey: "barkSeen") }
        if !seeded {
            defaults.set(true, forKey: "barkSeeded")
            return
        }
        let key = (defaults.string(forKey: "barkKey") ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        let server = defaults.string(forKey: "barkServer") ?? ""
        let enabled = defaults.object(forKey: "barkEnabled") as? Bool ?? true
        let showPreview = defaults.object(forKey: "barkShowPreview") as? Bool ?? true
        guard enabled, !key.isEmpty else { return }
        for convo in fresh {
            let title = convo.name.isEmpty
                ? (convo.age.map { "\($0) · \(convo.source.label)" } ?? convo.source.label)
                : convo.name
            let preview = convo.preview.trimmingCharacters(in: .whitespacesAndNewlines)
            let body = showPreview && !preview.isEmpty ? preview : "New message"
            _ = await Self.sendBark(key: key, server: server, title: title, body: body)
        }
    }

    /// Bark push API v2: POST <server>/push with a JSON body.
    /// Accepts a raw push key or the example URL from the Bark home screen.
    /// A raw key can target a self-hosted server; the public server is the default.
    static func sendBark(key: String, server: String = "", title: String, body: String) async -> (ok: Bool, message: String) {
        let input = key.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !input.isEmpty else {
            return (false, "Enter your Bark push key first.")
        }
        var base = "https://api.day.app"
        var deviceKey = input
        if let url = URL(string: input), let scheme = url.scheme?.lowercased(),
           scheme == "http" || scheme == "https", let host = url.host, !host.isEmpty {
            var comps = URLComponents()
            comps.scheme = scheme
            comps.host = host
            comps.port = url.port
            base = comps.string ?? "\(scheme)://\(host)"
            deviceKey = url.pathComponents.filter { $0 != "/" && !$0.isEmpty }.first ?? ""
        } else {
            var candidate = server.trimmingCharacters(in: .whitespacesAndNewlines)
            if candidate.isEmpty { candidate = "https://api.day.app" }
            if !candidate.contains("://") { candidate = "https://\(candidate)" }
            guard let su = URL(string: candidate), let scheme = su.scheme?.lowercased(),
                  scheme == "http" || scheme == "https", let host = su.host, !host.isEmpty else {
                return (false, "Enter a valid Bark server URL, such as https://api.day.app.")
            }
            var path = su.path
            while path.hasSuffix("/") { path.removeLast() }
            if path == "/" { path = "" }
            let port = su.port.map { ":\($0)" } ?? ""
            base = "\(scheme)://\(host)\(port)\(path)"
        }
        guard !deviceKey.isEmpty else {
            return (false, "Paste the Bark push key or the example URL from the Bark home screen.")
        }
        // The APNs Device Token in Bark settings is not the push key. Reject it clearly.
        if deviceKey.count >= 32 && deviceKey.allSatisfy({ $0.isHexDigit }) {
            return (false, "That looks like the Device Token from Bark settings. Use the push key or example URL from the Bark home screen instead.")
        }
        let encodedKey = deviceKey.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? deviceKey
        guard let url = URL(string: base + "/" + encodedKey) else {
            return (false, "Enter a valid Bark server URL.")
        }
        // Post the key in the URL path, not /push. A self-hosted Bark server
        // reads the second path part as body text, so /push showed "push" as
        // every message. This form works on api.day.app and self-hosted servers.
        let payload: [String: Any] = [
            "title": title,
            "body": body,
            "group": "fagbook"
        ]
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/json; charset=utf-8", forHTTPHeaderField: "Content-Type")
        request.timeoutInterval = 15
        do {
            request.httpBody = try JSONSerialization.data(withJSONObject: payload)
            let (data, response) = try await URLSession.shared.data(for: request)
            let status = (response as? HTTPURLResponse)?.statusCode ?? 0
            let json = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any]
            let code = (json?["code"] as? Int) ?? (json?["code"] as? NSNumber)?.intValue
            if status == 200 && (code == nil || code == 200) {
                return (true, "Sent a test alert to Bark.")
            }
            let apiMessage = (json?["message"] as? String ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            if apiMessage.contains("device token from database") || status == 404 {
                return (false, "Bark did not recognize this push key. Copy the push key or example URL from the Bark home screen. Do not use the Device Token from Bark settings.")
            }
            if !apiMessage.isEmpty {
                return (false, "Bark error: \(apiMessage)")
            }
            return (false, "Could not send the Bark alert (HTTP \(status)). Check the push key and server.")
        } catch {
            return (false, "Could not reach the Bark server: \(error.localizedDescription)")
        }
    }

    func testBark() async {
        let defaults = UserDefaults.standard
        let key = (defaults.string(forKey: "barkKey") ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        let server = defaults.string(forKey: "barkServer") ?? ""
        guard !key.isEmpty else {
            notice = "Enter your Bark push key first."
            return
        }
        let result = await Self.sendBark(key: key, server: server, title: "fagbook", body: "Message alerts are working.")
        notice = result.message
    }

    /// A card for a conversation row, so tapping its photo opens the profile.
    func card(for convo: Conversation) -> Card {
        Card(
            id: convo.userId,
            source: convo.source,
            name: convo.name,
            age: convo.age,
            distanceMiles: nil,
            online: convo.online,
            photo: convo.photo,
            blurb: "",
            conversationId: convo.conversationId,
            unread: convo.unread
        )
    }

    /// A card for a chat target, so tapping the chat's avatar opens the profile.
    func card(for target: ChatTarget) -> Card {
        if let existing = cards.first(where: { $0.id == target.userId && $0.source == target.source }) {
            var card = existing
            if let convoId = target.conversationId { card.conversationId = convoId }
            if !target.photo.isEmpty { card.photo = target.photo }
            return card
        }
        if let convo = conversations.first(where: { $0.userId == target.userId && $0.source == target.source }) {
            return card(for: convo)
        }
        return Card(
            id: target.userId,
            source: target.source,
            name: target.title,
            age: nil,
            distanceMiles: nil,
            online: false,
            photo: target.photo,
            blurb: "",
            conversationId: target.conversationId,
            unread: 0
        )
    }

    func profile(for card: Card) async throws -> Profile {
        switch card.source {
        case .sniffies: return try await sniffies.profile(card.id, distance: card.distanceMiles)
        case .grindr: return try await grindr.profile(card.id, card: card)
        }
    }

    func thread(_ target: ChatTarget) async throws -> Thread {
        guard let convoId = target.conversationId else { return Thread(messages: [], theirReadId: nil) }
        switch target.source {
        case .sniffies: return try await sniffies.thread(convoId)
        case .grindr: return try await grindr.thread(convoId)
        }
    }

    func send(_ text: String, to target: ChatTarget) async throws -> String? {
        switch target.source {
        case .sniffies: return try await sniffies.send(conversationId: target.conversationId, userId: target.userId, text: text)
        case .grindr: return try await grindr.send(conversationId: target.conversationId, userId: target.userId, text: text)
        }
    }

    func sendPhoto(_ data: Data, to target: ChatTarget) async throws -> String? {
        // Decode and resize off the main thread so a big photo does not freeze the UI.
        let jpeg = try await Task.detached(priority: .userInitiated) {
            try ImagePrep.jpeg(data)
        }.value
        switch target.source {
        case .sniffies: return try await sniffies.sendPhoto(conversationId: target.conversationId, userId: target.userId, jpeg: jpeg)
        case .grindr: return try await grindr.sendPhoto(conversationId: target.conversationId, userId: target.userId, jpeg: jpeg)
        }
    }

    func markRead(_ target: ChatTarget, lastIncoming: Message) async {
        guard let convoId = target.conversationId else { return }
        switch target.source {
        case .sniffies: await sniffies.markRead(conversationId: convoId, userId: target.userId, messageId: lastIncoming.id)
        case .grindr: await grindr.markRead(conversationId: convoId, messageId: lastIncoming.id)
        }
        if let index = conversations.firstIndex(where: { $0.conversationId == convoId }) {
            conversations[index].unread = 0
        }
    }

    func block(_ card: Card) async throws {
        switch card.source {
        case .sniffies: try await sniffies.block(card.id)
        case .grindr: try await grindr.block(card.id)
        }
        cards.removeAll { $0.id == card.id }
    }

    /// An existing chat with this person, so a profile can open it.
    func chatTarget(for card: Card, profile: Profile?) -> ChatTarget {
        let convoId = profile?.conversationId ?? card.conversationId
            ?? conversations.first { $0.userId == card.id }?.conversationId
        let title = card.name.isEmpty ? (card.age.map(String.init) ?? card.source.label) : card.name
        return ChatTarget(conversationId: convoId, userId: card.id, source: card.source, title: title, photo: card.photo)
    }

    // MARK: Harem

    private var haremDir: URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        let dir = base.appendingPathComponent("Harem", isDirectory: true)
        if !FileManager.default.fileExists(atPath: dir.path) {
            try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        }
        return dir
    }

    private var haremIndex: URL { haremDir.appendingPathComponent("harem.json") }

    func haremPhotoPath(_ name: String) -> String {
        haremDir.appendingPathComponent(name).path
    }

    private func loadHarem() {
        guard let data = try? Data(contentsOf: haremIndex),
              let saved = try? JSONDecoder().decode([HaremProfile].self, from: data) else { return }
        harem = saved
    }

    private func saveHarem() {
        guard let data = try? JSONEncoder().encode(harem) else { return }
        try? data.write(to: haremIndex, options: .atomic)
    }

    func isHared(_ card: Card) -> Bool {
        harem.contains { $0.userId == card.id && $0.source == card.source }
    }

    func isHared(userId: String, source: Source) -> Bool {
        harem.contains { $0.userId == userId && $0.source == source }
    }

    /// Heart or un-heart a profile. Hearting saves a local copy of the photo
    /// and profile details, so the Harem entry survives a block or deletion.
    func toggleHarem(card: Card, profile: Profile?) async {
        if let index = harem.firstIndex(where: { $0.userId == card.id && $0.source == card.source }) {
            let item = harem.remove(at: index)
            deleteHaremPhotos(item)
            saveHarem()
            return
        }
        var detail = profile
        if detail == nil { detail = try? await self.profile(for: card) }
        let groups: [[URL]]
        if let photos = detail?.photos, !photos.isEmpty {
            groups = photos
        } else {
            groups = card.photo.isEmpty ? [] : [card.photo]
        }
        let safeId = card.id.filter { $0.isLetter || $0.isNumber }
        var files: [String] = []
        for (index, group) in groups.prefix(8).enumerated() {
            for url in group {
                guard let data = try? await Self.fetchPhotoData(url), !data.isEmpty else { continue }
                let name = "\(card.source.rawValue)-\(safeId)-\(index).jpg"
                let path = haremDir.appendingPathComponent(name)
                if (try? data.write(to: path, options: .atomic)) != nil {
                    files.append(name)
                    break
                }
            }
        }
        let cleanedName = (detail?.name ?? card.name).trimmingCharacters(in: .whitespacesAndNewlines)
        let item = HaremProfile(
            userId: card.id,
            source: card.source,
            name: cleanedName,
            age: detail?.age ?? card.age,
            distanceMiles: detail?.distanceMiles ?? card.distanceMiles,
            online: detail?.online ?? card.online,
            blurb: detail?.blurb ?? card.blurb,
            stats: detail?.stats ?? [],
            photos: files,
            savedAt: Date()
        )
        harem.insert(item, at: 0)
        saveHarem()
    }

    func removeHared(_ item: HaremProfile) {
        harem.removeAll { $0.id == item.id }
        deleteHaremPhotos(item)
        saveHarem()
    }

    private func deleteHaremPhotos(_ item: HaremProfile) {
        for name in item.photos {
            try? FileManager.default.removeItem(at: haremDir.appendingPathComponent(name))
        }
    }

    static func fetchPhotoData(_ url: URL) async throws -> Data {
        var request = URLRequest(url: url)
        request.timeoutInterval = 30
        request.setValue("fagbook/1.0", forHTTPHeaderField: "User-Agent")
        let (data, response) = try await URLSession.shared.data(for: request)
        guard let http = response as? HTTPURLResponse, (200...299).contains(http.statusCode), !data.isEmpty else {
            throw ApiError(status: 502, message: "Could not load that photo.")
        }
        return data
    }

    // MARK: Profile links

    func card(for post: CommunityPost) -> Card {
        Card(
            id: post.author,
            source: .sniffies,
            name: "",
            age: post.age,
            distanceMiles: nil,
            online: post.online,
            photo: post.photo,
            blurb: "",
            conversationId: conversations.first { $0.source == .sniffies && $0.userId == post.author }?.conversationId,
            unread: 0
        )
    }

    /// Build a card from a Sniffies user id (for example from a pasted link).
    func card(forSniffiesId id: String) -> Card {
        if let post = communityPosts.last(where: { $0.author == id }) { return card(for: post) }
        if let convo = conversations.first(where: { $0.source == .sniffies && $0.userId == id }) { return card(for: convo) }
        if let existing = cards.first(where: { $0.source == .sniffies && $0.id == id }) { return existing }
        if let saved = harem.first(where: { $0.source == .sniffies && $0.userId == id }) {
            return Card(
                id: saved.userId, source: .sniffies, name: saved.name, age: saved.age,
                distanceMiles: saved.distanceMiles, online: saved.online, photo: [], blurb: saved.blurb,
                conversationId: conversations.first { $0.source == .sniffies && $0.userId == id }?.conversationId,
                unread: 0
            )
        }
        return Card(
            id: id, source: .sniffies, name: "", age: nil, distanceMiles: nil, online: false,
            photo: [], blurb: "",
            conversationId: conversations.first { $0.source == .sniffies && $0.userId == id }?.conversationId,
            unread: 0
        )
    }

    // MARK: Photo drawer

    /// Saved chat photos from Sniffies and the Grindr drawer.
    func drawerPhotos() async -> [DrawerPhoto] {
        var all: [DrawerPhoto] = []
        if await sniffies.signedIn {
            all += (try? await sniffies.savedChatPhotos()) ?? []
        }
        if await grindr.signedIn {
            all += (try? await grindr.drawerPhotos()) ?? []
        }
        return all
    }

    /// Send a photo from the drawer to a chat. Same-network photos re-send
    /// without a new upload; other photos are downloaded and uploaded again.
    func sendDrawerPhoto(_ photo: DrawerPhoto, to target: ChatTarget) async throws -> String? {
        if target.source == .sniffies, let file = photo.sniffiesFile {
            return try await sniffies.sendSavedPhoto(conversationId: target.conversationId, userId: target.userId, fileName: file)
        }
        if target.source == .grindr, let mediaId = photo.grindrMediaId {
            return try await grindr.sendDrawerPhoto(conversationId: target.conversationId, userId: target.userId, mediaId: mediaId)
        }
        guard let url = photo.urls.first else { throw ApiError(status: 400, message: "That photo is unavailable.") }
        let data = try await Self.fetchPhotoData(url)
        return try await sendPhoto(data, to: target)
    }

    func sendCommunityPhoto(_ data: Data, caption: String) async throws {
        let jpeg = try await Task.detached(priority: .userInitiated) {
            try ImagePrep.jpeg(data)
        }.value
        try await sniffies.sendCommunityPhoto(jpeg: jpeg, caption: caption)
        await refreshCommunity()
    }

    func sendDrawerPhotoToCommunity(_ photo: DrawerPhoto, caption: String) async throws {
        if let file = photo.sniffiesFile {
            try await sniffies.sendSavedCommunityPhoto(fileName: file, caption: caption)
        } else {
            guard let url = photo.urls.first else { throw ApiError(status: 400, message: "That photo is unavailable.") }
            let data = try await Self.fetchPhotoData(url)
            let jpeg = try ImagePrep.jpeg(data)
            try await sniffies.sendCommunityPhoto(jpeg: jpeg, caption: caption)
        }
        await refreshCommunity()
    }

    // MARK: Place AI

    var hasAIKey: Bool { awaySettings(enabledOnly: false) != nil }

    /// Ask the AI about a place. With an empty history and the summary
    /// question, it returns an overview of the venue.
    func askAboutPlace(_ detail: PlaceDetail, place: Place, question: String, history: [AwayTurn]) async throws -> String {
        guard let base = awaySettings(enabledOnly: false) else {
            throw ApiError(status: 400, message: "Add your AI API key in Accounts to ask about places.")
        }
        let system = """
        You are a helpful local guide inside a dating app. Answer only from the venue details below. Be concise and friendly. Do not invent facts. If the details do not answer a question, say so.

        Venue details:
        \(Self.placeContext(detail, place: place))
        """
        let settings = AwaySettings(key: base.key, provider: base.provider, model: base.model, customBase: base.customBase, prompt: system)
        let trimmed = question.trimmingCharacters(in: .whitespacesAndNewlines)
        var turns = history
        turns.append(AwayTurn(role: "user", content: trimmed.isEmpty ? "Summarize this venue." : trimmed))
        return try await AwayAI.reply(to: turns, settings: settings, maxTokens: 700)
    }

    private static func placeContext(_ detail: PlaceDetail, place: Place) -> String {
        var lines: [String] = []
        lines.append("Name: \(detail.name.isEmpty ? place.name : detail.name)")
        let type = detail.type.isEmpty ? place.type : detail.type
        if !type.isEmpty { lines.append("Type: \(type)") }
        if !detail.address.isEmpty { lines.append("Address: \(detail.address)") }
        if let miles = Units.miles(place.distanceMiles) { lines.append("Distance from you: \(miles)") }
        if !detail.description.isEmpty { lines.append("Description: \(detail.description)") }
        if !detail.summary.isEmpty { lines.append("Summary: \(detail.summary)") }
        if detail.campus { lines.append("Campus venue: yes") }
        if detail.darkroom { lines.append("Has a darkroom: yes") }
        if detail.visitors > 0 { lines.append("People checked in now: \(detail.visitors)") }
        if detail.visits > 0 { lines.append("Recorded visits: \(detail.visits)") }
        let recent = detail.messages.filter { !$0.deleted && !$0.body.isEmpty }.suffix(8)
        if !recent.isEmpty {
            lines.append("Recent place chat:")
            for post in recent { lines.append("- \(post.body)") }
        }
        return lines.joined(separator: "\n")
    }
}
