import SwiftUI

extension Color {
    /// The purple Grindr uses for the Hosting and Right Now emblems.
    static let cbHosting = Color(red: 0.694, green: 0.549, blue: 1.0)
}

/// Text for a Grindr Right Now state: "Hosting" for the purple house, "Right Now" for the lightning bolt.
func rightNowLabel(_ status: String?) -> String? {
    switch status?.uppercased() {
    case "HOSTING": return "Hosting"
    case "NOT_HOSTING": return "Right Now"
    default: return nil
    }
}

/// The Right Now and Albums controls in the Grindr part of the Accounts tab.
struct RightNowAccountsSection: View {
    @EnvironmentObject private var model: AppModel
    @State private var editing = false
    @State private var actionError: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Right Now").font(.headline)
            if let post = model.rightNowPost, post.isActive {
                Text(post.hosting ? "Your post is up with the 🏠 Hosting emblem." : "Your post is up as ⚡ Right Now.")
                    .font(.subheadline.bold())
                    .foregroundStyle(Color.cbHosting)
                if !post.text.isEmpty {
                    Text(post.text).font(.subheadline)
                }
                Toggle(isOn: Binding(get: { post.hosting }, set: { on in
                    Task { await setHosting(on) }
                })) {
                    Text("Hosting emblem (purple house)")
                }
                .disabled(model.rightNowBusy)
                HStack {
                    Button("Edit post") { editing = true }
                        .buttonStyle(.borderedProminent)
                        .foregroundStyle(Color.cbInk)
                        .disabled(model.rightNowBusy)
                    Button("End post", role: .destructive) {
                        Task { await end() }
                    }
                    .buttonStyle(.bordered)
                    .disabled(model.rightNowBusy)
                }
            } else {
                Text("Post to Grindr Right Now. Turn on Hosting to show the purple house emblem.")
                    .font(.footnote)
                    .foregroundStyle(Color.cbMuted)
                Button {
                    editing = true
                } label: {
                    Label("Post Right Now", systemImage: "bolt.fill")
                }
                .buttonStyle(.borderedProminent)
                .foregroundStyle(Color.cbInk)
                .disabled(model.rightNowBusy)
            }
            if let remaining = model.rightNowRemaining {
                Text("Right Now posts left on this account: \(remaining)")
                    .font(.caption)
                    .foregroundStyle(Color.cbMuted)
            }
            if let actionError {
                Text(actionError).font(.footnote).foregroundStyle(Color.cbDanger)
            }
            NavigationLink {
                AlbumsView()
            } label: {
                Label("Albums shared with you", systemImage: "photo.on.rectangle.angled")
            }
            .buttonStyle(.bordered)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding()
        .background(Color.cbCard, in: RoundedRectangle(cornerRadius: 14))
        .task { await model.refreshRightNow() }
        .sheet(isPresented: $editing) { RightNowComposerView() }
    }

    private func setHosting(_ on: Bool) async {
        actionError = nil
        do {
            try await model.setRightNowHosting(on)
        } catch {
            actionError = error.localizedDescription
        }
    }

    private func end() async {
        actionError = nil
        do {
            try await model.endRightNow()
        } catch {
            actionError = error.localizedDescription
        }
    }
}

struct RightNowComposerView: View {
    @EnvironmentObject private var model: AppModel
    @Environment(\.dismiss) private var dismiss
    @State private var text = ""
    @State private var hosting = false
    @State private var photo: Data?
    @State private var seeded = false
    @State private var busy = false
    @State private var error: String?
    @State private var showPicker = false

