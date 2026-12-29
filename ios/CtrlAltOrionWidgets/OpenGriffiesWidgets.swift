import WidgetKit
import SwiftUI

extension WidgetSnapshot {
    var hasContent: Bool { signedIn || !conversations.isEmpty }

    static let sample: WidgetSnapshot = {
        var snap = WidgetSnapshot()
        snap.signedIn = true
        snap.totalUnread = 3
        snap.messagerCount = 12
        snap.totalIncoming = 148
        snap.averageHeightCm = 178
        snap.topChatName = "Marco"
        snap.topChatCount = 42
        snap.totalChats = 6
        snap.totalMessages = 265
        snap.unreadChats = 2
        snap.averageAge = 31
        snap.youngestAge = 23
        snap.oldestAge = 44
        snap.grindrIncoming = 61
        snap.sniffiesIncoming = 87
        snap.topSharePercent = 28
        snap.tallestCm = 193
        snap.shortestCm = 165
        snap.breakdownLines = [
            WidgetStatLine(value: "62%", label: "of your messages are from Latino men"),
            WidgetStatLine(value: "4", label: "uncut guys messaged you"),
            WidgetStatLine(value: "3", label: "jocks messaged you"),
        ]
        snap.aiLines = [
            "12 hotties slid into your DMs",
            "Average height: tall drink of water",
            "Marco is your biggest fan",
            "148 messages and counting",
            "Someone is typing right now…",
            "Your inbox is serving today",
        ]
        snap.conversations = [
            WidgetChat(id: "s1", userId: "u1", source: "sniffies", name: "Marco", age: 29, avatarFile: nil, unread: 2, preview: "Hey, free tonight?", lastAt: Date(), mine: false, online: true),
            WidgetChat(id: "g1", userId: "g:2", source: "grindr", name: "Jay", age: 31, avatarFile: nil, unread: 1, preview: "You around?", lastAt: Date().addingTimeInterval(-600), mine: false, online: true),
            WidgetChat(id: "s2", userId: "u3", source: "sniffies", name: "Theo", age: nil, avatarFile: nil, unread: 0, preview: "haha yes", lastAt: Date().addingTimeInterval(-3600), mine: true, online: false),
        ]
        return snap
    }()
}

struct SnapshotEntry: TimelineEntry {
    let date: Date
    let snapshot: WidgetSnapshot
    let style: WidgetStyle
}

struct StatsEntry: TimelineEntry {
    let date: Date
    let snapshot: WidgetSnapshot
    let index: Int
    let style: WidgetStyle
}

struct SnapshotProvider: AppIntentTimelineProvider {
    func placeholder(in context: Context) -> SnapshotEntry {
        SnapshotEntry(date: Date(), snapshot: .sample, style: WidgetStyle())
    }

    func snapshot(for configuration: WidgetStyleIntent, in context: Context) async -> SnapshotEntry {
        let snap = WidgetStore.loadSnapshot()
        return SnapshotEntry(
            date: Date(),
            snapshot: snap.hasContent || !snap.conversations.isEmpty ? snap : .sample,
            style: WidgetStyle(configuration)
        )
    }

    func timeline(for configuration: WidgetStyleIntent, in context: Context) async -> Timeline<SnapshotEntry> {
        let entry = SnapshotEntry(date: Date(), snapshot: WidgetStore.loadSnapshot(), style: WidgetStyle(configuration))
        return Timeline(entries: [entry], policy: .after(Date().addingTimeInterval(15 * 60)))
    }
}

struct StatsProvider: AppIntentTimelineProvider {
    func placeholder(in context: Context) -> StatsEntry {
        StatsEntry(date: Date(), snapshot: .sample, index: 0, style: WidgetStyle())
    }

    func snapshot(for configuration: WidgetStyleIntent, in context: Context) async -> StatsEntry {
        let snap = WidgetStore.loadSnapshot()
        return StatsEntry(date: Date(), snapshot: snap.hasContent ? snap : .sample, index: 0, style: WidgetStyle(configuration))
    }

    func timeline(for configuration: WidgetStyleIntent, in context: Context) async -> Timeline<StatsEntry> {
        let snap = WidgetStore.loadSnapshot()
        let style = WidgetStyle(configuration)
        let count = max(StatsLines.items(snap).count, 1)
        let now = Date()
        let base = WidgetStore.statsStep()
        var entries: [StatsEntry] = []
        for step in 0..<12 {
            let date = now.addingTimeInterval(Double(step) * 6)
            entries.append(StatsEntry(date: date, snapshot: snap, index: (base + step) % count, style: style))
        }
        return Timeline(entries: entries, policy: .atEnd)
    }
}

struct LogoProvider: AppIntentTimelineProvider {
    func placeholder(in context: Context) -> SnapshotEntry {
        SnapshotEntry(date: Date(), snapshot: .sample, style: WidgetStyle())
    }

    func snapshot(for configuration: WidgetStyleIntent, in context: Context) async -> SnapshotEntry {
        SnapshotEntry(date: Date(), snapshot: WidgetStore.loadSnapshot(), style: WidgetStyle(configuration))
    }

    func timeline(for configuration: WidgetStyleIntent, in context: Context) async -> Timeline<SnapshotEntry> {
        let entry = SnapshotEntry(date: Date(), snapshot: WidgetStore.loadSnapshot(), style: WidgetStyle(configuration))
        return Timeline(entries: [entry], policy: .never)
    }
}

struct InboxWidget: Widget {
    var body: some WidgetConfiguration {
        AppIntentConfiguration(kind: "OpenGriffiesInboxWidget", intent: WidgetStyleIntent.self, provider: SnapshotProvider()) { entry in
            InboxWidgetView(snapshot: entry.snapshot, style: entry.style)
        }
        .configurationDisplayName("OpenGriffies Pro Inbox")
        .description("Your inbox, with refresh and live location buttons.")
        .supportedFamilies([.systemLarge])
    }
}

struct ChatsWidget: Widget {
    var body: some WidgetConfiguration {
        AppIntentConfiguration(kind: "OpenGriffiesChatsWidget", intent: WidgetStyleIntent.self, provider: SnapshotProvider()) { entry in
            ChatsWidgetView(snapshot: entry.snapshot, style: entry.style)
        }
        .configurationDisplayName("OpenGriffies Chats")
        .description("Your recent chats. Tap one to open it.")
        .supportedFamilies([.systemLarge])
    }
}

struct LogoWidget: Widget {
    var body: some WidgetConfiguration {
        AppIntentConfiguration(kind: "OpenGriffiesLogoWidget", intent: WidgetStyleIntent.self, provider: LogoProvider()) { entry in
            LogoWidgetView(style: entry.style)
                .widgetURL(URL(string: "opengriffies://home"))
        }
        .configurationDisplayName("FAG")
        .description("A bold little logo. Tap to open opengriffies.")
        .supportedFamilies([.systemSmall])
    }
}

struct StatsWidget: Widget {
    var body: some WidgetConfiguration {
        AppIntentConfiguration(kind: "OpenGriffiesStatsWidget", intent: WidgetStyleIntent.self, provider: StatsProvider()) { entry in
            StatsWidgetView(snapshot: entry.snapshot, index: entry.index, style: entry.style)
        }
        .configurationDisplayName("OpenGriffies Recap")
        .description("Fun stats from your chats. Changes through the day.")
        .supportedFamilies([.systemMedium, .systemLarge])
    }
}

@main
struct OpenGriffiesWidgets: WidgetBundle {
    var body: some Widget {
        InboxWidget()
        ChatsWidget()
        LogoWidget()
        StatsWidget()
    }
}
