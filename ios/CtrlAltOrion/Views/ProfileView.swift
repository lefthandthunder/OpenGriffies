import SwiftUI

struct ProfileView: View {
    @EnvironmentObject private var model: AppModel
    @EnvironmentObject private var router: Router
    @Environment(\.dismiss) private var dismiss
    let card: Card

    @State private var profile: Profile?
    @State private var error: String?
    @State private var confirmBlock = false
    @State private var blocking = false
    @State private var haremBusy = false
    @State private var photoIndex = 0
    @State private var gallery: GalleryStart?

    private var hared: Bool { model.isHared(card) }

    private var photos: [[URL]] {
        if let photos = profile?.photos, !photos.isEmpty { return photos }
        if !card.photo.isEmpty { return [card.photo] }
        if let incoming = model.incomingPhotoURL(source: card.source, userId: card.id) { return [[incoming]] }
        return [[]]
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                TabView(selection: $photoIndex) {
                    ForEach(photos.indices, id: \.self) { index in
                        RemoteImage(urls: photos[index],
                                    onTap: openGallery(index),
                                    seed: card.id)
                            .clipped()
                            .tag(index)
                    }
                }
                #if os(iOS)
                .tabViewStyle(.page(indexDisplayMode: photos.count > 1 ? .always : .never))
                #endif
                .aspectRatio(4 / 5, contentMode: .fit)
                .background(Color.cbCard)
                .overlay(alignment: .bottomTrailing) {
                    if photos.count > 1 {
                        Text("\(min(photoIndex, photos.count - 1) + 1) / \(photos.count)")
                            .font(.caption.bold())
                            .padding(.horizontal, 8)
                            .padding(.vertical, 4)
                            .background(.black.opacity(0.65), in: Capsule())
                            .foregroundStyle(.white)
                            .padding(10)
                            .allowsHitTesting(false)
                    }
                }

                VStack(alignment: .leading, spacing: 12) {
                    HStack(spacing: 8) {
                        Text(heading).font(.title2.bold()).onlineGlow(profile?.online ?? card.online)
                        Spacer()
                        SourceTag(source: card.source, tint: model.accountColor(card.source == .grindr ? "grindr" : (card.accountKey.isEmpty ? nil : card.accountKey)))
                    }
                    if let label = rightNowLabel(profile?.rightNow ?? card.rightNow) {
                        HStack(spacing: 8) {
                            Image(systemName: label == "Hosting" ? "house.fill" : "bolt.fill")
                                .foregroundStyle(Color.cbHosting)
                            Text(label)
                                .font(.subheadline.bold())
                                .foregroundStyle(Color.cbHosting)
                            Spacer()
                        }
                        .padding(10)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(Color.cbHosting.opacity(0.16), in: RoundedRectangle(cornerRadius: 12))
                    }
                    if let spot {
                        NavigationLink(value: Route.profileSpot(spot)) {
                            HStack(spacing: 12) {
                                Image(systemName: "mappin.and.ellipse")
                                    .font(.title2)
                                    .foregroundStyle(Color.cbBlue)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(distanceText)
                                        .font(.headline)
                                    if !spot.neighborhood.isEmpty {
                                        Text(spot.neighborhood)
                                            .font(.subheadline)
                                            .foregroundStyle(Color.cbMuted)
                                    }
                                    Text("Tap to see on map and get directions")
                                        .font(.caption)
                                        .foregroundStyle(Color.cbMuted)
                                }
                                Spacer(minLength: 8)
                                Image(systemName: "chevron.right")
                                    .font(.footnote.weight(.semibold))
                                    .foregroundStyle(Color.cbMuted)
                            }
                            .padding(12)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(Color.cbCard, in: RoundedRectangle(cornerRadius: 12))
                            .overlay(RoundedRectangle(cornerRadius: 12).stroke(Color.cbLine))
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("\(distanceText). \(spot.neighborhood). See on map and get directions")
                    }

                    let blurb = profile?.blurb ?? card.blurb
                    if !blurb.isEmpty {
                        Text(blurb)
                    }

                    NavigationLink(value: Route.chat(model.chatTarget(for: card, profile: profile))) {
                        Label("Message", systemImage: "bubble.left.fill")
                            .font(.headline)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 12)
                            .background(Color.cbBlue, in: RoundedRectangle(cornerRadius: 12))
                            .foregroundStyle(Color.cbInk)
                    }
                    .buttonStyle(.plain)

                    if let error {
                        Text(error).font(.footnote).foregroundStyle(Color.cbDanger)
                    }

                    if let stats = profile?.stats, !stats.isEmpty {
                        VStack(spacing: 0) {
                            ForEach(stats, id: \.self) { row in
                                HStack(alignment: .top) {
                                    Text(row.label).foregroundStyle(Color.cbMuted)
                                    Spacer(minLength: 16)
                                    Text(row.value).multilineTextAlignment(.trailing)
                                }
                                .font(.subheadline)
                                .padding(.vertical, 8)
                                Divider().overlay(Color.cbLine)
                            }
                        }
                    } else if profile == nil && error == nil {
                        ProgressView().frame(maxWidth: .infinity)
                    }

                    Button(role: .destructive) {
                        confirmBlock = true
                    } label: {
                        Label(blocking ? "Blocking…" : "Block", systemImage: "hand.raised.fill")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.bordered)
                    .disabled(blocking)
                    .padding(.top, 8)
                }
                .padding(.horizontal)
                .padding(.bottom, 24)
            }
        }
        .background(Color.cbBackground)
        .navigationTitle("")
        .inlineTitle()
        .toolbar {
            ToolbarItem(placement: .principal) {
                Text(heading)
                    .font(.headline)
                    .foregroundStyle(Color.cbText)
                    .onlineGlow(profile?.online ?? card.online)
            }
            ToolbarItemGroup(placement: .primaryAction) {
                Button {
                    Task { await toggleHarem() }
                } label: {
                    if haremBusy {
                        ProgressView()
                    } else {
                        Image(systemName: hared ? "heart.fill" : "heart")
                            .foregroundStyle(hared ? Color.cbDanger : Color.cbBlue)
                    }
                }
                .disabled(haremBusy)
                .accessibilityLabel(hared ? "Remove from Harem" : "Add to Harem")
                Menu {
                    if card.source == .sniffies {
                        Button { copyLink() } label: {
                            Label("Copy profile link", systemImage: "doc.on.doc")
                        }
                        Button { pasteLink() } label: {
                            Label("Paste profile link", systemImage: "doc.on.clipboard")
                        }
                    }
                    Button {
                        Task { await toggleHarem() }
                    } label: {
                        Label(hared ? "Remove from Harem" : "Add to Harem", systemImage: hared ? "heart.slash" : "heart")
                    }
                } label: {
                    Image(systemName: "ellipsis.circle")
                }
                .accessibilityLabel("More actions")
            }
        }
        .confirmationDialog("Block this profile on \(card.source.label)?", isPresented: $confirmBlock, titleVisibility: .visible) {
            Button("Block", role: .destructive) { Task { await block() } }
        }
        .task(id: card.id) {
            profile = nil
            photoIndex = 0
            error = nil
            do {
                profile = try await model.profile(for: card)
            } catch {
                self.error = error.localizedDescription
            }
        }
        .onChange(of: photos.count) { _, count in
            if photoIndex >= count { photoIndex = max(0, count - 1) }
        }
        .fullScreenCover(item: $gallery) { start in
            ProfileGalleryViewer(photos: photos, start: start.index)
        }
    }

    private func openGallery(_ index: Int) -> (() -> Void)? {
        guard index < photos.count, !photos[index].isEmpty else { return nil }
        return { gallery = GalleryStart(index: index) }
    }

    private var heading: String {
        let name = profile?.name.isEmpty == false ? profile!.name : card.name
        let age = (profile?.age ?? card.age).map(String.init)
        return [name.isEmpty ? nil : name, age].compactMap { $0 }.joined(separator: ", ").ifEmpty(card.source.label)
    }

    private var displayName: String {
        let name = profile?.name.isEmpty == false ? profile!.name : card.name
        return name.isEmpty ? card.source.label : name
    }

    private var distanceText: String {
        if let miles = Units.miles(profile?.distanceMiles ?? card.distanceMiles) {
            return "\(miles) away"
        }
        return "Distance not shared"
    }

    private var spot: ProfileSpot? {
        let lat = profile?.latitude
        let lng = profile?.longitude
        let miles = profile?.distanceMiles ?? card.distanceMiles
        let hood = profile?.neighborhood ?? ""
        guard miles != nil || !hood.isEmpty || (lat != nil && lng != nil) else { return nil }
        return ProfileSpot(name: displayName, neighborhood: hood, distanceMiles: miles, latitude: lat, longitude: lng)
    }

    private func toggleHarem() async {
        haremBusy = true
        defer { haremBusy = false }
        await model.toggleHarem(card: card, profile: profile)
    }

    private func copyLink() {
        let link = ProfileLink.string(for: card.id)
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

    private func block() async {
        blocking = true
        defer { blocking = false }
        do {
            try await model.block(card)
            dismiss()
        } catch {
            self.error = error.localizedDescription
        }
    }
}

