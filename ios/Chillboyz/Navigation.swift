import SwiftUI

/// Every screen that a tab's NavigationStack can push.
enum Route: Hashable {
    case profile(Card)
    case chat(ChatTarget)
    case place(Place)
    case harem
    case haremProfile(HaremProfile)
    case profileSpot(ProfileSpot)
}

/// One navigation path per tab. A path push replaces the old
/// `.navigationDestination(item:)` bindings, which could snap back to the
/// profile when a chat was opened from it.
@MainActor
final class Router: ObservableObject {
    @Published var path: [Route] = []

    func openProfile(_ card: Card) { path.append(.profile(card)) }
    func openChat(_ target: ChatTarget) { path.append(.chat(target)) }
    func openPlace(_ place: Place) { path.append(.place(place)) }
    func openHarem() { path.append(.harem) }
    func openHared(_ item: HaremProfile) { path.append(.haremProfile(item)) }
}

extension View {
    /// Register every route once per NavigationStack.
    func routeDestinations() -> some View {
        navigationDestination(for: Route.self) { route in
            switch route {
            case .profile(let card):
                ProfileView(card: card)
            case .chat(let target):
                SessionChatRoute(target: target)
            case .place(let place):
                PlaceDetailView(place: place)
            case .harem:
                HaremView()
            case .haremProfile(let item):
                HaremProfileView(item: item)
            case .profileSpot(let spot):
                ProfileSpotView(spot: spot)
            }
        }
    }
}

private struct SessionChatRoute: View {
    @EnvironmentObject private var model: AppModel
    let target: ChatTarget

    var body: some View {
        if model.isCurrentChat(target) {
            ChatView(target: target)
        } else {
            Text("Sniffies session changed. Reopen the chat from your inbox.")
        }
    }
}

/// Sniffies profile links: `sniffies.com/profile/<userId>`.
enum ProfileLink {
    static func string(for userId: String) -> String {
        "sniffies.com/profile/\(userId)"
    }

    /// Read a user id from a pasted link, a partial link, or a raw id.
    static func userId(from text: String) -> String? {
        let raw = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !raw.isEmpty else { return nil }
        if let range = raw.range(of: "profile/", options: .caseInsensitive) {
            let rest = raw[range.upperBound...]
            let id = rest.prefix { $0.isLetter || $0.isNumber }
            return clean(String(id))
        }
        if let url = URL(string: raw.contains("://") ? raw : "https://" + raw),
           let host = url.host?.lowercased(), host.contains("sniffies.com") {
            if let last = url.pathComponents.last(where: { $0 != "/" && !$0.isEmpty }) {
                return clean(last)
            }
        }
        return clean(raw)
    }

    private static func clean(_ value: String) -> String? {
        let id = value.trimmingCharacters(in: .whitespacesAndNewlines)
        guard id.count >= 6, id.count <= 64, id.allSatisfy({ $0.isLetter || $0.isNumber }) else {
            return nil
        }
        return id
    }
}

enum Pasteboard {
    static func copy(_ text: String) {
        UIPasteboard.general.string = text
    }

    static var string: String? {
        UIPasteboard.general.string
    }
}
