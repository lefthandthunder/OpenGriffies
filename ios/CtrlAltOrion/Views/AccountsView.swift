import PhotosUI
import SwiftUI
import UIKit
import WidgetKit

struct AccountsView: View {
    @EnvironmentObject private var model: AppModel
    @AppStorage(WidgetStyleKeys.theme, store: WidgetStore.defaults) private var widgetTheme = WidgetThemeChoice.cyan.rawValue
    @AppStorage(WidgetStyleKeys.customColor, store: WidgetStore.defaults) private var widgetThemeCustom = "#00E5FF"
    @AppStorage(WidgetStyleKeys.networkLogos, store: WidgetStore.defaults) private var networkLogos = true
    @State private var showMap = false
    @AppStorage("privacyMode") private var privacyMode = false
    @AppStorage("barkEnabled") private var barkEnabled = true
    @AppStorage("barkKey") private var barkKey = ""
    @AppStorage("barkServer") private var barkServer = ""
    @AppStorage("barkShowPreview") private var barkShowPreview = true
    @State private var testingBark = false
    @AppStorage("awayEnabled") private var awayEnabled = false
    @AppStorage("individualAIEnabled") private var individualAIEnabled = false
    @AppStorage("awayProvider") private var awayProvider = AwayProvider.auto.rawValue
    @AppStorage("awayPrompt") private var awayPrompt = ""
    @AppStorage("awayModel") private var awayModel = ""
    @AppStorage("awayBase") private var awayBase = ""
    @AppStorage("backgroundActive") private var backgroundActive = true
    @State private var awayKey = Keychain.load(String.self, as: "awayKey") ?? ""
    @State private var testingAway = false

