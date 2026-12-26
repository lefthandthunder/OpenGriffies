import SwiftUI

/// Sniffies blocked pairs: the main account lists the blocked UIDs, and the
/// anonymous burner pulls profile info for each one.
struct BlockedPairsView: View {
    @EnvironmentObject private var model: AppModel
    @State private var showSetup = false
    @State private var started = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                Text("People in your Sniffies blocked pairs. Profile info is pulled with the anonymous burner.")
                    .font(.footnote)
                    .foregroundStyle(Color.cbMuted)

                if model.sniffiesEmail == nil {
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
                } else if model.blockedPairs.isEmpty && !model.blockedPairsLoading && model.sniffiesEmail != nil {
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
    }

    @ViewBuilder private func row(_ item: BlockedPairProfile) -> some View {
        if let profile = item.profile {
            HStack(alignment: .top, spacing: 12) {
                RemoteImage(urls: profile.photos.first ?? [], eyeSize: 22)
                    .frame(width: 64, height: 64)
                    .clipShape(RoundedRectangle(cornerRadius: 12))
                    .overlay(RoundedRectangle(cornerRadius: 12).stroke(Color.cbLine))
                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 6) {
                        Text(profileTitle(profile))
                            .font(.headline)
                            .lineLimit(1)
                            .onlineGlow(profile.online)
                        SourceTag(source: .sniffies)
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
                }
                Spacer(minLength: 0)
            }
            .padding(12)
            .background(Color.cbCard, in: RoundedRectangle(cornerRadius: 14))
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