    private var current: RightNowPost? {
        model.rightNowPost?.isActive == true ? model.rightNowPost : nil
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("Post") {
                    TextField("What are you up to? (optional)", text: $text, axis: .vertical)
                        .onChange(of: text) { _, value in
                            if value.count > 140 { text = String(value.prefix(140)) }
                        }
                    Text("\(text.count)/140")
                        .font(.caption)
                        .foregroundStyle(Color.cbMuted)
                }
                Section("Emblem") {
                    Toggle("Hosting (purple house emblem)", isOn: $hosting)
                    Text(hosting
                         ? "This post shows the purple house. It tells people you are hosting."
                         : "This post shows the usual Right Now lightning emblem.")
                        .font(.caption)
                        .foregroundStyle(Color.cbMuted)
                }
                Section("Photo") {
                    Button(photo == nil ? "Add photo" : "Change photo") { showPicker = true }
                        .disabled(busy)
                    if photo != nil {
                        Button("Remove photo", role: .destructive) { photo = nil }
                            .disabled(busy)
                    }
                    if current != nil {
                        Text("Saving replaces the photo on your post.")
                            .font(.caption)
                            .foregroundStyle(Color.cbMuted)
                    }
                }
                if let error {
                    Section {
                        Text(error).foregroundStyle(Color.cbDanger)
                    }
                }
            }
            .navigationTitle(current != nil ? "Edit Right Now post" : "Post Right Now")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }.disabled(busy)
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(busy ? "Posting…" : (current != nil ? "Save" : "Post")) {
                        Task { await save() }
                    }
                    .disabled(busy)
                }
            }
            .sheet(isPresented: $showPicker) {
                PhotoPicker { data in
                    // ImagePrep throws for unreadable photos. Keep the sheet usable.
                    if let jpeg = try? ImagePrep.jpeg(data) { photo = jpeg }
                }
            }
            .onAppear {
                guard !seeded else { return }
                seeded = true
                if let post = current {
                    text = post.text
                    hosting = post.hosting
                }
            }
        }
        .preferredColorScheme(.dark)
    }

    private func save() async {
        busy = true
        error = nil
        do {
            try await model.saveRightNow(text: text, hosting: hosting, photo: photo)
            dismiss()
        } catch {
            self.error = error.localizedDescription
        }
        busy = false
    }
}

struct AlbumsView: View {
    @EnvironmentObject private var model: AppModel
    @State private var error: String?
    @State private var search = ""
    @State private var showMine = false

    private var matchingAlbums: [SharedAlbum] {
        let query = search.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !query.isEmpty else { return model.sharedAlbums }
        return model.sharedAlbums.filter {
            $0.name.localizedStandardContains(query) || $0.ownerName.localizedStandardContains(query)
        }
    }

    private let columns = [GridItem(.adaptive(minimum: 140), spacing: 10)]

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                if let error {
                    Text(error).font(.footnote).foregroundStyle(Color.cbDanger)
                }
                if model.loadingAlbums && model.sharedAlbums.isEmpty {
                    ProgressView().frame(maxWidth: .infinity).padding(.top, 30)
                } else if model.sharedAlbums.isEmpty {
                    Text(error == nil ? "No albums shared with you yet." : "Could not load albums.")
                        .foregroundStyle(Color.cbMuted)
                        .frame(maxWidth: .infinity)
                        .padding(.top, 30)
                } else {
                    LazyVGrid(columns: columns, spacing: 10) {
                        ForEach(matchingAlbums) { album in
                            NavigationLink {
                                AlbumView(item: album)
                            } label: {
                                AlbumTileView(album: album)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    if matchingAlbums.isEmpty {
                        Text("No matching albums.").foregroundStyle(Color.cbMuted)
                    }
                }
            }
            .padding(14)
        }
        .background(Color.cbBackground)
        .navigationTitle("Albums shared with you")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            if model.grindrEmail != nil {
                ToolbarItem(placement: .topBarTrailing) { Button("My albums") { showMine = true } }
            }
        }
        .sheet(isPresented: $showMine) {
            if let account = model.grindrEmail { MyGrindrAlbumsView(account: account) }
        }
        .onChange(of: model.grindrEmail) { _, _ in showMine = false }
        .searchable(text: $search, prompt: "Album or sender")
        .refreshable { await load() }
        .task { await load() }
    }

    private func load() async {
        error = nil
        do {
            try await model.loadAlbums()
        } catch {
            self.error = error.localizedDescription
        }
    }
}

