import SwiftUI
import WidgetKit
import UIKit

extension Color {
    static let wInk = Color(red: 0.08, green: 0.06, blue: 0.12)
    static let wOnline = Color(red: 0.24, green: 0.90, blue: 0.44)
    static let wGrindr = Color(red: 1.0, green: 0.48, blue: 0.0)
    static let wSniffies = Color(red: 0.25, green: 0.78, blue: 1.0)

    // Masculine theme colours.
    static let steelDark = Color(red: 0.08, green: 0.10, blue: 0.13)
    static let steelMid = Color(red: 0.15, green: 0.19, blue: 0.24)
    static let steelBlue = Color(red: 0.49, green: 0.77, blue: 0.95)
    static let steelSilver = Color(red: 0.84, green: 0.88, blue: 0.92)

    static let tacticalBlack = Color(red: 0.055, green: 0.065, blue: 0.05)
    static let tacticalOlive = Color(red: 0.23, green: 0.27, blue: 0.16)
    static let tacticalGreen = Color(red: 0.58, green: 0.65, blue: 0.38)
    static let tacticalSand = Color(red: 0.80, green: 0.74, blue: 0.56)
    static let tacticalText = Color(red: 0.95, green: 0.94, blue: 0.89)

    static let leatherDark = Color(red: 0.11, green: 0.07, blue: 0.05)
    static let leatherMid = Color(red: 0.23, green: 0.14, blue: 0.09)
    static let leatherTan = Color(red: 0.82, green: 0.58, blue: 0.32)
    static let leatherCream = Color(red: 0.96, green: 0.92, blue: 0.85)
    static let leatherText = Color(red: 0.97, green: 0.93, blue: 0.86)

    static let crimsonBlack = Color(red: 0.06, green: 0.045, blue: 0.045)
    static let crimsonDark = Color(red: 0.22, green: 0.05, blue: 0.07)
    static let crimsonRed = Color(red: 0.88, green: 0.22, blue: 0.22)
    static let crimsonSilver = Color(red: 0.80, green: 0.81, blue: 0.84)
}

// MARK: Palette

struct WidgetPalette {
    let style: WidgetStyle

    var theme: WidgetThemeChoice { style.theme }
    var showLogos: Bool { style.showLogos }

    var design: Font.Design {
        switch theme {
        case .steel, .crimson: return .default
        case .tactical: return .monospaced
        case .leather: return .serif
        }
    }

    func font(_ size: CGFloat, _ weight: Font.Weight = .heavy) -> Font {
        .system(size: size, weight: weight, design: design)
    }

    var text: Color {
        switch theme {
        case .steel: return .white
        case .tactical: return .tacticalText
        case .leather: return .leatherText
        case .crimson: return .white
        }
    }

    var subtext: Color {
        text.opacity(0.68)
    }

    var accent: Color {
        switch theme {
        case .steel: return .steelBlue
        case .tactical: return .tacticalGreen
        case .leather: return .leatherTan
        case .crimson: return .crimsonRed
        }
    }

    var onAccent: Color {
        switch theme {
        case .steel: return .steelDark
        case .tactical: return .tacticalBlack
        case .leather: return .leatherDark
        case .crimson: return .white
        }
    }

    var accent2: Color {
        switch theme {
        case .steel: return .steelSilver
        case .tactical: return .tacticalSand
        case .leather: return .leatherCream
        case .crimson: return .crimsonSilver
        }
    }

    var onAccent2: Color {
        switch theme {
        case .steel: return .steelDark
        case .tactical: return .tacticalBlack
        case .leather: return .leatherDark
        case .crimson: return .crimsonBlack
        }
    }

    var cardFill: Color {
        switch theme {
        case .steel: return .white.opacity(0.055)
        case .tactical: return .white.opacity(0.045)
        case .leather: return .leatherTan.opacity(0.10)
        case .crimson: return .white.opacity(0.05)
        }
    }

