import SwiftUI
import UIKit

struct ChatView: View {
    @EnvironmentObject private var model: AppModel
    @EnvironmentObject private var router: Router
    @AppStorage("individualAIEnabled") private var individualAIEnabled = false
    @State var target: ChatTarget

    @State private var messages: [Message] = []
    @State private var theirReadId: String?
    @State private var draft = ""
    @State private var sending = false
    @State private var error: String?
    @State private var sendError: String?
    @State private var loaded = false
    @State private var showPhotoDrawer = false
    @State private var viewerPhoto: PhotoView?
    @State private var showAlbumShare = false
    private var albumAccount: String? {
        guard target.source == .grindr, let account = model.grindrEmail, galleryAccount == account,
              let conversation = target.conversationId, galleryConversation == conversation, error == nil else { return nil }
        return account
    }
    @State private var showChatPhotos = false
    @State private var galleryAccount: String?
    @State private var galleryConversation: String?

    private var galleryPhotos: [Message] {
        guard target.source == .grindr, let account = model.grindrEmail, galleryAccount == account,
              let conversation = target.conversationId, galleryConversation == conversation, error == nil else { return [] }
        return messages.reversed().filter { $0.canAppearInPhotoGallery && !$0.image.isEmpty }
    }
    /// Height of the on-screen keyboard, measured from the bottom of the screen.
    @State private var keyboardHeight: CGFloat = 0

    private var online: Bool {
        model.conversations.first {
            $0.source == target.source && ($0.conversationId == target.conversationId || $0.userId == target.userId)
        }?.online ?? false
    }

    /// Accounts that can send this chat. Two or more shows the account switch.
    private var accounts: [SniffiesAccountInfo] {
        target.source == .sniffies ? model.sendableSniffiesAccounts() : []
    }

    private var currentAccount: SniffiesAccountInfo? {
        let list = accounts
        if let key = target.accountKey, let match = list.first(where: { $0.key == key }) { return match }
        return list.first
    }

    /// Color of the sending account: own bubbles, avatar ring and network logo.
    private var accent: Color {
        if target.source == .sniffies {
            return model.accountColor(currentAccount?.key ?? target.accountKey)
        }
        return model.accountColor("grindr")
    }

    private func cycleAccount() {
        let list = accounts
        guard list.count >= 2, let current = currentAccount,
              let index = list.firstIndex(where: { $0.key == current.key }) else { return }
        let next = list[(index + 1) % list.count]
        guard let switched = model.switchAccount(target, to: next.key) else { return }
        target = switched
        messages = []
        theirReadId = nil
        loaded = false
        error = nil
        sendError = nil
        showPhotoDrawer = false
    }

