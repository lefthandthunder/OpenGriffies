import SwiftUI

struct ChatsView: View {
    @EnvironmentObject private var model: AppModel
    @StateObject private var router = Router()
    @State private var filter: InboxFilter = .all
    @FocusState private var focusedAction: InboxAction?

    private enum InboxAction: Hashable {
        case profile(String), chat(String)
    }

    private enum InboxFilter: CaseIterable {
        case all, unread, online

        var label: LocalizedStringKey {
            switch self {
            case .all: return "All chats"
            case .unread: return "Unread"
            case .online: return "Online"
            }
        }

        var emptyMessage: LocalizedStringKey {
            self == .unread ? "No unread chats" : "No online chats"
        }

        func includes(_ conversation: Conversation) -> Bool {
            switch self {
            case .all: return true
            case .unread: return conversation.unread > 0
            case .online: return conversation.online
            }
        }
    }

    private var filteredConversations: [Conversation] {
        model.conversations.filter(filter.includes)
    }

    var body: some View {
        NavigationStack(path: $router.path) {
            ScrollViewReader { proxy in
                List {
                    if !model.chatWarnings.isEmpty {
                        WarningBanner(lines: model.chatWarnings)
                            .listRowBackground(Color.clear)
                    }
                    ForEach(filteredConversations, id: \.inboxID) { convo in
                        HStack(spacing: 12) {
                            // Tap the photo to open that person's profile.
                            Button {
                                router.openProfile(model.card(for: convo))
                            } label: {
                                RemoteImage(urls: convo.photo, eyeSize: 22)
                                    .frame(width: 52, height: 52)
                                    .clipShape(Circle())
                                    .contentShape(Circle())
                                    .overlay(Circle().stroke(Color.of(convo.source), lineWidth: 2))
                            }
                            .buttonStyle(.borderless)
                            .focused($focusedAction, equals: .profile(convo.inboxID))
                            .overlay {
                                if focusedAction == .profile(convo.inboxID) {
                                    Circle().strokeBorder(Color.cbBlue, lineWidth: 3)
                                        .allowsHitTesting(false)
                                        .accessibilityHidden(true)
                                }
                            }
                            .accessibilityLabel("Open profile for \(target(for: convo).title)")
                            NavigationLink(value: Route.chat(target(for: convo))) {
                                ConversationRow(convo: convo)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                    .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            .focused($focusedAction, equals: .chat(convo.inboxID))
                            .overlay {
                                if focusedAction == .chat(convo.inboxID) {
                                    RoundedRectangle(cornerRadius: 8).strokeBorder(Color.cbBlue, lineWidth: 2)
                                        .allowsHitTesting(false)
                                        .accessibilityHidden(true)
                                }
                            }
                        }
                        .id(convo.inboxID)
                        .listRowBackground(Color.cbBackground)
                    }
                }
                .listStyle(.plain)
                .scrollContentBackground(.hidden)
                .background(Color.cbBackground)
                .focusSection()
                .overlay {
                    if model.conversations.isEmpty {
                        if model.loadingChats {
                            ProgressView()
                        } else {
                            ContentUnavailableView("No chats yet", systemImage: "bubble.left.and.bubble.right",
                                                   description: Text("Messages from Sniffies and Grindr show up here."))
                        }
                    } else if filteredConversations.isEmpty {
                        VStack(spacing: 12) {
                            Label(filter.emptyMessage, systemImage: "line.3.horizontal.decrease.circle")
                                .foregroundStyle(Color.cbMuted)
                            Button("Show all chats") { filter = .all }
                        }
                    }
                }
                .refreshable { await model.refreshChats() }
                .navigationTitle("Chats")
                .inlineTitle()
                .toolbar {
                    ToolbarItemGroup(placement: .primaryAction) {
                        if filteredConversations.count > 12, let first = filteredConversations.first {
                            Button("Scroll to newest chat", systemImage: "arrow.up.to.line") {
                                proxy.scrollTo(first.inboxID, anchor: .top)
                            }
                            .keyboardShortcut(.upArrow, modifiers: [.command, .shift])
                        }
                        Button("Refresh chats", systemImage: "arrow.clockwise") {
                            Task { await model.refreshChats() }
                        }
                        .keyboardShortcut("r", modifiers: .command)
                        .disabled(model.loadingChats)
                        Menu {
                            Picker("Chat filter", selection: $filter) {
                                ForEach(InboxFilter.allCases, id: \.self) { filter in
                                    Text(filter.label).tag(filter)
                                }
                            }
                        } label: {
                            Image(systemName: filter == .all ? "line.3.horizontal.decrease.circle" : "line.3.horizontal.decrease.circle.fill")
                        }
                        .accessibilityLabel("Filter chats")
                        .accessibilityValue(Text(filter.label))
                    }
                }
            }
            .routeDestinations()
            .onChange(of: model.pendingChat) { _, target in
                openPending(target)
            }
            .task {
                openPending(model.pendingChat)
                // Keep the list fresh while it is on screen.
                while !Task.isCancelled {
                    await model.refreshChats()
                    try? await Task.sleep(for: .seconds(20))
                }
            }
        }
        .environmentObject(router)
    }

    /// Open a chat that a widget link asked for.
    private func openPending(_ target: ChatTarget?) {
        guard let target else { return }
        router.openChat(target)
        model.pendingChat = nil
    }

    private func target(for convo: Conversation) -> ChatTarget {
        let title = convo.name.isEmpty ? (convo.age.map(String.init) ?? convo.source.label) : convo.name
        return ChatTarget(conversationId: convo.conversationId, userId: convo.userId, source: convo.source, title: title, photo: convo.photo)
    }
}

private extension Conversation {
    var inboxID: String { "\(source):\(conversationId)" }
}

struct ConversationRow: View {
    let convo: Conversation

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack(spacing: 6) {
                SourceTag(source: convo.source)
                Text(title).font(.headline).lineLimit(1).onlineGlow(convo.online)
                Spacer()
                if let at = convo.lastAt {
                    Text(at, format: .relative(presentation: .numeric, unitsStyle: .abbreviated))
                        .font(.caption)
                        .foregroundStyle(Color.cbMuted)
                }
            }
            HStack {
                let snippet = convo.preview.ifEmpty("…")
                (convo.mine ? Text("You: \(snippet)") : Text(verbatim: snippet))
                    .font(.subheadline)
                    .foregroundStyle(convo.unread > 0 ? Color.cbText : Color.cbMuted)
                    .lineLimit(1)
                Spacer()
                if convo.unread > 0 {
                    Text("\(convo.unread)")
                        .font(.caption.bold())
                        .padding(.horizontal, 7)
                        .padding(.vertical, 2)
                        .background(Color.cbBlue, in: Capsule())
                        .foregroundStyle(Color.cbInk)
                        .accessibilityLabel("\(convo.unread) unread messages")
                }
            }
        }
        .padding(.vertical, 4)
        .accessibilityElement(children: .combine)
        .accessibilityValue(convo.online ? Text("Online") : Text(verbatim: ""))
    }

    private var title: String {
        var parts: [String] = []
        if !convo.name.isEmpty { parts.append(convo.name) }
        if let age = convo.age { parts.append("\(age)") }
        return parts.joined(separator: ", ").ifEmpty(convo.source.label)
    }
}