    var cardStroke: Color {
        switch theme {
        case .steel: return .white.opacity(0.08)
        case .tactical: return .tacticalGreen.opacity(0.25)
        case .leather: return .leatherTan.opacity(0.22)
        case .crimson: return .crimsonRed.opacity(0.22)
        }
    }

    var logoInk: Color {
        switch theme {
        case .steel: return .steelDark
        case .tactical: return .tacticalBlack
        case .leather: return .leatherDark
        case .crimson: return .crimsonRed
        }
    }

    func sourceColor(_ raw: String) -> Color {
        raw == "grindr" ? .wGrindr : .wSniffies
    }

    func sourceLabel(_ raw: String) -> String {
        raw == "grindr" ? "Grindr" : "Sniffies"
    }
}

// MARK: Backgrounds

struct ThemeBackground: View {
    let theme: WidgetThemeChoice

    var body: some View {
        switch theme {
        case .steel:
            ZStack {
                LinearGradient(colors: [Color.steelDark, Color.steelMid, Color.steelDark],
                               startPoint: .topLeading, endPoint: .bottomTrailing)
                // Brushed metal bands.
                GeometryReader { geo in
                    Path { path in
                        var x: CGFloat = -geo.size.height
                        while x < geo.size.width + geo.size.height {
                            path.move(to: CGPoint(x: x, y: geo.size.height))
                            path.addLine(to: CGPoint(x: x + geo.size.height, y: 0))
                            x += 46
                        }
                    }
                    .stroke(Color.white.opacity(0.035), lineWidth: 10)
                }
                LinearGradient(colors: [Color.steelBlue.opacity(0.18), .clear],
                               startPoint: .topTrailing, endPoint: .center)
            }
        case .tactical:
            ZStack {
                LinearGradient(colors: [Color.tacticalBlack, Color.tacticalOlive.opacity(0.55), Color.tacticalBlack],
                               startPoint: .top, endPoint: .bottom)
                GeometryReader { geo in
                    Path { path in
                        var y: CGFloat = 18
                        while y < geo.size.height {
                            path.move(to: CGPoint(x: 0, y: y))
                            path.addLine(to: CGPoint(x: geo.size.width, y: y))
                            y += 18
                        }
                    }
                    .stroke(Color.tacticalGreen.opacity(0.055), lineWidth: 1)
                }
            }
        case .leather:
            ZStack {
                LinearGradient(colors: [Color.leatherDark, Color.leatherMid, Color.leatherDark],
                               startPoint: .topLeading, endPoint: .bottomTrailing)
                RadialGradient(colors: [Color.leatherTan.opacity(0.16), .clear],
                               center: .topLeading, startRadius: 10, endRadius: 250)
            }
        case .crimson:
            ZStack {
                LinearGradient(colors: [Color.crimsonBlack, Color.crimsonDark, Color.crimsonBlack],
                               startPoint: .topLeading, endPoint: .bottomTrailing)
                RadialGradient(colors: [Color.crimsonRed.opacity(0.28), .clear],
                               center: .bottomTrailing, startRadius: 10, endRadius: 230)
            }
        }
    }
}

// MARK: Shared pieces

struct WidgetAvatar: View {
    let chat: WidgetChat
    let side: CGFloat
    let palette: WidgetPalette

    var body: some View {
        ZStack {
            palette.text.opacity(0.10)
            if let file = chat.avatarFile,
               let url = WidgetStore.avatarURL(file),
               let image = UIImage(contentsOfFile: url.path) {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFill()
            } else {
                Text(initial)
                    .font(.system(size: side * 0.42, weight: .bold, design: palette.design))
                    .foregroundStyle(palette.text)
            }
        }
        .frame(width: side, height: side)
        .clipShape(RoundedRectangle(cornerRadius: side * 0.26, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: side * 0.26, style: .continuous)
                .stroke(palette.text.opacity(0.20), lineWidth: 1.5)
        )
    }

