import SwiftUI
import UIKit
import WidgetKit

struct AccountsView: View {
    @EnvironmentObject private var model: AppModel
    @AppStorage(WidgetStyleKeys.theme, store: WidgetStore.defaults) private var widgetTheme = WidgetThemeChoice.steel.rawValue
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
    @State private var showAnonymousSetup = false
    @State private var anonymousBusy = false
    @State private var anonymousMessage: String?

    var body: some View {
        ScrollView {
            VStack(spacing: 16) {
                SignInCard(source: .sniffies)
                SignInCard(source: .grindr)

                VStack(alignment: .leading, spacing: 10) {
                    Toggle(isOn: Binding(get: { model.anonymousMode }, set: { on in Task { await toggleAnonymous(on) } })) {
                        Text("Anonymous mode").font(.headline)
                    }
                    .disabled(anonymousBusy)
                    Text("This mode summons an anonymous burner account and takes your main account temporarily ‘logged out’ so that you can message someone anonymously. If you have someone specific and you don’t want to lose their profile, save them as a favorite and their profile will persist indefinitely.")
                        .font(.footnote)
                        .foregroundStyle(Color.cbMuted)
                    Text("The first time, a browser page opens. Tap Use Anonymously, confirm your birth year and that you are 18+, and finish the shape check. This is Sniffies’ own age and human check. Turning Anonymous mode off logs the burner out, and Sniffies deletes it.")
                        .font(.footnote)
                        .foregroundStyle(Color.cbMuted)
                    if model.anonymousMode {
                        Text("Anonymous burner is active. Your main Sniffies account is signed out for now.")
                            .font(.footnote.bold())
                            .foregroundStyle(Color.cbBlue)
                    }
                    if anonymousBusy { ProgressView() }
                    if let anonymousMessage {
                        Text(anonymousMessage)
                            .font(.footnote)
                            .foregroundStyle(Color.cbDanger)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding()
                .background(Color.cbCard, in: RoundedRectangle(cornerRadius: 14))

                VStack(alignment: .leading, spacing: 10) {
                    Text("Blocked pairs").font(.headline)
                    Text("Your Sniffies blocked pair list. Each blocked UID opens with profile info that is pulled with the anonymous burner.")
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
                    }
                    .pickerStyle(.menu)
                    Text((WidgetThemeChoice(rawValue: widgetTheme) ?? .steel).detail)
                        .font(.footnote)
                        .foregroundStyle(Color.cbMuted)
                    Toggle(isOn: $networkLogos) {
                        Text("Show network logos").font(.headline)
                    }
                    Text("A tiny Sniffies or Grindr logo marks each profile. When off, the network shows as plain small text. Online profiles show a light green glow around their name.")
                        .font(.footnote)
                        .foregroundStyle(Color.cbMuted)
                    Text("The theme and network logos show in the app and widgets. Each widget can pick its own theme too: touch and hold the widget, then tap Edit Widget.")
                        .font(.footnote)
                        .foregroundStyle(Color.cbMuted)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding()
                .background(Color.cbCard, in: RoundedRectangle(cornerRadius: 14))
                .onChange(of: widgetTheme) { _, _ in WidgetCenter.shared.reloadAllTimelines() }
                .onChange(of: networkLogos) { _, _ in WidgetCenter.shared.reloadAllTimelines() }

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
                    Text("In the Bark app home screen, copy the push key or example URL. Do not use the Device Token from Bark settings. Leave the server empty for api.day.app. Alerts arrive when a new message comes in while fagbook is open or kept active in the background.")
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

                Text("fagbook \(Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "") · Sign-ins are kept in this phone's Keychain and sent only to Sniffies and Grindr.")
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
        .sheet(isPresented: $showAnonymousSetup) {
            AnonymousSetupView(
                onCookies: { cookies in
                    showAnonymousSetup = false
                    Task { await startAnonymousWith(cookies) }
                },
                onClose: { showAnonymousSetup = false }
            )
        }
    }

    private func toggleAnonymous(_ on: Bool) async {
        guard !anonymousBusy else { return }
        anonymousMessage = nil
        if on {
            if model.hasAnonymousBurner {
                anonymousBusy = true
                defer { anonymousBusy = false }
                do {
                    try await model.enableAnonymousMode()
                } catch {
                    anonymousMessage = error.localizedDescription
                }
            } else {
                showAnonymousSetup = true
            }
        } else {
            anonymousBusy = true
            await model.disableAnonymousMode()
            anonymousBusy = false
        }
    }

    private func startAnonymousWith(_ cookies: [String: String]) async {
        guard !anonymousBusy else { return }
        anonymousBusy = true
        defer { anonymousBusy = false }
        do {
            try await model.enableAnonymousWithCookies(cookies: cookies)
        } catch {
            anonymousMessage = error.localizedDescription
        }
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
                Text("Anonymous mode is on. Signed in as Anonymous burner.")
                    .font(.subheadline.bold())
                    .foregroundStyle(Color.cbBlue)
                Text("Your main Sniffies account is signed out for now. Turn off Anonymous mode below to return to it. Save people you want to keep as favorites.")
                    .font(.footnote)
                    .foregroundStyle(Color.cbMuted)
            } else if let signedInAs {
                Text("Signed in as \(signedInAs)")
                    .font(.subheadline)
                    .foregroundStyle(Color.cbMuted)
                HStack {
                    if source == .sniffies {
                        NavigationLink {
                            EditSniffiesProfileView()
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