    var body: some View {
        ScrollView {
            VStack(spacing: 16) {
                SniffiesAccountsSection()
                SignInCard(source: .grindr)
                if model.grindrEmail != nil {
                    RightNowAccountsSection()
                }
                AnonymousProfileCard()

                VStack(alignment: .leading, spacing: 10) {
                    Text("Blocked pairs").font(.headline)
                    Text("Your Sniffies blocked pair list. Profile info is pulled with the anonymous profile or any linked account that can still see it. Tap a blocked profile to open it.")
                        .font(.footnote)
                        .foregroundStyle(Color.cbMuted)
                    NavigationLink {
                        BlockedPairsView()
                    } label: {
                        Label("Open blocked pairs", systemImage: "person.2.slash")
                    }
                    .buttonStyle(.bordered)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding()
                .background(Color.cbCard, in: RoundedRectangle(cornerRadius: 14))

                VStack(alignment: .leading, spacing: 10) {
                    Text("Location").font(.headline)
                    Text(locationText)
                        .font(.subheadline)
                        .foregroundStyle(Color.cbMuted)
                    HStack {
                        Button {
                            Task { await model.useLiveLocation() }
                        } label: {
                            Label("Use live location", systemImage: "location.fill")
                        }
                        .buttonStyle(.borderedProminent)
                        .foregroundStyle(Color.cbInk)
                        Button {
                            showMap = true
                        } label: {
                            Label("Choose on map", systemImage: "map")
                        }
                        .buttonStyle(.bordered)
                    }
                    .disabled(model.updatingLocation)
                    HStack {
                        if model.locationMode != .home {
                            Button("Use account location") {
                                Task { await model.useHomeLocation() }
                            }
                            .buttonStyle(.bordered)
                            .disabled(model.sniffiesEmail == nil)
                        }
                    }
                    .disabled(model.updatingLocation)
                    Text("Live location and a map pin both move your Sniffies and Grindr profiles there.")
                        .font(.footnote)
                        .foregroundStyle(Color.cbMuted)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding()
                .background(Color.cbCard, in: RoundedRectangle(cornerRadius: 14))

                VStack(alignment: .leading, spacing: 10) {
                    Toggle(isOn: $backgroundActive) {
                        Text("Stay active in the background").font(.headline)
                    }
                    .onChange(of: backgroundActive) { _, on in
                        BackgroundKeeper.shared.sync(enabled: on && model.signedInAnywhere)
                    }
                    Text("Keeps the app polling, sending Bark alerts and answering with Away AI while it is not on screen. iOS shows a small audio session for this. It uses more battery.")
                        .font(.footnote)
                        .foregroundStyle(Color.cbMuted)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding()
                .background(Color.cbCard, in: RoundedRectangle(cornerRadius: 14))

                VStack(alignment: .leading, spacing: 10) {
                    Toggle(isOn: $privacyMode) {
                        Text("Privacy mode").font(.headline)
                    }
                    Text("Blurs every photo until you tap the eye. It hides again after a moment.")
                        .font(.footnote)
                        .foregroundStyle(Color.cbMuted)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding()
                .background(Color.cbCard, in: RoundedRectangle(cornerRadius: 14))

                DiscreetIconSettings()

                VStack(alignment: .leading, spacing: 10) {
                    Text("Widgets and chat markers").font(.headline)
                    Picker("Widget theme", selection: $widgetTheme) {
                        ForEach(WidgetThemeChoice.allCases) { choice in
                            Text(choice.label).tag(choice.rawValue)
                        }
                        Text("Custom color").tag("custom")
                    }
                    .pickerStyle(.menu)
                    if widgetTheme == "custom" {
                        ColorPicker("Custom widget color", selection: customThemeColor)
                    }
                    Text(widgetTheme == "custom"
                         ? "Black with your custom neon color."
                         : (WidgetThemeChoice(rawValue: widgetTheme) ?? .cyan).detail)
                        .font(.footnote)
                        .foregroundStyle(Color.cbMuted)
                    Toggle(isOn: $networkLogos) {
                        Text("Show network logos").font(.headline)
                    }
                    Text("A tiny Sniffies or Grindr logo marks each profile. When off, the network shows as plain small text. Online profiles show a light green glow around their name.")
                        .font(.footnote)
                        .foregroundStyle(Color.cbMuted)
                    Text("Widgets use a black background with neon light in the color you pick. Each widget can pick its own theme too: touch and hold the widget, then tap Edit Widget.")
                        .font(.footnote)
                        .foregroundStyle(Color.cbMuted)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding()
                .background(Color.cbCard, in: RoundedRectangle(cornerRadius: 14))
                .onAppear {
                    if widgetTheme != "custom" && WidgetThemeChoice(rawValue: widgetTheme) == nil {
                        widgetTheme = WidgetThemeChoice.cyan.rawValue
                    }
                }
                .onChange(of: widgetTheme) { _, _ in WidgetCenter.shared.reloadAllTimelines() }
                .onChange(of: widgetThemeCustom) { _, _ in WidgetCenter.shared.reloadAllTimelines() }
                .onChange(of: networkLogos) { _, _ in WidgetCenter.shared.reloadAllTimelines() }

                DefaultProfilePhotosSection()

                VStack(alignment: .leading, spacing: 10) {
                    Text("Message alerts").font(.headline)
                    Toggle("Send new messages to Bark", isOn: $barkEnabled)
                    Toggle("Include message text in alerts", isOn: $barkShowPreview)
                    Text("When off, alerts keep the sender's name but the body only says \"New message\".")
                        .font(.footnote)
                        .foregroundStyle(Color.cbMuted)
                    TextField("Bark push key or URL", text: $barkKey)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .padding(10)
                        .background(Color.cbBackground, in: RoundedRectangle(cornerRadius: 10))
                    TextField("Bark server (optional, default https://api.day.app)", text: $barkServer)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .padding(10)
                        .background(Color.cbBackground, in: RoundedRectangle(cornerRadius: 10))
                    HStack {
                        Button {
                            testingBark = true
                            Task {
                                await model.testBark()
                                testingBark = false
                            }
                        } label: {
                            HStack {
                                if testingBark { ProgressView() }
                                Text("Send test")
                            }
                        }
                        .buttonStyle(.bordered)
                        .disabled(testingBark || barkKey.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                        Spacer()
                    }
                    Text("In the Bark app home screen, copy the push key or example URL. Do not use the Device Token from Bark settings. Leave the server empty for api.day.app. Alerts arrive when a new message comes in while OpenGriffies is open or kept active in the background.")
                        .font(.footnote)
                        .foregroundStyle(Color.cbMuted)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding()
                .background(Color.cbCard, in: RoundedRectangle(cornerRadius: 14))

                VStack(alignment: .leading, spacing: 10) {
                    Toggle(isOn: $awayEnabled) {
                        Text("Away messages").font(.headline)
                    }
                    .onChange(of: awayEnabled) { _, on in
                        if on { model.armAway() } else { model.disarmAway() }
                    }
                    Text("When on, the AI answers new incoming chats for you. It starts from the moment you turn it on.")
                        .font(.footnote)
                        .foregroundStyle(Color.cbMuted)
                    Toggle(isOn: $individualAIEnabled) {
                        Text("Individual AI toggle").font(.headline)
                    }
                    .onChange(of: individualAIEnabled) { _, on in
                        if on { model.rearmIndividualAI() }
                    }
                    Text("When on, each chat shows an AI switch in its top right corner. That switch answers only that chat, even when Away messages is off. It uses the same provider, key and prompt.")
                        .font(.footnote)
                        .foregroundStyle(Color.cbMuted)
                    Picker("AI provider", selection: $awayProvider) {
                        ForEach(AwayProvider.allCases) { provider in
                            Text(provider.label).tag(provider.rawValue)
                        }
                    }
                    SecureField("AI API key", text: $awayKey)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .padding(10)
                        .background(Color.cbBackground, in: RoundedRectangle(cornerRadius: 10))
                        .onChange(of: awayKey) { _, new in
                            let clean = new.trimmingCharacters(in: .whitespacesAndNewlines)
                            Keychain.save(clean.isEmpty ? nil : clean, as: "awayKey")
                        }
                    TextField("Custom prompt (optional)", text: $awayPrompt, axis: .vertical)
                        .lineLimit(2...6)
                        .padding(10)
                        .background(Color.cbBackground, in: RoundedRectangle(cornerRadius: 10))
                    TextField("Model (optional, uses provider default)", text: $awayModel)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .padding(10)
                        .background(Color.cbBackground, in: RoundedRectangle(cornerRadius: 10))
                    if awayProvider == AwayProvider.custom.rawValue {
                        TextField("API base URL, e.g. https://api.example.com/v1", text: $awayBase)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                            .padding(10)
                            .background(Color.cbBackground, in: RoundedRectangle(cornerRadius: 10))
                    }
                    HStack {
                        Button {
                            testingAway = true
                            Task {
                                await model.testAway()
                                testingAway = false
                            }
                        } label: {
                            HStack {
                                if testingAway { ProgressView() }
                                Text("Test AI reply")
                            }
                        }
                        .buttonStyle(.bordered)
                        .disabled(testingAway || awayKey.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                        Spacer()
                    }
                    Text("Mistral is the default. Auto picks the provider from the key shape. Leave the prompt empty and the AI only sees the chat messages. The key is kept in this phone's Keychain.")
                        .font(.footnote)
                        .foregroundStyle(Color.cbMuted)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding()
                .background(Color.cbCard, in: RoundedRectangle(cornerRadius: 14))

                Text("OpenGriffies \(Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "") · Sign-ins are kept in this phone's Keychain and sent only to Sniffies and Grindr.")
                    .font(.footnote)
                    .foregroundStyle(Color.cbMuted)
                    .multilineTextAlignment(.center)
            }
            .padding()
        }
        .background(Color.cbBackground)
        .navigationTitle("Accounts")
        .inlineTitle()
        .hideKeyboardButton()
        .sheet(isPresented: $showMap) { MapPickerView() }
    }

    private var customThemeColor: Binding<Color> {
        Binding(
            get: { Color(hexString: widgetThemeCustom) ?? Color(hex: 0x00E5FF) },
            set: { newValue in widgetThemeCustom = newValue.hexString }
        )
    }

    private var locationText: String {
        if model.locationMode != .home, let point = model.livePoint {
            let kind = model.locationMode == .pin ? "Map pin" : "Live location"
            return String(format: "%@ (%.3f, %.3f)", kind, point.lat, point.lng)
        }
        return model.sniffiesEmail == nil
            ? "Not set. Turn on live location so Grindr knows where you are."
            : "Your Sniffies account location."
    }
}

/// All linked Sniffies accounts (up to 7), each with a color and its own sign-out.
private struct SniffiesAccountsSection: View {
    @EnvironmentObject private var model: AppModel
    @State private var email = ""
    @State private var password = ""
    @State private var busy = false
    @State private var error: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Circle().fill(Color.cbSniffies).frame(width: 10, height: 10)
                Text("Sniffies").font(.headline)
                Spacer()
                Text("\(model.sniffiesAccounts.count) of \(AppModel.maxSniffiesAccounts) linked")
                    .font(.caption)
                    .foregroundStyle(Color.cbMuted)
            }
            if model.sniffiesAccounts.isEmpty {
                Text("No Sniffies accounts linked yet. Add one below.")
                    .font(.subheadline)
                    .foregroundStyle(Color.cbMuted)
            }
            ForEach(model.sniffiesAccounts) { account in
                accountRow(account)
            }
            if model.sniffiesAccounts.count < AppModel.maxSniffiesAccounts {
                Divider().overlay(Color.cbLine)
                Text("Add another Sniffies account")
                    .font(.subheadline.weight(.semibold))
                TextField("Email", text: $email)
                    .emailField()
                    .padding(10)
                    .background(Color.cbBackground, in: RoundedRectangle(cornerRadius: 10))
                SecureField("Password", text: $password)
                    .textContentType(.password)
                    .padding(10)
                    .background(Color.cbBackground, in: RoundedRectangle(cornerRadius: 10))
                    .onSubmit { Task { await addAccount() } }
                if let error {
                    Text(error)
                        .font(.footnote)
                        .foregroundStyle(Color.cbDanger)
                }
                Button {
                    Task { await addAccount() }
                } label: {
                    HStack {
                        if busy { ProgressView().tint(Color.cbInk) }
                        Text("Add Sniffies account").bold()
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 10)
                    .background(Color.cbBlue, in: RoundedRectangle(cornerRadius: 10))
                    .foregroundStyle(Color.cbInk)
                }
                .buttonStyle(.plain)
                .disabled(busy || email.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || password.isEmpty)
            } else {
                Text("You have linked the maximum of \(AppModel.maxSniffiesAccounts) Sniffies accounts.")
                    .font(.footnote)
                    .foregroundStyle(Color.cbMuted)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding()
        .background(Color.cbCard, in: RoundedRectangle(cornerRadius: 14))
    }

    private func accountRow(_ account: SniffiesAccountInfo) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                Circle().fill(model.accountColor(account.key)).frame(width: 12, height: 12)
                Text(account.email)
                    .font(.subheadline.weight(.semibold))
                    .lineLimit(1)
                if account.premium {
                    Text("Premium")
                        .font(.caption2.bold())
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(Color.cbBlue.opacity(0.2), in: Capsule())
                        .foregroundStyle(Color.cbBlue)
                }
                Spacer(minLength: 4)
                AccountColorPicker(accountKey: account.key)
            }
            HStack(spacing: 8) {
                NavigationLink {
                    EditSniffiesProfileView(accountKey: account.key)
                } label: {
                    Label("Edit profile", systemImage: "pencil")
                }
                .buttonStyle(.borderedProminent)
                .foregroundStyle(Color.cbInk)
                Button("Sign out", role: .destructive) {
                    Task {
                        busy = true
                        await model.signOutSniffies(key: account.key)
                        busy = false
                    }
                }
                .buttonStyle(.bordered)
                .disabled(busy)
            }
        }
        .padding(10)
        .background(Color.cbBackground, in: RoundedRectangle(cornerRadius: 10))
    }

    private func addAccount() async {
        guard !busy else { return }
        busy = true
        error = nil
        defer { busy = false }
        do {
            try await model.signInSniffies(email: email, password: password)
            email = ""
            password = ""
        } catch {
            self.error = error.localizedDescription
        }
    }
}

/// Swatch menu for one account's color. The color tints chats, avatar rings
/// and the grid network logos.
struct AccountColorPicker: View {
    @EnvironmentObject private var model: AppModel
    let accountKey: String
    @State private var showCustom = false
    @State private var customColor = Color(hex: 0x3EC6FF)

    var body: some View {
        let current = model.accountColorKey(accountKey)
        Menu {
            ForEach(AccountPalette.all, id: \.id) { item in
                Button {
                    model.setAccountColor(id: item.id, for: accountKey)
                } label: {
                    Label(item.name, systemImage: current == item.id ? "checkmark.circle.fill" : "circle.fill")
                }
            }
            Divider()
            Button {
                customColor = AccountPalette.color(current)
                showCustom = true
            } label: {
                Label("Custom color…", systemImage: "eyedropper")
            }
        } label: {
            HStack(spacing: 6) {
                Circle().fill(AccountPalette.color(current)).frame(width: 16, height: 16)
                Text(AccountPalette.name(current))
                    .font(.caption.weight(.semibold))
                Image(systemName: "chevron.up.chevron.down")
                    .font(.caption2)
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 5)
            .background(Color.cbCard, in: Capsule())
            .overlay(Capsule().stroke(Color.cbLine, lineWidth: 1))
        }
        .accessibilityLabel("Account color: \(AccountPalette.name(current))")
        .sheet(isPresented: $showCustom) {
            NavigationStack {
                VStack(alignment: .leading, spacing: 16) {
                    ColorPicker("Pick any color", selection: $customColor, supportsOpacity: false)
                    Text("This color tints chats, avatar rings and network logos.")
                        .font(.footnote)
                        .foregroundStyle(Color.cbMuted)
                    Spacer()
                }
                .padding()
                .navigationTitle("Custom color")
                .inlineTitle()
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("Cancel") { showCustom = false }
                    }
                    ToolbarItem(placement: .confirmationAction) {
                        Button("Use color") {
                            model.setAccountColor(id: customColor.hexString, for: accountKey)
                            showCustom = false
                        }
                    }
                }
            }
            .presentationDetents([.height(240)])
        }
    }
}

/// Summon or terminate the anonymous Sniffies profile. There is no toggle.
private struct AnonymousProfileCard: View {
    @EnvironmentObject private var model: AppModel
    @State private var showSetup = false
    @State private var busy = false
    @State private var message: String?
    @State private var confirmTerminate = false

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("Anonymous profile").font(.headline)
                Spacer()
                if model.anonymousMode {
                    Text("Summoned")
                        .font(.caption.bold())
                        .foregroundStyle(model.accountColor("anon"))
                }
            }
            Text("An anonymous profile is a temporary Sniffies burner. Summon it when you want to message someone anonymously. Save people you want to keep as favorites, because terminating the anonymous profile loses its chats.")
                .font(.footnote)
                .foregroundStyle(Color.cbMuted)
            Text("The first time, a browser page opens. Tap Use Anonymously, confirm your birth year and that you are 18+, and finish the shape check. This is Sniffies’ own age and human check. Terminating the anonymous profile logs the burner out, and Sniffies deletes it.")
                .font(.footnote)
                .foregroundStyle(Color.cbMuted)
            HStack(spacing: 8) {
                Circle().fill(model.accountColor("anon")).frame(width: 14, height: 14)
                Text("Profile color").font(.subheadline)
                Spacer()
                AccountColorPicker(accountKey: "anon")
            }
            if model.anonymousMode {
                Text("The anonymous profile is summoned. Pick it in the chat bar switch when you want to send as the anonymous profile.")
                    .font(.footnote.bold())
                    .foregroundStyle(model.accountColor("anon"))
                Button(role: .destructive) {
                    confirmTerminate = true
                } label: {
                    Label(busy ? "Terminating…" : "Terminate anon profile", systemImage: "xmark.circle")
                }
                .buttonStyle(.bordered)
                .disabled(busy)
            } else {
                Button {
                    summon()
                } label: {
                    Label(busy ? "Summoning…" : "Summon anon profile", systemImage: "person.crop.circle.badge.plus")
                }
                .buttonStyle(.borderedProminent)
                .foregroundStyle(Color.cbInk)
                .disabled(busy)
            }
            if busy { ProgressView() }
            if let message {
                Text(message)
                    .font(.footnote)
                    .foregroundStyle(Color.cbDanger)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding()
        .background(Color.cbCard, in: RoundedRectangle(cornerRadius: 14))
        .sheet(isPresented: $showSetup) {
            AnonymousSetupView(
                onCookies: { cookies in
                    showSetup = false
                    Task { await startWith(cookies) }
                },
                onClose: { showSetup = false }
            )
        }
        .confirmationDialog("Terminate anon profile?", isPresented: $confirmTerminate, titleVisibility: .visible) {
            Button("Terminate", role: .destructive) {
                Task { await terminate() }
            }
        } message: {
            Text("Messages in the anonymous profile will be lost. Sniffies deletes the burner.")
        }
    }

    private func summon() {
        guard !busy else { return }
        message = nil
        if model.hasAnonymousBurner {
            Task { await enable() }
        } else {
            showSetup = true
        }
    }

    private func enable() async {
        busy = true
        defer { busy = false }
        do {
            try await model.enableAnonymousMode()
        } catch {
            message = error.localizedDescription
        }
    }

    private func startWith(_ cookies: [String: String]) async {
        guard !busy else { return }
        busy = true
        message = nil
        defer { busy = false }
        do {
            try await model.enableAnonymousWithCookies(cookies: cookies)
        } catch {
            message = error.localizedDescription
        }
    }

    private func terminate() async {
        guard !busy else { return }
        busy = true
        message = nil
        await model.disableAnonymousMode()
        busy = false
    }
}

/// Pick photos from the gallery to show on profiles that have no photo.
private struct DefaultProfilePhotosSection: View {
    @EnvironmentObject private var model: AppModel
    @ObservedObject private var store = DefaultPhotoStore.shared
    @State private var selected: [PhotosPickerItem] = []
    @State private var busy = false
    @State private var error: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Default profile photos").font(.headline)
            Text("Pick one or more photos from your gallery. They are shown, picked at random, on profiles that have no photo. They stay on this phone.")
                .font(.footnote)
                .foregroundStyle(Color.cbMuted)
            if !store.names.isEmpty {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 10) {
                        ForEach(store.names, id: \.self) { name in
                            LocalFileImage(path: store.path(for: name))
                                .frame(width: 72, height: 72)
                                .clipShape(RoundedRectangle(cornerRadius: 10))
                                .overlay(RoundedRectangle(cornerRadius: 10).stroke(Color.cbLine))
                                .overlay(alignment: .topTrailing) {
                                    Button {
                                        model.removeDefaultProfilePhoto(name)
                                    } label: {
                                        Image(systemName: "xmark.circle.fill")
                                            .font(.title3)
                                            .foregroundStyle(.white, Color.black.opacity(0.7))
                                    }
                                    .buttonStyle(.plain)
                                    .padding(2)
                                    .accessibilityLabel("Remove default photo")
                                }
                        }
                    }
                    .padding(.vertical, 2)
                }
                Button("Clear all", role: .destructive) {
                    model.clearDefaultProfilePhotos()
                }
                .buttonStyle(.bordered)
            }
            HStack(spacing: 10) {
                PhotosPicker(
                    selection: $selected,
                    maxSelectionCount: max(1, DefaultPhotoStore.limit - store.names.count),
                    matching: .images
                ) {
                    Label("Choose photos", systemImage: "photo.on.rectangle")
                }
                .buttonStyle(.borderedProminent)
                .foregroundStyle(Color.cbInk)
                .disabled(busy || store.names.count >= DefaultPhotoStore.limit)
                if busy { ProgressView() }
            }
            Text("\(store.names.count) of \(DefaultPhotoStore.limit) photos added.")
                .font(.footnote)
                .foregroundStyle(Color.cbMuted)
            if let error {
                Text(error)
                    .font(.footnote)
                    .foregroundStyle(Color.cbDanger)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding()
        .background(Color.cbCard, in: RoundedRectangle(cornerRadius: 14))
        .onChange(of: selected) { _, items in
            Task { await importPhotos(items) }
        }
    }