    private var initial: String {
        let letter = chat.name.trimmingCharacters(in: .whitespaces).first
        return letter.map { String($0).uppercased() } ?? "?"
    }
}

/// Tiny Sniffies or Grindr logo, or plain small text when logos are off.
struct NetworkBadge: View {
    let source: String
    let palette: WidgetPalette

    var body: some View {
        if palette.showLogos {
            Image(source == "grindr" ? "LogoGrindr" : "LogoSniffies")
                .resizable()
                .interpolation(.high)
                .scaledToFit()
                .frame(width: 10, height: 10)
                .padding(2)
                .background(Color.black.opacity(0.35), in: Circle())
                .accessibilityLabel(palette.sourceLabel(source))
        } else {
            Text(palette.sourceLabel(source))
                .font(.system(size: 8, weight: .semibold, design: .default))
                .foregroundStyle(palette.subtext)
        }
    }
}

extension View {
    /// Light green glow around a name when that person is online.
    func widgetOnlineGlow(_ online: Bool) -> some View {
        self
            .shadow(color: online ? Color.wOnline.opacity(0.95) : .clear, radius: online ? 4 : 0)
            .shadow(color: online ? Color.wOnline.opacity(0.40) : .clear, radius: online ? 8 : 0)
    }
}

// MARK: Inbox

struct InboxWidgetView: View {
    let snapshot: WidgetSnapshot
    let style: WidgetStyle
    private var palette: WidgetPalette { WidgetPalette(style: style) }

    var body: some View {
        VStack(alignment: .leading, spacing: 9) {
            header
            if snapshot.conversations.isEmpty {
                VStack(alignment: .leading, spacing: 4) {
                    Text("No chats yet")
                        .font(palette.font(17, .bold))
                        .foregroundStyle(palette.text)
                    Text(snapshot.signedIn ? "Your inbox is quiet. Go make someone's day." : "Open OpenGriffies and sign in to see your inbox.")
                        .font(palette.font(12, .medium))
                        .foregroundStyle(palette.subtext)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
            } else {
                VStack(spacing: 6) {
                    ForEach(snapshot.conversations.prefix(4)) { chat in
                        if let link = chat.deepLink {
                            Link(destination: link) { InboxRow(chat: chat, palette: palette) }
                        } else {
                            InboxRow(chat: chat, palette: palette)
                        }
                    }
                }
                Spacer(minLength: 0)
            }
            footer
        }
        .padding(14)
        .containerBackground(for: .widget) { ThemeBackground(theme: style.theme) }
    }

    private var header: some View {
        HStack(alignment: .center, spacing: 6) {
            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: 6) {
                    Text("OpenGriffies")
                        .font(palette.font(27, .black))
                        .foregroundStyle(palette.text)
                    Text("PRO")
                        .font(.system(size: 9, weight: .black, design: .default))
                        .tracking(1)
                        .foregroundStyle(palette.onAccent)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 3)
                        .background(palette.accent, in: RoundedRectangle(cornerRadius: 4, style: .continuous))
                }
                Text("\(snapshot.totalUnread) UNREAD · \(snapshot.messagerCount) PEOPLE")
                    .font(.system(size: 10, weight: .semibold, design: .default))
                    .tracking(1.0)
                    .foregroundStyle(palette.accent2)
            }
            Spacer(minLength: 4)
            VStack(spacing: 6) {
                Button(intent: WidgetLocationIntent()) {
                    Image(systemName: "location.fill")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundStyle(palette.onAccent2)
                        .frame(width: 28, height: 28)
                        .background(palette.accent2, in: Circle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Use live location")
                Button(intent: WidgetRefreshIntent()) {
                    Image(systemName: "arrow.clockwise")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundStyle(palette.onAccent)
                        .frame(width: 28, height: 28)
                        .background(palette.accent, in: Circle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Refresh chats")
            }
        }
    }

    private var footer: some View {
        HStack(spacing: 6) {
            if snapshot.locationMode == "live" {
                Image(systemName: "location.fill")
                    .font(.system(size: 9, weight: .bold))
                    .foregroundStyle(palette.accent2)
                Text("LIVE")
                    .font(.system(size: 9, weight: .bold, design: .default))
                    .foregroundStyle(palette.accent2)
            }
            Text(statusLine)
                .font(.system(size: 10, weight: .medium, design: .default))
                .foregroundStyle(palette.subtext)
                .lineLimit(1)
            Spacer(minLength: 0)
        }
    }

    private var statusLine: String {
        if !snapshot.locationStatus.isEmpty { return snapshot.locationStatus }
        if !snapshot.refreshStatus.isEmpty { return snapshot.refreshStatus }
        return "Updated \(Self.time(snapshot.updatedAt))"
    }

    static func time(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.timeStyle = .short
        formatter.dateStyle = .none
        return formatter.string(from: date)
    }
}

struct InboxRow: View {
    let chat: WidgetChat
    let palette: WidgetPalette

    var body: some View {
        HStack(spacing: 9) {
            WidgetAvatar(chat: chat, side: 38, palette: palette)
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 5) {
                    NetworkBadge(source: chat.source, palette: palette)
                    Text(chat.title)
                        .font(palette.font(14, .bold))
                        .foregroundStyle(palette.text)
                        .lineLimit(1)
                        .widgetOnlineGlow(chat.online)
                    Spacer(minLength: 2)
                    if chat.unread > 0 {
                        Text("\(chat.unread)")
                            .font(.system(size: 10, weight: .black, design: .default))
                            .foregroundStyle(palette.onAccent)
                            .frame(minWidth: 18)
                            .padding(.vertical, 2)
                            .background(palette.accent, in: Capsule())
                    }
                }
                HStack(spacing: 5) {
                    Text((chat.mine ? "You: " : "") + (chat.preview.isEmpty ? "…" : chat.preview))
                        .font(palette.font(11, .regular))
                        .foregroundStyle(palette.subtext)
                        .lineLimit(1)
                    Spacer(minLength: 2)
                }
            }
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 5)
        .background(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(palette.cardFill)
                .overlay(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .stroke(palette.cardStroke, lineWidth: 1)
                )
        )
    }
}

