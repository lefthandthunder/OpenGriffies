import SwiftUI

/// Grindr's Recent Views list. Full profiles open when tapped.
struct ViewsView: View {
    @EnvironmentObject private var model: AppModel
    @Environment(\.dismiss) private var dismiss
    @StateObject private var router = Router()

    private enum ScrollAnchor: Hashable { case top }

    private let columns = [GridItem(.adaptive(minimum: 104), spacing: 8)]

    var body: some View {
        NavigationStack(path: $router.path) {
            ScrollViewReader { proxy in
                ScrollView {
                    VStack(alignment: .leading, spacing: 16) {
                        if let warning = model.viewsWarning {
                            Text(warning)
                                .font(.footnote)
                                .foregroundStyle(Color.cbDanger)
                        }
                        if let views = model.grindrViews {
                            header(views)
                            if !views.unlocked.isEmpty {
                                unlocked(views.unlocked)
                            }
                            if !views.locked.isEmpty {
                                locked(views.locked)
                            }
                            if views.unlocked.isEmpty && views.locked.isEmpty {
                                Text("No views yet.")
                                    .font(.subheadline)
                                    .foregroundStyle(Color.cbMuted)
                            }
                        } else if model.loadingViews {
                            ProgressView()
                                .frame(maxWidth: .infinity)
                                .padding(.top, 40)
                        } else {
                            Text("Sign in to Grindr to see recent views.")
                                .font(.subheadline)
                                .foregroundStyle(Color.cbMuted)
                        }
                    }
                    .padding()
                    .id(ScrollAnchor.top)
                }
                .background(Color.cbBackground)
                .refreshable { await model.refreshGrindrViews(force: true) }
                .navigationTitle("Recent views")
                .inlineTitle()
                .routeDestinations()
                .toolbar {
                    if router.path.isEmpty, let views = model.grindrViews, views.unlocked.count + views.locked.count > 12 {
                        ToolbarItem(placement: .primaryAction) {
                            Button("Scroll to top of recent views", systemImage: "arrow.up.to.line") {
                                proxy.scrollTo(ScrollAnchor.top, anchor: .top)
                            }
                            .keyboardShortcut(.upArrow, modifiers: [.command, .shift])
                        }
                    }
                    ToolbarItem(placement: .primaryAction) {
                        Button("Done") { dismiss() }
                    }
                }
            }
        }
        .environmentObject(router)
        .task { await model.refreshGrindrViews() }
    }

    private func header(_ views: GrindrViews) -> some View {
        Text("\(views.total) \(views.total == 1 ? "person viewed" : "people viewed") your Grindr profile in the last 7 days.")
            .font(.subheadline.bold())
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding()
            .background(Color.cbCard, in: RoundedRectangle(cornerRadius: 14))
    }

    private func unlocked(_ viewers: [ProfileViewer]) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Viewed you").font(.headline)
            ForEach(viewers) { viewer in
                Button {
                    router.openProfile(card(for: viewer))
                } label: {
                    HStack(spacing: 12) {
                        RemoteImage(urls: viewer.photo, eyeSize: 22)
                            .frame(width: 56, height: 56)
                            .clipShape(Circle())
                            .overlay(Circle().stroke(Color.cbGrindr, lineWidth: 2))
                        VStack(alignment: .leading, spacing: 3) {
                            Text(title(viewer)).font(.headline).lineLimit(1).onlineGlow(viewer.online)
                            if let count = viewer.viewedCount, count > 1 {
                                Text("Viewed you \(count >= 3 ? "3+" : "\(count)") times")
                                    .font(.caption)
                                    .foregroundStyle(Color.cbMuted)
                            } else {
                                Text("Viewed you")
                                    .font(.caption)
                                    .foregroundStyle(Color.cbMuted)
                            }
                            if let miles = Units.miles(viewer.distanceMiles) {
                                Text(miles).font(.caption).foregroundStyle(Color.cbMuted)
                            }
                        }
                        Spacer()
                        Image(systemName: "chevron.right")
                            .font(.footnote.weight(.semibold))
                            .foregroundStyle(Color.cbMuted)
                    }
                    .padding(12)
                    .background(Color.cbCard, in: RoundedRectangle(cornerRadius: 14))
                    .contentShape(RoundedRectangle(cornerRadius: 14))
                }
                .buttonStyle(.plain)
            }
        }
    }

    private func locked(_ viewers: [ProfileViewer]) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("More viewers").font(.headline)
                Spacer()
                Text("\(viewers.count)")
                    .font(.caption.bold())
                    .foregroundStyle(Color.cbMuted)
            }
            LazyVGrid(columns: columns, spacing: 8) {
                ForEach(viewers) { viewer in
                    ZStack(alignment: .topTrailing) {
                        if viewer.photo.isEmpty {
                            Color.cbCard
                        } else {
                            RemoteImage(urls: viewer.photo, privacy: false)
                        }
                        Image(systemName: "lock.fill")
                            .font(.caption.bold())
                            .foregroundStyle(.white)
                            .padding(6)
                            .background(Color.black.opacity(0.65), in: Circle())
                            .padding(6)
                    }
                    .aspectRatio(1, contentMode: .fit)
                    .clipShape(RoundedRectangle(cornerRadius: 12))
                    .overlay(RoundedRectangle(cornerRadius: 12).stroke(Color.cbLine))
                    .accessibilityLabel("Viewer photo")
                }
            }
        }
    }

    private func title(_ viewer: ProfileViewer) -> String {
        let parts = [viewer.name.isEmpty ? nil : viewer.name, viewer.age.map(String.init)].compactMap { $0 }
        return parts.joined(separator: ", ").ifEmpty("Grindr user")
    }

    private func card(for viewer: ProfileViewer) -> Card {
        Card(
            id: viewer.id,
            source: .grindr,
            name: viewer.name,
            age: viewer.age,
            distanceMiles: viewer.distanceMiles,
            online: viewer.online,
            photo: viewer.photo,
            blurb: "",
            conversationId: nil,
            unread: 0
        )
    }
}
