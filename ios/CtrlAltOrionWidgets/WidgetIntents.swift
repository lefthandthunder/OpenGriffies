import AppIntents
import WidgetKit
import Foundation

/// Small refresh button in the inbox widget. Asks the app to refresh chats.
struct WidgetRefreshIntent: AppIntent {
    static var title: LocalizedStringResource = "Refresh OpenGriffies"
    static var description = IntentDescription("Get the newest chats in the widget.")

    func perform() async throws -> some IntentResult {
        let id = WidgetStore.sendRequest("refresh")
        let done = await Self.waitForAck(id, seconds: 8)
        if !done {
            var snap = WidgetStore.loadSnapshot()
            snap.refreshStatus = "Open OpenGriffies to refresh"
            WidgetStore.saveSnapshot(snap)
        }
        WidgetCenter.shared.reloadAllTimelines()
        return .result()
    }

    static func waitForAck(_ id: String, seconds: Double) async -> Bool {
        var waited = 0.0
        while waited < seconds {
            if WidgetStore.loadSnapshot().lastRequestId == id { return true }
            try? await Task.sleep(for: .seconds(0.4))
            waited += 0.4
        }
        return WidgetStore.loadSnapshot().lastRequestId == id
    }
}

/// Location button in the inbox widget. Asks the app to use the live GPS location.
struct WidgetLocationIntent: AppIntent {
    static var title: LocalizedStringResource = "Use live location"
    static var description = IntentDescription("Move your profiles to where the phone is now.")

    func perform() async throws -> some IntentResult {
        let id = WidgetStore.sendRequest("location")
        let done = await WidgetRefreshIntent.waitForAck(id, seconds: 12)
        if !done {
            var snap = WidgetStore.loadSnapshot()
            snap.locationStatus = "Open OpenGriffies to update location"
            WidgetStore.saveSnapshot(snap)
        }
        WidgetCenter.shared.reloadAllTimelines()
        return .result()
    }
}

/// Tap on the recap widget. Moves it to the next stat.
struct StatsNextIntent: AppIntent {
    static var title: LocalizedStringResource = "Next recap stat"
    static var description = IntentDescription("Show the next stat in the recap widget.")

    func perform() async throws -> some IntentResult {
        WidgetStore.advanceStatsStep()
        WidgetCenter.shared.reloadAllTimelines()
        return .result()
    }
}

// MARK: Widget edit options

/// Theme shown in the widget edit sheet. "Same as app setting" reads the choice from Accounts.
enum WidgetThemeOption: String, AppEnum {
    case app
    case cyan
    case pink
    case violet
    case lime
    case orange

    static var typeDisplayRepresentation: TypeDisplayRepresentation = "Theme"
    static var caseDisplayRepresentations: [WidgetThemeOption: DisplayRepresentation] = [
        .app: DisplayRepresentation(title: "Same as app setting"),
        .cyan: DisplayRepresentation(title: "Neon Cyan", subtitle: "Black and cyan neon"),
        .pink: DisplayRepresentation(title: "Neon Pink", subtitle: "Black and hot pink neon"),
        .violet: DisplayRepresentation(title: "Neon Violet", subtitle: "Black and violet neon"),
        .lime: DisplayRepresentation(title: "Neon Lime", subtitle: "Black and lime neon"),
        .orange: DisplayRepresentation(title: "Neon Orange", subtitle: "Black and orange neon"),
    ]

    func choice() -> WidgetThemeChoice? {
        switch self {
        case .app: return nil
        case .cyan: return .cyan
        case .pink: return .pink
        case .violet: return .violet
        case .lime: return .lime
        case .orange: return .orange
        }
    }
}

/// Shown when you touch and hold a widget and tap Edit Widget.
struct WidgetStyleIntent: WidgetConfigurationIntent {
    static var title: LocalizedStringResource = "Widget style"
    static var description = IntentDescription("Pick a theme for this widget.")

    @Parameter(title: "Theme", default: .app)
    var theme: WidgetThemeOption

    init() {}

    init(theme: WidgetThemeOption) {
        self.theme = theme
    }
}

/// The final look for one widget: its own theme pick, or the app setting when
/// set to "Same as app setting". Network logos follow the app setting.
struct WidgetStyle {
    let theme: WidgetThemeChoice
    let showLogos: Bool
    /// #RRGGBB when the app setting is a custom color.
    let customHex: String?

    init(_ intent: WidgetStyleIntent) {
        let defaults = WidgetStore.defaults
        if let chosen = intent.theme.choice() {
            theme = chosen
            customHex = nil
        } else {
            theme = WidgetStyleKeys.themeChoice(defaults)
            customHex = WidgetStyleKeys.customHex(defaults)
        }
        showLogos = WidgetStyleKeys.networkLogosOn(defaults)
    }

    init(theme: WidgetThemeChoice = .cyan, showLogos: Bool = true) {
        self.theme = theme
        self.showLogos = showLogos
        self.customHex = nil
    }
}