// MARK: Chats

struct ChatsWidgetView: View {
    let snapshot: WidgetSnapshot
    let style: WidgetStyle
    private var palette: WidgetPalette { WidgetPalette(style: style) }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .center) {
                Text("Chats")
                    .font(palette.font(26, .black))
                    .foregroundStyle(palette.text)
                Spacer()
                if snapshot.totalUnread > 0 {
                    Text("\(snapshot.totalUnread) NEW")
                        .font(.system(size: 10, weight: .black, design: .default))
                        .tracking(0.5)
                        .foregroundStyle(palette.onAccent2)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(palette.accent2, in: Capsule())
                }
            }
            if snapshot.conversations.isEmpty {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Nothing here yet")
                        .font(palette.font(17, .bold))
                        .foregroundStyle(palette.text)
                    Text(snapshot.signedIn ? "New chats will show up here." : "Open OpenGriffies and sign in.")
                        .font(palette.font(12, .medium))
                        .foregroundStyle(palette.subtext)
                }
                Spacer()
            } else {
                VStack(spacing: 7) {
                    ForEach(snapshot.conversations.prefix(5)) { chat in
                        if let link = chat.deepLink {
                            Link(destination: link) { ChatRow(chat: chat, palette: palette) }
                        } else {
                            ChatRow(chat: chat, palette: palette)
                        }
                    }
                }
                Spacer(minLength: 0)
            }
        }
        .padding(15)
        .containerBackground(for: .widget) { ThemeBackground(theme: style.theme) }
    }
}

struct ChatRow: View {
    let chat: WidgetChat
    let palette: WidgetPalette