    private func importPhotos(_ items: [PhotosPickerItem]) async {
        guard !items.isEmpty else { return }
        busy = true
        error = nil
        defer {
            busy = false
            selected = []
        }
        for item in items {
            do {
                guard let data = try await item.loadTransferable(type: Data.self), !data.isEmpty else {
                    error = "Could not read one of the photos."
                    continue
                }
                try model.addDefaultProfilePhoto(data: data)
            } catch {
                self.error = error.localizedDescription
                break
            }
        }
    }
}

/// Sign-in form for one network, or who is signed in with a sign-out button.
struct SignInCard: View {
    @EnvironmentObject private var model: AppModel
    let source: Source

    @State private var email = ""
    @State private var password = ""
    @State private var busy = false
    @State private var error: String?
    @State private var needsVerification = false
    @State private var countryCode = ""
    @State private var phone = ""
    @State private var smsCode = ""
    @State private var codeSent = false
    @State private var info: String?

    private var signedInAs: String? {
        source == .sniffies ? model.sniffiesEmail : model.grindrEmail
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Circle().fill(Color.of(source)).frame(width: 10, height: 10)
                Text(source.label).font(.headline)
                Spacer()
            }
            if source == .sniffies && model.anonymousMode {
                Text("Anonymous profile is summoned. Signed in as Anonymous burner.")
                    .font(.subheadline.bold())
                    .foregroundStyle(Color.cbBlue)
                Text("Terminate the anonymous profile in Accounts to remove it. Save people you want to keep as favorites.")
                    .font(.footnote)
                    .foregroundStyle(Color.cbMuted)
            } else if let signedInAs {
                Text("Signed in as \(signedInAs)")
                    .font(.subheadline)
                    .foregroundStyle(Color.cbMuted)
                if source == .grindr {
                    HStack(spacing: 8) {
                        Circle().fill(model.accountColor("grindr")).frame(width: 12, height: 12)
                        Text("Profile color").font(.subheadline)
                        Spacer()
                        AccountColorPicker(accountKey: "grindr")
                    }
                }
                HStack {
                    if source == .sniffies {
                        NavigationLink {
                            EditSniffiesProfileView(accountKey: model.sniffiesAccounts.first?.key ?? "s1")
                        } label: {
                            Label("Edit profile", systemImage: "pencil")
                        }
                        .buttonStyle(.borderedProminent)
                        .foregroundStyle(Color.cbInk)
                    }
                    Button("Sign out", role: .destructive) {
                        Task { await model.signOut(source) }
                    }
                    .buttonStyle(.bordered)
                }
            } else if needsVerification {
                Text("Grindr needs to check the phone number on this account. Grindr sends a text code. Enter the country code (for example 1) and the phone number.")
                    .font(.footnote)
                    .foregroundStyle(Color.cbMuted)
                HStack(spacing: 8) {
                    TextField("Country code", text: $countryCode)
                        .keyboardType(.numberPad)
                        .padding(10)
                        .frame(width: 130)
                        .background(Color.cbBackground, in: RoundedRectangle(cornerRadius: 10))
                    TextField("Phone number", text: $phone)
                        .keyboardType(.phonePad)
                        .padding(10)
                        .background(Color.cbBackground, in: RoundedRectangle(cornerRadius: 10))
                }
                if let info {
                    Text(info).font(.footnote).foregroundStyle(Color.cbMuted)
                }
                if codeSent {
                    TextField("Text code", text: $smsCode)
                        .keyboardType(.numberPad)
                        .textContentType(.oneTimeCode)
                        .padding(10)
                        .background(Color.cbBackground, in: RoundedRectangle(cornerRadius: 10))
                    Button {
                        Task { await verify() }
                    } label: {
                        HStack {
                            if busy { ProgressView().tint(Color.cbInk) }
                            Text("Verify and sign in").bold()
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 10)
                        .background(Color.cbBlue, in: RoundedRectangle(cornerRadius: 10))
                        .foregroundStyle(Color.cbInk)
                    }
                    .buttonStyle(.plain)
                    .disabled(busy || smsCode.trimmingCharacters(in: .whitespaces).isEmpty)
                }
                Button {
                    Task { await sendCode() }
                } label: {
                    HStack {
                        if busy { ProgressView().tint(Color.cbInk) }
                        Text(codeSent ? "Send code again" : "Send text code").bold()
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 10)
                    .background(Color.cbBlue, in: RoundedRectangle(cornerRadius: 10))
                    .foregroundStyle(Color.cbInk)
                }
                .buttonStyle(.plain)
                .disabled(busy || countryCode.isEmpty || phone.isEmpty)
                if let error {
                    Text(error).font(.footnote).foregroundStyle(Color.cbDanger)
                }
                Button("Cancel") {
                    resetVerification()
                }
                .buttonStyle(.bordered)
                .disabled(busy)
            } else {
                TextField("Email", text: $email)
                    .emailField()
                    .padding(10)
                    .background(Color.cbBackground, in: RoundedRectangle(cornerRadius: 10))
                SecureField("Password", text: $password)
                    .textContentType(.password)
                    .padding(10)
                    .background(Color.cbBackground, in: RoundedRectangle(cornerRadius: 10))
                    .onSubmit { Task { await signIn() } }
                if let error {
                    Text(error).font(.footnote).foregroundStyle(Color.cbDanger)
                }
                Button {
                    Task { await signIn() }
                } label: {
                    HStack {
                        if busy { ProgressView().tint(Color.cbInk) }
                        Text("Sign in to \(source.label)").bold()
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 10)
                    .background(Color.cbBlue, in: RoundedRectangle(cornerRadius: 10))
                    .foregroundStyle(Color.cbInk)
                }
                .buttonStyle(.plain)
                .disabled(busy || email.isEmpty || password.isEmpty)
            }
        }
        .padding()
        .background(Color.cbCard, in: RoundedRectangle(cornerRadius: 14))
    }

    private func signIn() async {
        guard !busy, !email.isEmpty, !password.isEmpty else { return }
        busy = true
        error = nil
        defer { busy = false }
        do {
            try await model.signIn(source, email: email, password: password)
            password = ""
            needsVerification = false
        } catch let need as GrindrVerificationNeeded {
            needsVerification = true
            codeSent = false
            info = nil
            self.error = need.errorDescription
        } catch {
            self.error = error.localizedDescription
        }
    }

    private func sendCode() async {
        guard !busy else { return }
        busy = true
        error = nil
        info = nil
        defer { busy = false }
        do {
            info = try await model.sendGrindrCode(countryCode: countryCode, phoneNumber: phone)
            smsCode = ""
            codeSent = true
        } catch {
            info = nil
            self.error = error.localizedDescription
        }
    }

    private func verify() async {
        guard !busy else { return }
        busy = true
        error = nil
        defer { busy = false }
        do {
            try await model.verifyGrindrCode(countryCode: countryCode, phoneNumber: phone, code: smsCode)
            resetVerification()
        } catch {
            self.error = error.localizedDescription
        }
    }

    private func resetVerification() {
        needsVerification = false
        codeSent = false
        countryCode = ""
        phone = ""
        smsCode = ""
        info = nil
        error = nil
        password = ""
        Task { await model.cancelGrindrVerification() }
    }
}

