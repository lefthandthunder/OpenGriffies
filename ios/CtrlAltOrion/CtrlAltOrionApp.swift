import SwiftUI

@main
struct CtrlAltOrionApp: App {
    @StateObject private var model = AppModel()

    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(model)
                .preferredColorScheme(.dark)
                .tint(.cbBlue)
        }
    }
}

struct RootView: View {
    @EnvironmentObject private var model: AppModel
    @Environment(\.scenePhase) private var scenePhase
    @AppStorage("backgroundActive") private var backgroundActive = true
    @State private var tab = 0

    var body: some View {
        Group {
            #if DEBUG
            // Screenshots without signing in: launch with -demoScreen map|filters.
            if let demo = UserDefaults.standard.string(forKey: "demoScreen") {
                switch demo {
                case "map": MapPickerView()
                default: FiltersView()
                }
            } else if model.signedInAnywhere {
                tabs
            } else {
                WelcomeView()
            }
            #else
            if model.signedInAnywhere {
                tabs
            } else {
                WelcomeView()
            }
            #endif
        }
        .background(Color.cbBackground)
        .onOpenURL { url in
            if let target = WidgetDeepLink.chatTarget(from: url) {
                tab = 1
                if target.source == .grindr {
                    model.pendingChat = target
                } else if let convo = model.conversations.first(where: {
                    $0.source == .sniffies && $0.conversationId == target.conversationId && $0.userId == target.userId
                }) {
                    model.pendingChat = model.chatTarget(for: convo)
                }
            }
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { Task { await model.refreshChats() } }
            BackgroundKeeper.shared.sync(enabled: backgroundActive && model.signedInAnywhere)
        }
        .onChange(of: model.signedInAnywhere) { _, signedIn in
            BackgroundKeeper.shared.sync(enabled: backgroundActive && signedIn)
        }
        .onChange(of: backgroundActive) { _, on in
            BackgroundKeeper.shared.sync(enabled: on && model.signedInAnywhere)
        }
        .task {
            // Saved sign-ins finish loading a moment after launch.
            for _ in 0..<3 where !model.signedInAnywhere {
                try? await Task.sleep(for: .seconds(1))
            }
            BackgroundKeeper.shared.sync(enabled: backgroundActive && model.signedInAnywhere)
        }
        .onChange(of: model.pendingChat) { _, target in
            if target != nil { tab = 1 }
        }
        .alert("OpenGriffies", isPresented: Binding(get: { model.notice != nil }, set: { if !$0 { model.notice = nil } })) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(model.notice ?? "")
        }
    }

    private var tabs: some View {
        Group {
            if model.signedInAnywhere {
                TabView(selection: $tab) {
                    GridView()
                        .tabItem { Label("Nearby", systemImage: "square.grid.3x3.fill") }
                        .tag(0)
                    ChatsView()
                        .tabItem { Label("Chats", systemImage: "bubble.left.and.bubble.right.fill") }
                        .badge(model.unreadTotal)
                        .tag(1)
                    PlacesView()
                        .tabItem { Label("Places", systemImage: "mappin.and.ellipse") }
                        .tag(2)
                    CommunityView(generation: model.sniffiesInboxGeneration)
                        .id(model.sniffiesInboxGeneration)
                        .tabItem { Label("Community", systemImage: "person.3.fill") }
                        .tag(3)
                    NavigationStack { AccountsView() }
                        .tabItem { Label("Accounts", systemImage: "person.crop.circle") }
                        .tag(4)
                }
            }
        }
    }
}

struct WelcomeView: View {
    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 20) {
                    Image("BrandMark")
                        .resizable()
                        .scaledToFit()
                        .frame(width: 108, height: 108)
                        .clipShape(RoundedRectangle(cornerRadius: 26))
                        .overlay(RoundedRectangle(cornerRadius: 26).stroke(Color.cbLine))
                        .shadow(color: Color.cbBlue.opacity(0.35), radius: 14)
                        .padding(.top, 32)
                    Text("OpenGriffies")
                        .font(.largeTitle.bold())
                    Text("Sign in to Sniffies, Grindr, or both. Link up to 7 Sniffies accounts in Accounts. The grid shows both networks, together.")
                        .multilineTextAlignment(.center)
                        .foregroundStyle(Color.cbMuted)
                        .padding(.horizontal)
                    SignInCard(source: .sniffies)
                    SignInCard(source: .grindr)
                }
                .padding(.horizontal)
                .padding(.bottom, 24)
            }
            .background(Color.cbBackground)
            .hideKeyboardButton()
        }
    }
}