    var body: some View {
        HStack(spacing: 10) {
            WidgetAvatar(chat: chat, side: 44, palette: palette)
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 5) {
                    NetworkBadge(source: chat.source, palette: palette)
                    Text(chat.title)
                        .font(palette.font(15, .bold))
                        .foregroundStyle(palette.text)
                        .lineLimit(1)
                        .widgetOnlineGlow(chat.online)
                    Spacer(minLength: 2)
                    if let at = chat.lastAt {
                        Text(at, style: .relative)
                            .font(.system(size: 10, weight: .medium, design: .default))
                            .foregroundStyle(palette.subtext)
                            .lineLimit(1)
                    }
                }
                HStack(spacing: 5) {
                    Text((chat.mine ? "You: " : "") + (chat.preview.isEmpty ? "…" : chat.preview))
                        .font(palette.font(12, .regular))
                        .foregroundStyle(chat.unread > 0 ? palette.text.opacity(0.95) : palette.subtext)
                        .lineLimit(1)
                    Spacer(minLength: 2)
                    if chat.unread > 0 {
                        Text("\(chat.unread)")
                            .font(.system(size: 10, weight: .black, design: .default))
                            .foregroundStyle(palette.onAccent)
                            .frame(minWidth: 18)
                            .padding(.vertical, 2)
                            .background(palette.accent, in: Capsule())
                    }
                }
            }
        }
        .padding(.horizontal, 9)
        .padding(.vertical, 6)
        .background(
            RoundedRectangle(cornerRadius: 15, style: .continuous)
                .fill(palette.cardFill)
                .overlay(
                    RoundedRectangle(cornerRadius: 15, style: .continuous)
                        .stroke(palette.cardStroke, lineWidth: 1)
                )
        )
    }
}

// MARK: Logo

struct HollowWord: View {
    let text: String
    let size: CGFloat
    let palette: WidgetPalette

    var body: some View {
        ZStack {
            ForEach(0..<16, id: \.self) { step in
                let angle = Double(step) / 16.0 * 2.0 * Double.pi
                Text(text)
                    .font(.system(size: size, weight: .black, design: palette.design))
                    .foregroundStyle(palette.accent)
                    .offset(x: 2.6 * cos(angle), y: 2.6 * sin(angle))
            }
            Text(text)
                .font(.system(size: size, weight: .black, design: palette.design))
                .foregroundStyle(palette.logoInk)
        }
    }
}

struct LogoWidgetView: View {
    let style: WidgetStyle
    private var palette: WidgetPalette { WidgetPalette(style: style) }

    var body: some View {
        ZStack {
            ThemeBackground(theme: style.theme)
            VStack(spacing: 4) {
                HollowWord(text: "FAG", size: 56, palette: palette)
                    .minimumScaleFactor(0.5)
                    .lineLimit(1)
                Text("OpenGriffies")
                    .font(palette.font(12, .black))
                    .foregroundStyle(palette.onAccent)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 3)
                    .background(palette.accent, in: Capsule())
            }
        }
        .containerBackground(for: .widget) { ThemeBackground(theme: style.theme) }
    }
}

// MARK: Stats

struct StatItem: Hashable {
    let value: String
    let label: String
}