private struct AlbumTileView: View {
    let album: SharedAlbum

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ZStack(alignment: .topTrailing) {
                RemoteImage(urls: album.cover.map { [$0] } ?? [], fill: true, seed: "album:\(album.albumId)")
                    .aspectRatio(1, contentMode: .fill)
                    .frame(maxWidth: .infinity)
                    .clipped()
                    .background(Color.cbBackground)
                if album.unseen {
                    Circle().fill(Color.cbBlue).frame(width: 10, height: 10).padding(6)
                }
            }
            VStack(alignment: .leading, spacing: 2) {
                Text(album.name.isEmpty ? "Album" : album.name)
                    .font(.footnote.weight(.semibold))
                    .lineLimit(1)
                Text(album.ownerName.isEmpty ? "Shared album" : album.ownerName)
                    .font(.caption)
                    .foregroundStyle(Color.cbMuted)
                    .lineLimit(1)
                let counts = [
                    album.imageCount > 0 ? "\(album.imageCount) photo\(album.imageCount == 1 ? "" : "s")" : nil,
                    album.videoCount > 0 ? "\(album.videoCount) video\(album.videoCount == 1 ? "" : "s")" : nil,
                ].compactMap { $0 }
                if !counts.isEmpty {
                    Text(counts.joined(separator: " · "))
                        .font(.caption)
                        .foregroundStyle(Color.cbMuted)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(8)
        }
        .background(Color.cbCard)
        .clipShape(RoundedRectangle(cornerRadius: 12))
    }
}

struct AlbumView: View {
    @EnvironmentObject private var model: AppModel
    let item: SharedAlbum

    @State private var album: AlbumDetail?
    @State private var error: String?
    @State private var viewing: PhotoView?

    private let columns = [GridItem(.adaptive(minimum: 110), spacing: 2)]

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 10) {
                if let error {
                    Text(error)
                        .foregroundStyle(Color.cbDanger)
                        .frame(maxWidth: .infinity)
                        .padding(.top, 30)
                } else if let album {
                    if album.locked {
                        Text("Locked or expired for this account. These are blurred previews only.")
                            .font(.caption)
                            .foregroundStyle(Color.cbMuted)
                    }
                    if album.content.isEmpty {
                        Text("This album is empty.")
                            .foregroundStyle(Color.cbMuted)
                            .frame(maxWidth: .infinity)
                            .padding(.top, 30)
                    } else {
                        LazyVGrid(columns: columns, spacing: 2) {
                            ForEach(album.content) { slide in
                                Button {
                                    guard !album.locked, !slide.isVideo else { return }
                                    viewing = PhotoView(urls: [slide.url])
                                } label: {
                                    ZStack {
                                        RemoteImage(urls: [slide.thumbUrl], fill: true, seed: "album:\(album.albumId):\(slide.contentId)")
                                            .aspectRatio(1, contentMode: .fill)
                                            .frame(maxWidth: .infinity)
                                            .clipped()
                                            .background(Color.cbCard)
                                        if slide.isVideo {
                                            Image(systemName: "play.fill")
                                                .font(.headline)
                                                .foregroundStyle(.white)
                                                .padding(8)
                                                .background(.black.opacity(0.55), in: Circle())
                                        }
                                    }
                                }
                                .buttonStyle(.plain)
                                .disabled(album.locked || slide.isVideo)
                            }
                        }
                    }
                } else {
                    ProgressView().frame(maxWidth: .infinity).padding(.top, 30)
                }
            }
            .padding(.horizontal, 4)
            .padding(.vertical, 10)
        }
        .background(Color.cbBackground)
        .navigationTitle(album?.name.isEmpty == false ? album!.name : (item.name.isEmpty ? "Album" : item.name))
        .navigationBarTitleDisplayMode(.inline)
        .task { await load() }
        .fullScreenCover(item: $viewing) { view in
            PhotoViewer(photo: view)
        }
    }

    private func load() async {
        error = nil
        do {
            album = try await model.openAlbum(item)
        } catch {
            self.error = error.localizedDescription
        }
    }
}


/// An account's own albums only. Sharing is only available from the open Grindr chat.
@MainActor
struct MyGrindrAlbumsView: View {
    let account: String
    var target: ChatTarget? = nil
    @EnvironmentObject private var model: AppModel
    @Environment(\.dismiss) private var dismiss
    @State private var albums: [OwnedAlbum]?
    @State private var selected: OwnedAlbum?
    @State private var photos: [DrawerPhoto]?
    @State private var selectedPhoto: DrawerPhoto?
    @State private var expiry: AlbumShareExpiry = .day
    @State private var creating = false
    @State private var name = ""
    @State private var busy = true
    @State private var error: String?
    @State private var notice: String?
    @State private var work: Task<Void, Never>?

    private var title: String {
        if let target { return "Share with \(target.title)" }
        if creating { return "New album" }
        if selected != nil { return "Add album photo" }
        return "My albums"
    }

