import SwiftUI

/// A Sniffies Place page: photos, details, who is there, the Place Wall chat,
/// Apple Maps transit directions, and an AI chat about the venue.
struct PlaceDetailView: View {
    @EnvironmentObject private var model: AppModel
    let place: Place

    @State private var detail: PlaceDetail?
    @State private var error: String?
    @State private var draft = ""
    @State private var sending = false
    @State private var loaded = false

    @State private var aiMode = false
    @State private var aiTurns: [AwayTurn] = []
    @State private var aiLoading = false
    @State private var aiError: String?

    private var photos: [[URL]] {
        if let detail, !detail.photos.isEmpty { return detail.photos }
        return place.photo.isEmpty ? [] : [place.photo]
    }

    private var directionsURL: URL? {
        detail?.directionsURL ?? place.directionsURL
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                if !photos.isEmpty {
                    TabView {
                        ForEach(photos.indices, id: \.self) { index in
                            RemoteImage(urls: photos[index])
                                .clipped()
                        }
                    }
                    #if os(iOS)
                    .tabViewStyle(.page(indexDisplayMode: photos.count > 1 ? .always : .never))
                    #endif
                    .aspectRatio(4 / 3, contentMode: .fit)
                    .background(Color.cbCard)
                    .clipShape(RoundedRectangle(cornerRadius: 12))
                }

                header

                if let url = directionsURL {
                    Link(destination: url) {
                        Label("Get directions", systemImage: "arrow.triangle.turn.up.right.diamond.fill")
                            .font(.headline)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 12)
                            .background(Color.cbBlue, in: RoundedRectangle(cornerRadius: 12))
                            .foregroundStyle(Color.cbInk)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Get transit directions to \(place.name) in Apple Maps")
                }

                if let detail {
                    infoLines(detail)
                    if !detail.people.isEmpty {
                        peopleRow(detail.people)
                    }
                    chatSection(detail)
                } else if error == nil {
                    ProgressView().frame(maxWidth: .infinity)
                }

                if let error {
                    Text(error)
                        .font(.footnote)
                        .foregroundStyle(Color.cbDanger)
                }

                composer
            }
            .padding(.horizontal)
            .padding(.bottom, 24)
        }
        .background(Color.cbBackground)
        .navigationTitle(place.name)
        .inlineTitle()
        .hideKeyboardButton()
        .task {
            while !Task.isCancelled {
                await load()
                try? await Task.sleep(for: .seconds(10))
            }
        }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(place.name)
                .font(.title2.bold())
            Text(headerBits)
                .font(.subheadline)
                .foregroundStyle(Color.cbMuted)
            if let detail, !detail.address.isEmpty {
                Label(detail.address, systemImage: "mappin")
                    .font(.subheadline)
                    .foregroundStyle(Color.cbMuted)
            }
        }
    }

    private var headerBits: String {
        var parts: [String] = []
        let type = detail?.type ?? place.type
        if !type.isEmpty { parts.append(type) }
        if let miles = Units.miles(place.distanceMiles) { parts.append(miles) }
        let visitors = detail?.visitors ?? place.visitors
        if visitors > 0 { parts.append("\(visitors) here") }
        return parts.joined(separator: " · ")
    }

    @ViewBuilder
    private func infoLines(_ detail: PlaceDetail) -> some View {
        let lines = [detail.description, detail.summary].filter { !$0.isEmpty }
        if !lines.isEmpty || detail.campus || detail.darkroom || detail.visits > 0 {
            VStack(alignment: .leading, spacing: 8) {
                ForEach(lines, id: \.self) { line in
                    Text(line)
                        .font(.subheadline)
                        .foregroundStyle(Color.cbText)
                }
                if detail.campus || detail.darkroom || detail.visits > 0 {
                    Text(metaBits(detail))
                        .font(.caption)
                        .foregroundStyle(Color.cbMuted)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(12)
            .background(Color.cbCard, in: RoundedRectangle(cornerRadius: 12))
        }
    }

    private func metaBits(_ detail: PlaceDetail) -> String {
        var bits: [String] = []
        if detail.campus { bits.append("Campus") }
        if detail.darkroom { bits.append("Darkroom") }
        if detail.visits > 0 { bits.append("\(detail.visits) recorded visits") }
        return bits.joined(separator: " · ")
    }

    private func peopleRow(_ people: [PlacePerson]) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Here now")
                .font(.headline)
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(people) { person in
                        VStack(spacing: 3) {
                            RemoteImage(urls: person.photo, eyeSize: 20)
                                .frame(width: 46, height: 46)
                                .clipShape(Circle())
                                .overlay(Circle().stroke(Color.cbSniffies, lineWidth: 1.5))
                            if let age = person.age {
                                Text("\(age)")
                                    .font(.caption2)
                                    .foregroundStyle(Color.cbMuted)
                                    .onlineGlow(person.online)
                            }
                        }
                    }
                }
            }
        }
    }

    private func chatSection(_ detail: PlaceDetail) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(aiMode ? "Ask AI" : "Place chat")
                    .font(.headline)
                Spacer()
                Button {
                    toggleAI()
                } label: {
                    Image(systemName: "sparkles")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(aiMode ? Color.cbInk : Color.cbBlue)
                        .frame(width: 32, height: 32)
                        .background(aiMode ? Color.cbBlue : Color.cbBackground, in: Circle())
                        .overlay(Circle().stroke(Color.cbLine))
                }
                .buttonStyle(.plain)
                .accessibilityLabel(aiMode ? "Show place chat" : "Ask AI about this place")
            }
            if aiMode {
                aiChat(detail)
            } else if detail.messages.isEmpty {
                Text("No place chat yet.")
                    .font(.subheadline)
                    .foregroundStyle(Color.cbMuted)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.vertical, 6)
            } else {
                LazyVStack(spacing: 10) {
                    ForEach(detail.messages) { post in
                        CommunityRow(post: post)
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(12)
        .background(Color.cbCard, in: RoundedRectangle(cornerRadius: 12))
    }

    @ViewBuilder
    private func aiChat(_ detail: PlaceDetail) -> some View {
        if aiTurns.isEmpty && aiLoading {
            HStack(spacing: 8) {
                ProgressView()
                Text("Summarizing this place…")
                    .font(.subheadline)
                    .foregroundStyle(Color.cbMuted)
            }
            .padding(.vertical, 6)
        } else if aiTurns.isEmpty && !model.hasAIKey {
            Text("Add your AI API key in Accounts to ask about this place.")
                .font(.subheadline)
                .foregroundStyle(Color.cbMuted)
                .padding(.vertical, 6)
        } else if !aiTurns.isEmpty {
            VStack(alignment: .leading, spacing: 8) {
                ForEach(aiTurns.indices, id: \.self) { index in
                    let turn = aiTurns[index]
                    HStack {
                        if turn.role == "user" { Spacer(minLength: 30) }
                        Text(turn.content)
                            .font(.subheadline)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 7)
                            .background(turn.role == "user" ? Color.cbBlue : Color.cbBackground, in: RoundedRectangle(cornerRadius: 12))
                            .foregroundStyle(turn.role == "user" ? Color.cbInk : Color.cbText)
                            .textSelection(.enabled)
                        if turn.role != "user" { Spacer(minLength: 30) }
                    }
                }
                if aiLoading {
                    HStack(spacing: 6) {
                        ProgressView()
                        Text("Thinking…")
                            .font(.footnote)
                            .foregroundStyle(Color.cbMuted)
                    }
                }
            }
        }
        if let aiError {
            Text(aiError)
                .font(.footnote)
                .foregroundStyle(Color.cbDanger)
        }
    }

    private var composer: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .bottom, spacing: 8) {
                TextField(aiMode ? "Ask about this place" : "Message this place", text: $draft, axis: .vertical)
                    .lineLimit(1...5)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 9)
                    .background(Color.cbCard, in: RoundedRectangle(cornerRadius: 20))
                Button {
                    Task {
                        if aiMode { await askAI() } else { await send() }
                    }
                } label: {
                    Image(systemName: sending ? "ellipsis.circle.fill" : "arrow.up.circle.fill")
                        .font(.system(size: 32))
                        .foregroundStyle(Color.cbBlue)
                }
                .disabled(sending || draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
            if aiMode && !model.hasAIKey {
                Text("Add your AI API key in Accounts to ask about places.")
                    .font(.footnote)
                    .foregroundStyle(Color.cbMuted)
            }
        }
    }

    private func toggleAI() {
        withAnimation(.easeInOut(duration: 0.15)) { aiMode.toggle() }
        if aiMode && aiTurns.isEmpty && !aiLoading {
            Task { await summarize() }
        }
    }

    private func summarize() async {
        guard let detail else { return }
        aiLoading = true
        aiError = nil
        defer { aiLoading = false }
        let prompt = "Summarize this venue for me: what kind of place it is, who goes there, and anything useful to know."
        do {
            let reply = try await model.askAboutPlace(detail, place: place, question: prompt, history: [])
            aiTurns = [AwayTurn(role: "user", content: prompt), AwayTurn(role: "assistant", content: reply)]
        } catch {
            aiError = error.localizedDescription
        }
    }

    private func askAI() async {
        let text = draft.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty, let detail else { return }
        let history = aiTurns
        sending = true
        aiLoading = true
        aiError = nil
        draft = ""
        aiTurns.append(AwayTurn(role: "user", content: text))
        defer {
            aiLoading = false
            sending = false
        }
        do {
            let reply = try await model.askAboutPlace(detail, place: place, question: text, history: history)
            aiTurns.append(AwayTurn(role: "assistant", content: reply))
        } catch {
            aiError = error.localizedDescription
        }
    }

    private func load() async {
        do {
            detail = try await model.place(place.id)
            error = nil
        } catch {
            if !loaded { self.error = error.localizedDescription }
        }
        loaded = true
    }

    private func send() async {
        let text = draft
        guard !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }
        sending = true
        defer { sending = false }
        do {
            detail = try await model.sendPlaceMessage(place.id, text: text)
            draft = ""
            error = nil
        } catch {
            self.error = error.localizedDescription
        }
    }
}