enum StatsLines {
    static func items(_ snapshot: WidgetSnapshot) -> [StatItem] {
        var items: [StatItem] = []

        if snapshot.totalChats > 0 {
            items.append(StatItem(value: "\(snapshot.totalChats)", label: snapshot.totalChats == 1 ? "chat on the go" : "chats on the go"))
        }
        if snapshot.unreadChats > 0 {
            items.append(StatItem(value: "\(snapshot.unreadChats)", label: snapshot.unreadChats == 1 ? "chat waiting on you" : "chats waiting on you"))
        }
        if snapshot.messagerCount > 0 {
            items.append(StatItem(value: "\(snapshot.messagerCount)", label: snapshot.messagerCount == 1 ? "person messaged you" : "people messaged you"))
        }
        if snapshot.totalIncoming > 0 {
            items.append(StatItem(value: "\(snapshot.totalIncoming)", label: "messages from them"))
        }
        let outgoing = max(snapshot.totalMessages - snapshot.totalIncoming, 0)
        if outgoing > 0 {
            items.append(StatItem(value: "\(outgoing)", label: "messages you sent back"))
        }
        if snapshot.totalMessages > 0, snapshot.totalIncoming > 0 {
            let ratio = Double(snapshot.totalIncoming) / Double(snapshot.totalIncoming + outgoing)
            if ratio >= 0.62 {
                items.append(StatItem(value: "\(Int((ratio * 100).rounded()))%", label: "of the chat is them chasing you"))
            } else if ratio <= 0.38 {
                items.append(StatItem(value: "\(Int(((1 - ratio) * 100).rounded()))%", label: "of the chat is you doing the chasing"))
            } else {
                items.append(StatItem(value: "\(Int((ratio * 100).rounded()))%", label: "them, the rest is you. Balanced."))
            }
        }
        for line in snapshot.breakdownLines {
            items.append(StatItem(value: line.value, label: line.label))
        }
        if let cm = snapshot.averageHeightCm, cm > 0 {
            items.append(StatItem(value: Units.height(cm: cm), label: "average height in your DMs"))
        }
        if let tall = snapshot.tallestCm, tall > 0 {
            items.append(StatItem(value: Units.height(cm: Double(tall)), label: "the tallest one so far"))
        }
        if let short = snapshot.shortestCm, short > 0 {
            items.append(StatItem(value: Units.height(cm: Double(short)), label: "the shortest one so far"))
        }
        if let age = snapshot.averageAge, age > 0 {
            items.append(StatItem(value: "\(Int(age.rounded()))", label: "average age sliding in"))
        }
        if let young = snapshot.youngestAge, let old = snapshot.oldestAge, old > young {
            items.append(StatItem(value: "\(young)–\(old)", label: "age range in your inbox"))
        }
        if snapshot.grindrIncoming > 0 || snapshot.sniffiesIncoming > 0 {
            items.append(StatItem(value: "\(snapshot.grindrIncoming)", label: "messages from Grindr"))
            items.append(StatItem(value: "\(snapshot.sniffiesIncoming)", label: "messages from Sniffies"))
        }
        if snapshot.topChatCount > 0 {
            items.append(StatItem(value: "\(snapshot.topChatCount)", label: "messages from \(snapshot.topChatName)"))
        }
        if snapshot.topSharePercent > 0 {
            items.append(StatItem(value: "\(snapshot.topSharePercent)%", label: "of your messages come from \(snapshot.topChatName)"))
        }
        for line in snapshot.aiLines where !line.isEmpty {
            items.append(StatItem(value: "✨", label: line))
        }
        if items.isEmpty {
            items.append(StatItem(value: "👀", label: "Open OpenGriffies and chat to fill this up"))
        }
        return dailyShuffle(items)
    }

    /// Shuffle with a seed that changes each day, so the recap feels fresh.
    private static func dailyShuffle(_ items: [StatItem]) -> [StatItem] {
        let day = Int(Date().timeIntervalSince1970 / 86_400)
        var rng = SeededRNG(seed: UInt64(day) &* 0x9E3779B97F4A7C15 &+ 17)
        return items.shuffled(using: &rng)
    }
}

struct SeededRNG: RandomNumberGenerator {
    private var state: UInt64

    init(seed: UInt64) {
        state = seed == 0 ? 0x9E3779B97F4A7C15 : seed
    }

    mutating func next() -> UInt64 {
        state &+= 0x9E3779B97F4A7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58476D1CE4E5B9
        z = (z ^ (z >> 27)) &* 0x94D049BB133111EB
        return z ^ (z >> 31)
    }
}

struct StatsWidgetView: View {
    let snapshot: WidgetSnapshot
    let index: Int
    let style: WidgetStyle
    private var palette: WidgetPalette { WidgetPalette(style: style) }

    @Environment(\.widgetFamily) private var family