    var body: some View {
        VStack(spacing: 0) {
            ScrollViewReader { proxy in
                ScrollView {
                    LazyVStack(spacing: 6) {
                        if loaded && messages.isEmpty {
                            Text(target.conversationId == nil ? "Say hi." : "No messages yet.")
                                .foregroundStyle(Color.cbMuted)
                                .padding(.top, 40)
                        }
                        ForEach(messages) { message in
                            Bubble(message: message, seen: message.id == theirReadId, accent: accent) {
                                if !message.image.isEmpty {
                                    viewerPhoto = PhotoView(urls: message.image)
                                }
                            }
                            .id(message.id)
                        }
                    }
                    .padding(.horizontal, 10)
                    .padding(.vertical, 12)
                }
                .onChange(of: messages.last?.id) { _, last in
                    if let last { withAnimation { proxy.scrollTo(last, anchor: .bottom) } }
                }
                .onChange(of: keyboardHeight) { _, height in
                    guard height > 0, let last = messages.last?.id else { return }
                    withAnimation { proxy.scrollTo(last, anchor: .bottom) }
                }
            }

            if let visibleError = sendError ?? error {
                Text(visibleError)
                    .font(.footnote)
                    .foregroundStyle(Color.cbDanger)
                    .padding(.horizontal)
                    .padding(.vertical, 4)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }

            if accounts.count >= 2 {
                HStack(spacing: 8) {
                    Button {
                        cycleAccount()
                    } label: {
                        HStack(spacing: 6) {
                            Circle()
                                .fill(AccountPalette.ink.opacity(0.75))
                                .frame(width: 8, height: 8)
                            Text("Sending as \(currentAccount?.shortName ?? "")")
                                .font(.caption.bold())
                                .lineLimit(1)
                            Image(systemName: "arrow.left.arrow.right")
                                .font(.caption2.bold())
                        }
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .background(accent, in: Capsule())
                        .foregroundStyle(AccountPalette.ink)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Sending account: \(currentAccount?.shortName ?? ""). Tap to switch account")
                    Spacer()
                }
                .padding(.horizontal, 10)
                .padding(.top, 6)
            }
            HStack(alignment: .bottom, spacing: 8) {
                Button {
                    showPhotoDrawer = true
                } label: {
                    Image(systemName: "photo.on.rectangle.angled")
                        .font(.system(size: 22))
                        .frame(width: 32, height: 36)
                        .foregroundStyle(accent)
                }
                .disabled(sending)
                .accessibilityLabel("Photo drawer")
                if albumAccount != nil {
                    Button { showAlbumShare = true } label: {
                        Image(systemName: "rectangle.stack").foregroundStyle(accent).frame(width: 30, height: 36)
                    }.disabled(sending).accessibilityLabel("Share an album")
                }
                TextField("Message", text: $draft, axis: .vertical)
                    .onChange(of: draft) { _, _ in sendError = nil }
                    .lineLimit(1...5)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 9)
                    .background(Color.cbCard, in: RoundedRectangle(cornerRadius: 20))
                Button {
                    Task { await send() }
                } label: {
                    Image(systemName: sending ? "ellipsis.circle.fill" : "arrow.up.circle.fill")
                        .font(.system(size: 32))
                        .foregroundStyle(accent)
                }
                .accessibilityLabel(sending ? "Sending message" : "Send message")
                .disabled(sending || draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 8)
            .background(Color.cbBackground)
        }
        .padding(.bottom, keyboardHeight)
        .ignoresSafeArea(.keyboard, edges: .bottom)
        .background(Color.cbBackground)
        .navigationTitle("")
        .inlineTitle()
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillChangeFrameNotification)) { note in
            guard let frame = note.userInfo?[UIResponder.keyboardFrameEndUserInfoKey] as? CGRect else { return }
            let screen = UIScreen.main.bounds
            let height = frame.minY >= screen.height ? 0 : max(0, screen.height - frame.minY)
            withAnimation(.easeOut(duration: 0.2)) { keyboardHeight = height }
        }
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillHideNotification)) { _ in
            withAnimation(.easeOut(duration: 0.2)) { keyboardHeight = 0 }
        }
        .toolbar {
            ToolbarItem(placement: .principal) {
                Button {
                    router.openProfile(model.card(for: target))
                } label: {
                    HStack(spacing: 8) {
                        RemoteImage(urls: model.card(for: target).photo, eyeSize: 18, seed: target.userId)
                            .frame(width: 30, height: 30)
                            .clipShape(Circle())
                            .overlay(Circle().stroke(accent, lineWidth: 2))
                        Text(target.title)
                            .font(.headline)
                            .lineLimit(1)
                            .foregroundStyle(Color.cbText)
                            .onlineGlow(online)
                    }
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Open profile")
            }
            ToolbarItem(placement: .primaryAction) {
                if !galleryPhotos.isEmpty {
                    Button { showChatPhotos = true } label: {
                        Label("Chat photos", systemImage: "photo.on.rectangle")
                    }
                }
                if individualAIEnabled {
                    individualAIToggle
                } else {
                    SourceTag(source: target.source, tint: accent)
                }
            }
        }
        .onChange(of: model.sniffiesInboxGeneration) { _, _ in
            showPhotoDrawer = false
            if target.source == .sniffies { viewerPhoto = nil }
        }
        .hideKeyboardButton()
        .sheet(isPresented: $showPhotoDrawer) {
            PhotoDrawerView(
                hint: "Sends in this chat.",
                takenOnGrindrAvailable: target.source == .grindr,
                onSaved: { photo in try await sendSavedPhoto(photo) },
                onNew: { data, takenOnGrindr in try await sendPhotoData(data, takenOnGrindr: takenOnGrindr) }
            )
        }
        .fullScreenCover(item: $viewerPhoto) { PhotoViewer(photo: $0) }
        .sheet(isPresented: $showChatPhotos) {
            ChatPhotoGallery(photos: galleryPhotos)
        }
        .sheet(isPresented: $showAlbumShare) {
            if let account = albumAccount { MyGrindrAlbumsView(account: account, target: target) }
        }
        .onChange(of: albumAccount) { _, _ in showAlbumShare = false }
        .onChange(of: model.grindrEmail) { _, _ in
            galleryAccount = nil
            galleryConversation = nil
            showChatPhotos = false
        }
        .task(id: target) {
            // Poll every 6 seconds while the chat is open, like the desktop app.
            while !Task.isCancelled {
                await load()
                try? await Task.sleep(for: .seconds(6))
            }
        }
    }

    /// Per-chat AI switch, shown where the network tag sits when the
    /// individual AI toggle is on in Accounts.
    @ViewBuilder private var individualAIToggle: some View {
        if let convoId = target.conversationId {
            let on = model.isIndividualAI(convoId)
            Button {
                model.toggleIndividualAI(convoId)
            } label: {
                HStack(spacing: 4) {
                    Image(systemName: "sparkles")
                    Text(on ? "AI On" : "AI Off")
                }
                .font(.system(size: 11, weight: .bold))
                .padding(.horizontal, 8)
                .padding(.vertical, 4)
                .background(on ? Color.cbBlue : Color.cbCard, in: Capsule())
                .foregroundStyle(on ? Color.cbInk : Color.cbMuted)
                .overlay(Capsule().stroke(Color.cbLine, lineWidth: on ? 0 : 1))
            }
            .buttonStyle(.plain)
            .accessibilityLabel(on ? "Individual AI reply on for this chat" : "Individual AI reply off for this chat")
            .accessibilityHint("Double tap to toggle the AI auto reply for this chat only.")
        } else {
            Text("AI Off")
                .font(.system(size: 11, weight: .bold))
                .padding(.horizontal, 8)
                .padding(.vertical, 4)
                .background(Color.cbCard, in: Capsule())
                .foregroundStyle(Color.cbMuted)
                .opacity(0.5)
                .accessibilityLabel("Send a message first to turn on AI for this chat")
        }
    }

    private func load() async {
        let requested = target
        let account = model.grindrEmail
        do {
            let thread = try await model.thread(requested)
            guard !Task.isCancelled, requested == target,
                  requested.source != .grindr || account == model.grindrEmail else { return }
            messages = thread.messages
            galleryAccount = requested.source == .grindr ? account : nil
            galleryConversation = requested.conversationId
            theirReadId = thread.theirReadId
            error = nil
            if let lastIncoming = thread.messages.last(where: { !$0.mine }) {
                await model.markRead(target, lastIncoming: lastIncoming)
                await model.awayRespond(target: target, messages: thread.messages)
            }
        } catch {
            guard !Task.isCancelled, requested == target,
                  requested.source != .grindr || account == model.grindrEmail else { return }
            galleryAccount = nil
            galleryConversation = nil
            self.error = error.localizedDescription
        }
        loaded = true
    }

    private func sendPhotoData(_ data: Data, takenOnGrindr: Bool) async throws {
        sending = true
        defer { sending = false }
        let convoId = try await model.sendPhoto(data, to: target, takenOnGrindr: takenOnGrindr)
        if target.conversationId == nil, let convoId {
            target.conversationId = convoId
        }
        await load()
        Task { await model.refreshChats() }
    }

    private func sendSavedPhoto(_ photo: DrawerPhoto) async throws {
        sending = true
        defer { sending = false }
        let convoId = try await model.sendDrawerPhoto(photo, to: target)
        if target.conversationId == nil, let convoId {
            target.conversationId = convoId
        }
        await load()
        Task { await model.refreshChats() }
    }

    private func send() async {
        let text = draft
        guard !sending, !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }
        sending = true
        sendError = nil
        defer { sending = false }
        do {
            let convoId = try await model.send(text, to: target)
            if draft == text { draft = "" }
            if target.conversationId == nil, let convoId {
                target.conversationId = convoId   // Restarts the polling task on the new thread.
            } else {
                await load()
            }
            Task { await model.refreshChats() }
        } catch is CancellationError {
            // Leaving the chat is not a delivery result.
        } catch {
            sendError = "Could not confirm delivery. Check the thread before sending again."
        }
    }
}