    var body: some View {
        NavigationStack {
            Form {
                if busy { ProgressView() }
                if let error { Text(error).foregroundStyle(Color.cbDanger) }
                if let notice { Text(notice) }
                if creating {
                    TextField("Album name", text: $name)
                        .disabled(busy)
                } else if target == nil, let selected {
                    Section {
                        if let photos {
                            if photos.isEmpty { Text("No photos in your Grindr drawer.") }
                            ForEach(photos.indices, id: \.self) { index in
                                let photo = photos[index]
                                Button {
                                    selectedPhoto = photo
                                } label: {
                                    HStack {
                                        RemoteImage(urls: photo.urls).frame(width: 64, height: 64).clipped()
                                        Text("Saved photo \(index + 1)")
                                        Spacer()
                                        if selectedPhoto?.id == photo.id { Image(systemName: "checkmark") }
                                    }
                                }.disabled(busy)
                            }
                        } else if !busy {
                            Button("Reload photos") { run { photos = try await model.ownGrindrAlbumPhotos(account: account) } }
                        }
                    } header: { Text(selected.title) }
                    footer: { Text("Choose one of your saved Grindr chat photos.") }
                } else {
                    Section {
                        if target == nil {
                            Button("New album") { creating = true; notice = nil; error = nil }.disabled(busy)
                        }
                        if let albums {
                            if albums.isEmpty { Text("You don’t have any albums yet.") }
                            ForEach(albums) { album in
                                Button {
                                    selected = album
                                    notice = nil
                                    error = nil
                                    if target == nil {
                                        run { photos = try await model.ownGrindrAlbumPhotos(account: account) }
                                    }
                                } label: {
                                    HStack {
                                        VStack(alignment: .leading) {
                                            Text(album.title)
                                            Text(target != nil && !album.shareable ? "Not available to share" : "\(album.count) items")
                                                .font(.caption).foregroundStyle(.secondary)
                                        }
                                        Spacer()
                                        if target != nil && selected?.id == album.id { Image(systemName: "checkmark") }
                                    }
                                }.disabled(busy || (target != nil && !album.shareable))
                            }
                        } else if !busy {
                            Button("Reload albums") { run { try await load() } }
                        }
                    }
                    if target != nil, selected != nil {
                        Picker("Access expires after", selection: $expiry) {
                            ForEach(AlbumShareExpiry.allCases) { Text($0.label).tag($0) }
                        }.disabled(busy)
                    }
                }
            }
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(target == nil && (creating || selected != nil) ? "Back" : "Close") {
                        if target == nil && (creating || selected != nil) {
                            creating = false; selected = nil; selectedPhoto = nil; photos = nil; error = nil
                        } else { dismiss() }
                    }.disabled(busy)
                }
                ToolbarItem(placement: .confirmationAction) {
                    if let target, let selected {
                        Button("Share album") {
                            run {
                                try await model.shareGrindrAlbum(selected, in: target, expiry: expiry, account: account)
                                self.selected = nil
                                notice = "Shared \(selected.title) with \(target.title)."
                            }
                        }.disabled(busy || !selected.shareable)
                    } else if creating {
                        Button("Create") {
                            run {
                                try await model.createGrindrAlbum(name.trimmingCharacters(in: .whitespacesAndNewlines), account: account)
                                creating = false; name = ""; notice = "Album created."
                                albums = nil; try await load()
                            }
                        }.disabled(busy || name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || name.utf16.count > 255)
                    } else if let selected, let selectedPhoto {
                        Button("Add photo") {
                            run {
                                try await model.addGrindrAlbumPhoto(selectedPhoto, to: selected, account: account)
                                self.selected = nil; self.selectedPhoto = nil; photos = nil; notice = "Photo added."
                                albums = nil; try await load()
                            }
                        }.disabled(busy)
                    }
                }
            }
        }
        .interactiveDismissDisabled(busy)
        .task {
            defer { busy = false }
            do { try await load() }
            catch is CancellationError { }
            catch { self.error = error.localizedDescription }
        }
        .onDisappear { work?.cancel() }
    }

    private func load() async throws { albums = try await model.ownGrindrAlbums(account: account) }

    private func run(_ operation: @escaping @MainActor () async throws -> Void) {
        guard !busy else { return }
        busy = true; error = nil; notice = nil
        work = Task { @MainActor in
            defer { busy = false }
            do { try await operation() }
            catch is CancellationError { }
            catch { self.error = error.localizedDescription }
        }
    }
}