    var body: some View {
        let items = StatsLines.items(snapshot)
        let current = items[index % max(items.count, 1)]
        Button(intent: StatsNextIntent()) {
            Group {
                if family == .systemMedium {
                    medium(current: current, items: items)
                } else {
                    large(current: current, items: items)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .buttonStyle(.plain)
        .containerBackground(for: .widget) { ThemeBackground(theme: style.theme) }
    }

    private func medium(current: StatItem, items: [StatItem]) -> some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 3) {
                Text("YOUR RECAP")
                    .font(.system(size: 10, weight: .bold, design: .default))
                    .tracking(1.4)
                    .foregroundStyle(palette.accent2)
                Text(current.value)
                    .font(palette.font(current.value.count > 4 ? 32 : 46, .black))
                    .foregroundStyle(palette.text)
                    .minimumScaleFactor(0.5)
                    .lineLimit(1)
                Text(current.label)
                    .font(palette.font(14, .bold))
                    .foregroundStyle(palette.text.opacity(0.94))
                    .lineLimit(2)
                    .minimumScaleFactor(0.7)
            }
            Spacer(minLength: 0)
            VStack(alignment: .trailing, spacing: 7) {
                Text("OpenGriffies")
                    .font(palette.font(14, .black))
                    .foregroundStyle(palette.text)
                pageDots(count: items.count)
                HStack(spacing: 3) {
                    Text("TAP FOR NEXT")
                        .font(.system(size: 7.5, weight: .bold, design: .default))
                        .tracking(0.6)
                    Image(systemName: "chevron.right")
                        .font(.system(size: 7, weight: .bold))
                }
                .foregroundStyle(palette.subtext)
            }
        }
        .padding(15)
    }

    private func large(current: StatItem, items: [StatItem]) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .center) {
                Text("YOUR RECAP")
                    .font(.system(size: 11, weight: .bold, design: .default))
                    .tracking(1.4)
                    .foregroundStyle(palette.accent2)
                Spacer()
                HStack(spacing: 3) {
                    Text("TAP FOR NEXT")
                        .font(.system(size: 8, weight: .bold, design: .default))
                        .tracking(0.6)
                    Image(systemName: "chevron.right")
                        .font(.system(size: 8, weight: .bold))
                }
                .foregroundStyle(palette.subtext)
            }
            VStack(alignment: .leading, spacing: 2) {
                Text(current.value)
                    .font(palette.font(current.value.count > 4 ? 30 : 54, .black))
                    .foregroundStyle(palette.text)
                    .minimumScaleFactor(0.55)
                    .lineLimit(1)
                Text(current.label)
                    .font(palette.font(17, .bold))
                    .foregroundStyle(palette.text.opacity(0.95))
                    .lineLimit(2)
                    .minimumScaleFactor(0.75)
            }
            Spacer(minLength: 4)
            if items.count > 1 {
                VStack(spacing: 5) {
                    ForEach(1..<min(items.count, 3), id: \.self) { offset in
                        let next = items[(index + offset) % items.count]
                        HStack(spacing: 6) {
                            Text(next.value)
                                .font(palette.font(12, .bold))
                                .foregroundStyle(palette.accent2)
                                .lineLimit(1)
                            Text(next.label)
                                .font(palette.font(11, .regular))
                                .foregroundStyle(palette.subtext)
                                .lineLimit(1)
                            Spacer(minLength: 0)
                        }
                        .padding(.horizontal, 9)
                        .padding(.vertical, 4)
                        .background(palette.cardFill, in: Capsule())
                    }
                }
            }
            pageDots(count: items.count)
        }
        .padding(15)
    }

    private func pageDots(count: Int) -> some View {
        HStack(spacing: 4) {
            ForEach(0..<min(count, 8), id: \.self) { dot in
                Circle()
                    .fill(dot == index % max(count, 1) ? palette.accent : palette.text.opacity(0.25))
                    .frame(width: 5, height: 5)
            }
        }
    }
}