struct Bubble: View {
    let message: Message
    let seen: Bool
    /// Account color for your own bubbles. Incoming bubbles stay card color.
    var accent: Color = .cbBlue
    var onOpenPhoto: () -> Void = {}

    var body: some View {
        HStack {
            if message.mine { Spacer(minLength: 48) }
            VStack(alignment: message.mine ? .trailing : .leading, spacing: 2) {
                if !message.image.isEmpty {
                    RemoteImage(urls: message.image, fill: false, onTap: onOpenPhoto)
                        .frame(maxWidth: 220, maxHeight: 280)
                        .clipShape(RoundedRectangle(cornerRadius: 14))
                }
                if let text = message.text, !text.isEmpty {
                    Text(text)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 8)
                        .background(message.mine ? accent : Color.cbCard, in: RoundedRectangle(cornerRadius: 16))
                        .foregroundStyle(message.mine ? AccountPalette.ink : Color.cbText)
                        .textSelection(.enabled)
                        .accessibilityLabel(message.mine ? "You: \(text)" : "From contact: \(text)")
                }
                HStack(spacing: 4) {
                    if let at = message.at {
                        Text(at, style: .time)
                    }
                    if seen { Text("· Seen") }
                }
                .font(.caption2)
                .foregroundStyle(Color.cbMuted)
            }
            if !message.mine { Spacer(minLength: 48) }
        }
    }
}
