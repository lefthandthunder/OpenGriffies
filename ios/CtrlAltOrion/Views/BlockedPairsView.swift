import SwiftUI

/// Sniffies blocked pairs: the linked accounts list the blocked UIDs, and the
/// anonymous profile or any linked account that can still see the person pulls
/// profile info. Tap a loaded row to open the full profile.
struct BlockedPairsView: View {
    @EnvironmentObject private var model: AppModel
    @State private var showSetup = false
    @State private var started = false
    @StateObject private var sheetRouter = Router()
    @State private var openCard: Card?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                Text("People in your Sniffies blocked pairs. Profile info is pulled with the anonymous profile or any linked account that can still see it. Tap a profile to open it.")
                    .font(.footnote)
                    .foregroundStyle(Color.cbMuted)

                if model.sniffiesAccounts.isEmpty {
                    Text("Sign in to your Sniffies account to see blocked pairs.")
                        .font(.subheadline)
                        .foregroundStyle(Color.cbMuted)
                } else if !model.hasAnonymousBurner {
                    Button {
                        showSetup = true
                    } label: {
                        Label("Create anonymous burner", systemImage: "person.crop.circle.badge.plus")
                    }
                    .buttonStyle(.borderedProminent)
                    .foregroundStyle(Color.cbInk)
                }

                if let warning = model.blockedPairsWarning {
                    Text(warning)
                        .font(.footnote)
                        .foregroundStyle(Color.cbDanger)
                }

                if model.blockedPairsLoading && model.blockedPairs.isEmpty {
                    ProgressView()
                        .frame(maxWidth: .infinity)
                        .padding(.top, 30)
                } else if model.blockedPairs.isEmpty && !model.blockedPairsLoading && !model.sniffiesAccounts.isEmpty {
                    Text("No blocked pairs. Pull down to refresh.")
                        .font(.subheadline)
                        .foregroundStyle(Color.cbMuted)
                } else {
                    LazyVStack(spacing: 10) {
                        ForEach(model.blockedPairs) { item in
                            row(item)
                        }
                    }
                }
            }
            .padding()
        }
        .background(Color.cbBackground)
        .navigationTitle("Blocked pairs")
        .inlineTitle()
        .refreshable { await model.loadBlockedPairs() }
        .task {
            if !started {
                started = true
                await model.loadBlockedPairs()
            }
        }
        .sheet(isPresented: $showSetup) {
            AnonymousSetupView(
                onCookies: { cookies in
                    showSetup = false
                    Task {
                        do {
                            try await model.saveAnonymousBurner(cookies: cookies)
                            await model.loadBlockedPairs()
                        } catch {
                            model.notice = error.localizedDescription
                        }
                    }
                },
                onClose: { showSetup = false }
            )
        }
        .sheet(item: $openCard) { card in
            NavigationStack {
                ProfileView(card: card)
                    .routeDestinations()
                    .toolbar {
                        ToolbarItem(placement: .cancellationAction) {
                            Button("Close") { openCard = nil }
                        }
                    }
            }
            .environmentObject(sheetRouter)
        }
    }

    @ViewBuilder private func row(_ item: BlockedPairProfile) -> some View {
        if let profile = item.profile {
            Button {
                sheetRouter.path = []
                openCard = model.cardForBlockedPair(item)
            } label: {
                HStack(alignment: .top, spacing: 12) {
                    RemoteImage(urls: profile.photos.first ?? [], eyeSize: 22, seed: item.userId)
                        .frame(width: 64, height: 64)
                        .clipShape(Circle())
                        .overlay(Circle().stroke(model.accountColor(item.accountKey), lineWidth: 2))
                    VStack(alignment: .leading, spacing: 3) {
                        HStack(spacing: 6) {
                            Text(profileTitle(profile))
                                .font(.headline)
                                .lineLimit(1)
                                .onlineGlow(profile.online)
                            SourceTag(source: .sniffies, tint: model.accountColor(item.accountKey))
                        }
                        Text("UID \(item.userId)")
                            .font(.caption.monospaced())
                            .foregroundStyle(Color.cbMuted)
                            .textSelection(.enabled)
                        if !profile.neighborhood.isEmpty {
                            Text(profile.neighborhood)
                                .font(.caption)
                                .foregroundStyle(Color.cbMuted)
                        }
                        if let miles = Units.miles(profile.distanceMiles) {
                            Text(miles)
                                .font(.caption)
                                .foregroundStyle(Color.cbMuted)
                        }
                        if !profile.blurb.isEmpty {
                            Text(profile.blurb)
                                .font(.footnote)
                                .foregroundStyle(Color.cbText)
                                .lineLimit(3)
                        }
                        Text("Open profile")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(model.accountColor(item.accountKey))
                    }
                    Spacer(minLength: 0)
                    Image(systemName: "chevron.right")
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(Color.cbMuted)
                        .padding(.top, 4)
                }
                .padding(12)
                .background(Color.cbCard, in: RoundedRectangle(cornerRadius: 14))
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Open profile for \(profileTitle(profile))")
        } else {
            VStack(alignment: .leading, spacing: 4) {
                Text("UID \(item.userId)")
                    .font(.subheadline.monospaced())
                    .textSelection(.enabled)
                Text(item.error ?? "Profile info could not be loaded.")
                    .font(.footnote)
                    .foregroundStyle(Color.cbDanger)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(12)
            .background(Color.cbCard, in: RoundedRectangle(cornerRadius: 14))
        }
    }

    private func profileTitle(_ profile: Profile) -> String {
        let name = profile.name.trimmingCharacters(in: .whitespaces)
        if let age = profile.age {
            return name.isEmpty ? "\(age)" : "\(name) \(age)"
        }
        return name.isEmpty ? "No name" : name
    }
}
