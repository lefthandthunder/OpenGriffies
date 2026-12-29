import PhotosUI
import SwiftUI

/// The public Sniffies community chat for the area your location is set to.
struct CommunityView: View {
    @EnvironmentObject private var model: AppModel
    let generation: UInt64
    @StateObject private var router = Router()
    @State private var draft = ""
    @State private var sending = false
    @State private var error: String?
    @State private var viewerPhoto: PhotoView?
    @State private var showPhotoDrawer = false

    var body: some View {
        NavigationStack(path: $router.path) {
            VStack(spacing: 0) {
                ScrollViewReader { proxy in
                    ScrollView {
                        LazyVStack(spacing: 10) {
                            WarningBanner(lines: model.communityWarnings)
                                .padding(.horizontal, 8)
                            if model.sniffiesEmail == nil {
                                ContentUnavailableView(
                                    "Sign in to Sniffies",
                                    systemImage: "person.3",
                                    description: Text("The community chat comes from your Sniffies account.")
                                )
                                .padding(.top, 60)
                            } else if model.communityPosts.isEmpty && !model.loadingCommunity {
                                ContentUnavailableView(
                                    "No community posts yet",
                                    systemImage: "bubble.left.and.bubble.right",
                                    description: Text("Posts from people nearby show up here.")
                                )
                                .padding(.top, 60)
                            }
                            ForEach(model.communityPosts) { post in
                                CommunityRow(
                                    post: post,
                                    onOpenProfile: {
                                        if !post.mine { router.openProfile(model.card(for: post)) }
                                    },
                                    onOpenImage: {
                                        if !post.image.isEmpty { viewerPhoto = PhotoView(urls: post.image) }
                                    },
                                    showsActions: !post.mine,
                                    hared: model.isHared(userId: post.author, source: .sniffies),
                                    onToggleHarem: { toggleHarem(post) },
                                    onCopyLink: { copyLink(post) },
                                    onPasteLink: { pasteLink() }
                                )
                                .id(post.id)
                            }
                        }
                        .padding(.horizontal, 10)
                        .padding(.vertical, 10)
                    }
                    .onChange(of: model.communityPosts.last?.id) { _, last in
                        if let last {
                            Task { @MainActor in
                                withAnimation { proxy.scrollTo(last, anchor: .bottom) }
                            }
                        }
                    }
                }

                if let error {
                    Text(error)
                        .font(.footnote)
                        .foregroundStyle(Color.cbDanger)
                        .padding(.horizontal)
                        .padding(.vertical, 4)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }

                if model.sniffiesEmail != nil {
                    let canSend = model.hasPremiumSniffies
                    if !canSend {
                        Text("Sending is off. Link a Sniffies Premium account to post.")
                            .font(.footnote)
                            .foregroundStyle(Color.cbMuted)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.horizontal, 12)
                            .padding(.top, 4)
                    }
                    HStack(alignment: .bottom, spacing: 8) {
                        Button {
                            showPhotoDrawer = true
                        } label: {
                            Image(systemName: "photo.on.rectangle.angled")
                                .font(.system(size: 22))
                                .frame(width: 32, height: 36)
                                .foregroundStyle(canSend ? Color.cbBlue : Color.cbMuted)
                        }
                        .disabled(sending || !canSend)
                        .accessibilityLabel("Photo drawer")
                        TextField("Message the community", text: $draft, axis: .vertical)
                            .lineLimit(1...5)
                            .padding(.horizontal, 14)
                            .padding(.vertical, 9)
                            .background(Color.cbCard, in: RoundedRectangle(cornerRadius: 20))
                            .disabled(!canSend)
                            .opacity(canSend ? 1 : 0.5)
                        Button {
                            Task { await send() }
                        } label: {
                            Image(systemName: sending ? "ellipsis.circle.fill" : "arrow.up.circle.fill")
                                .font(.system(size: 32))
                        }
                        .disabled(sending || !canSend || draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                        .opacity(canSend ? 1 : 0.5)
                    }
                    .padding(.horizontal, 10)
                    .padding(.vertical, 8)
                    .background(Color.cbBackground)
                }
            }
            .background(Color.cbBackground)
            .navigationTitle("Community")
            .inlineTitle()
            .toolbar {
                ToolbarItem(placement: .primaryAction) {
                    Button {
                        router.openHarem()
                    } label: {
                        Image(systemName: "heart")
                            .overlay(alignment: .topTrailing) {
                                if !model.harem.isEmpty {
                                    Text("\(model.harem.count)")
                                        .font(.system(size: 10, weight: .bold))
                                        .foregroundStyle(Color.cbInk)
                                        .padding(3)
                                        .background(Color.cbDanger, in: Circle())
                                        .offset(x: 9, y: -8)
                                }
                            }
                    }
                    .accessibilityLabel("Harem")
                }
            }
            .routeDestinations()
            .hideKeyboardButton()
            .sheet(isPresented: $showPhotoDrawer) {
                PhotoDrawerView(
                    hint: "Posts to the community chat with your caption.",
                    takenOnGrindrAvailable: false,
                    onSaved: { photo in
                        try await model.sendDrawerPhotoToCommunity(photo, caption: draft, generation: generation)
                        draft = ""
                    },
                    onNew: { data, _ in
                        try await model.sendCommunityPhoto(data, caption: draft, generation: generation)
                        draft = ""
                    }
                )
            }
            .fullScreenCover(item: $viewerPhoto) { PhotoViewer(photo: $0) }
            .task {
                while !Task.isCancelled {
                    await model.refreshCommunity()
                    try? await Task.sleep(for: .seconds(15))
                }
            }
        }
        .environmentObject(router)
    }