/// Changes the Home Screen artwork only. The system still shows the app name.
private struct DiscreetIconSettings: View {
    @Environment(\.scenePhase) private var scenePhase
    @State private var currentIcon: String?
    @State private var changingIcon = false
    @State private var changeFailed = false
    private let discreetIcon = "DiscreetIcon"

    var body: some View {
        if UIApplication.shared.supportsAlternateIcons {
            VStack(alignment: .leading, spacing: 10) {
                Text("Home Screen icon").font(.headline)
                Text("Use a neutral icon without changing the app name or notifications.")
                    .font(.footnote)
                    .foregroundStyle(Color.cbMuted)
                Button(currentIcon == discreetIcon ? "Restore original icon" : "Use neutral icon") {
                    changeIcon(to: currentIcon == discreetIcon ? nil : discreetIcon)
                }
                .buttonStyle(.bordered)
                .disabled(changingIcon)
                if changeFailed {
                    Text("The icon couldn’t be changed. Try again from the app.")
                        .font(.footnote)
                        .foregroundStyle(Color.cbDanger)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding()
            .background(Color.cbCard, in: RoundedRectangle(cornerRadius: 14))
            .onAppear { currentIcon = UIApplication.shared.alternateIconName }
            .onChange(of: scenePhase) { _, phase in
                if phase == .active { currentIcon = UIApplication.shared.alternateIconName }
            }
        }
    }

    private func changeIcon(to name: String?) {
        changingIcon = true
        changeFailed = false
        UIApplication.shared.setAlternateIconName(name) { error in
            let failed = error != nil
            Task { @MainActor in
                currentIcon = UIApplication.shared.alternateIconName
                changeFailed = failed
                changingIcon = false
            }
        }
    }
}