extension String {
    func ifEmpty(_ fallback: String) -> String { isEmpty ? fallback : self }
}

/// Which photo a tap on the profile pager opened.
private struct GalleryStart: Identifiable {
    let id = UUID()
    let index: Int
}

/// All of a person's photos in one full-screen pager, starting at the tapped one.
private struct ProfileGalleryViewer: View {
    let photos: [[URL]]
    @State private var index: Int
    @Environment(\.dismiss) private var dismiss

    init(photos: [[URL]], start: Int) {
        self.photos = photos
        _index = State(initialValue: min(max(0, start), max(0, photos.count - 1)))
    }

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            TabView(selection: $index) {
                ForEach(photos.indices, id: \.self) { page in
                    RemoteImage(urls: photos[page], fill: false, privacy: false)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .tag(page)
                }
            }
            #if os(iOS)
            .tabViewStyle(.page(indexDisplayMode: .always))
            #endif
            VStack {
                HStack {
                    Text("\(min(index, max(0, photos.count - 1)) + 1) / \(photos.count)")
                        .font(.caption.bold())
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .background(.black.opacity(0.55), in: Capsule())
                        .foregroundStyle(.white)
                    Spacer()
                    Button {
                        dismiss()
                    } label: {
                        Image(systemName: "xmark")
                            .font(.headline)
                            .foregroundStyle(.white)
                            .frame(width: 40, height: 40)
                            .background(.black.opacity(0.55), in: Circle())
                    }
                    .accessibilityLabel("Close photos")
                }
                Spacer()
            }
            .padding()
        }
        .background(Color.black)
    }
}