    private func toggleHarem(_ post: CommunityPost) {
        let card = model.card(for: post)
        Task { await model.toggleHarem(card: card, profile: nil) }
    }

    private func copyLink(_ post: CommunityPost) {
        let link = ProfileLink.string(for: post.author)
        Pasteboard.copy(link)
        model.notice = "Copied \(link)"
    }

    private func pasteLink() {
        guard let text = Pasteboard.string, let id = ProfileLink.userId(from: text) else {
            error = "No Sniffies profile link on the clipboard."
            return
        }
        error = nil
        router.openProfile(model.card(forSniffiesId: id))
    }

    private func send() async {
        let text = draft
        guard model.hasPremiumSniffies else {
            error = "Sending is off. Link a Sniffies Premium account to post."
            return
        }
        guard !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }
        sending = true
        defer { sending = false }
        do {
            try await model.sendCommunity(text, generation: generation)
            draft = ""
            error = nil
        } catch {
            self.error = error.localizedDescription
        }
    }
}

struct CommunityRow: View {
    @EnvironmentObject private var model: AppModel
    let post: CommunityPost
    var onOpenProfile: () -> Void = {}
    var onOpenImage: (() -> Void)? = nil
    var showsActions = false
    var hared = false
    var onToggleHarem: () -> Void = {}
    var onCopyLink: () -> Void = {}
    var onPasteLink: () -> Void = {}

    var body: some View {
        HStack(alignment: .top, spacing: 8) {
            if post.mine { Spacer(minLength: 48) }
            if !post.mine {
                RemoteImage(urls: post.photo, onTap: onOpenProfile, eyeSize: 22, seed: post.author)
                    .frame(width: 38, height: 38)
                    .clipShape(Circle())
                    .overlay(Circle().stroke(model.accountColor(model.communityAccountKey), lineWidth: 1.5))
            }
            VStack(alignment: post.mine ? .trailing : .leading, spacing: 3) {
                if !post.deleted && !post.image.isEmpty {
                    RemoteImage(urls: post.image, fill: false, onTap: onOpenImage)
                        .frame(maxWidth: 220, maxHeight: 280)
                        .clipShape(RoundedRectangle(cornerRadius: 14))
                }
                if !post.body.isEmpty {
                    Text(post.body)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 8)
                        .background(post.mine ? model.accountColor(model.communityAccountKey) : Color.cbCard, in: RoundedRectangle(cornerRadius: 16))
                        .foregroundStyle(post.mine ? AccountPalette.ink : Color.cbText)
                        .textSelection(.enabled)
                } else if post.deleted {
                    Text(post.mine ? "You removed a post" : "Removed")
                        .font(.footnote)
                        .italic()
                        .foregroundStyle(Color.cbMuted)
                }
                HStack(spacing: 4) {
                    if let age = post.age, !post.mine { Text("\(age)") }
                    if let at = post.at { Text(at, style: .time) }
                }
                .font(.caption2)
                .foregroundStyle(Color.cbMuted)
            }
            if showsActions && !post.mine {
                Spacer(minLength: 4)
                VStack(spacing: 14) {
                    Button(action: onToggleHarem) {
                        Image(systemName: hared ? "heart.fill" : "heart")
                            .foregroundStyle(hared ? Color.cbDanger : Color.cbMuted)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(hared ? "Remove from Harem" : "Add to Harem")
                    Menu {
                        Button(action: onOpenProfile) {
                            Label("Open profile", systemImage: "person.crop.circle")
                        }
                        Button(action: onToggleHarem) {
                            Label(hared ? "Remove from Harem" : "Add to Harem", systemImage: hared ? "heart.slash" : "heart")
                        }
                        Button(action: onCopyLink) {
                            Label("Copy profile link", systemImage: "doc.on.doc")
                        }
                        Button(action: onPasteLink) {
                            Label("Paste profile link", systemImage: "doc.on.clipboard")
                        }
                    } label: {
                        Image(systemName: "ellipsis.circle")
                            .foregroundStyle(Color.cbMuted)
                    }
                }
                .font(.system(size: 18))
                .padding(.top, 2)
            } else if !post.mine {
                Spacer(minLength: 48)
            }
        }
    }
}
