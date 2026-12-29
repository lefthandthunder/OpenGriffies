import SwiftUI

/// Identifiable wrapper so a chat photo can open the full-screen viewer.
struct PhotoView: Identifiable, Hashable {
    let id = UUID()
    let urls: [URL]
}

/// Full-screen photo viewer with pinch zoom, double-tap zoom, pan, and Close.
struct PhotoViewer: View {
    let photo: PhotoView
    @Environment(\.dismiss) private var dismiss
    @State private var scale: CGFloat = 1
    @State private var offset: CGSize = .zero
    @State private var baseScale: CGFloat = 1
    @State private var baseOffset: CGSize = .zero

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()

            RemoteImage(urls: photo.urls, fill: false, privacy: false)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .scaleEffect(scale)
                .offset(offset)
                .gesture(zoom)
                .simultaneousGesture(pan)
                .onTapGesture(count: 2) { toggleZoom() }

            VStack {
                HStack {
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
                    .accessibilityLabel("Close photo")
                }
                Spacer()
            }
            .padding()
        }
        .background(Color.black)
    }

    private var zoom: some Gesture {
        MagnifyGesture()
            .onChanged { value in
                scale = min(max(baseScale * value.magnification, 1), 6)
            }
            .onEnded { _ in
                if scale <= 1.01 {
                    withAnimation(.easeOut(duration: 0.15)) {
                        scale = 1
                        offset = .zero
                        baseScale = 1
                        baseOffset = .zero
                    }
                } else {
                    baseScale = scale
                    baseOffset = offset
                }
            }
    }

    private var pan: some Gesture {
        DragGesture()
            .onChanged { value in
                guard scale > 1 else { return }
                offset = CGSize(
                    width: baseOffset.width + value.translation.width,
                    height: baseOffset.height + value.translation.height
                )
            }
            .onEnded { _ in
                guard scale > 1 else { return }
                baseOffset = offset
            }
    }

    private func toggleZoom() {
        withAnimation(.easeInOut(duration: 0.2)) {
            if scale > 1.01 {
                scale = 1
                offset = .zero
                baseScale = 1
                baseOffset = .zero
            } else {
                scale = 2.5
                baseScale = 2.5
                baseOffset = .zero
            }
        }
    }
}

/// The Photo drawer: your saved chat photos from Sniffies and the Grindr
/// drawer, plus a New photo button. Tap a saved photo to send it again.
struct PhotoDrawerView: View {
    @EnvironmentObject private var model: AppModel
    @Environment(\.dismiss) private var dismiss

    let hint: String
    let takenOnGrindrAvailable: Bool
    let onSaved: (DrawerPhoto) async throws -> Void
    let onNew: (Data, Bool) async throws -> Void

    @State private var photos: [DrawerPhoto] = []
    @State private var loading = true
    @State private var busy = false
    @State private var takenOnGrindr = false
    @State private var error: String?
    @State private var showPicker = false

    private let columns = [GridItem(.adaptive(minimum: 88), spacing: 8)]

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    if !hint.isEmpty {
                        Text(hint)
                            .font(.footnote)
                            .foregroundStyle(Color.cbMuted)
                    }
                    if let error {
                        Text(error)
                            .font(.footnote)
                            .foregroundStyle(Color.cbDanger)
                    }
                    if loading {
                        ProgressView()
                            .frame(maxWidth: .infinity)
                            .padding(.top, 40)
                    } else if photos.isEmpty {
                        Text("No saved photos yet. Tap New photo to send one.")
                            .foregroundStyle(Color.cbMuted)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.vertical, 20)
                    } else {
                        LazyVGrid(columns: columns, spacing: 8) {
                            ForEach(Array(photos.enumerated()), id: \.element.id) { index, photo in
                                Button {
                                    Task { await sendSaved(photo) }
                                } label: {
                                    Color.cbCard
                                        .aspectRatio(1, contentMode: .fit)
                                        .overlay { RemoteImage(urls: photo.urls, privacy: false) }
                                        .clipShape(RoundedRectangle(cornerRadius: 10))
                                        .overlay(alignment: .topLeading) {
                                            SourceTag(source: photo.source)
                                                .padding(4)
                                        }
                                }
                                .buttonStyle(.plain)
                                .accessibilityLabel("Saved photo \(index + 1), \(photo.source.label)")
                                .accessibilityHint("Sends this photo")
                                .disabled(busy)
                            }
                        }
                    }
                    if takenOnGrindrAvailable {
                        Toggle(isOn: $takenOnGrindr) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text("Taken on Grindr").font(.subheadline.bold())
                                Text("Adds the timestamp stamp. The photo looks just taken.")
                                    .font(.caption)
                                    .foregroundStyle(Color.cbMuted)
                            }
                        }
                        .disabled(busy)
                    }
                    Button {
                        error = nil
                        showPicker = true
                    } label: {
                        Label(busy ? "Sending…" : "New photo", systemImage: "photo.badge.plus")
                            .font(.headline)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 10)
                    }
                    .buttonStyle(.borderedProminent)
                    .disabled(busy)
                    .padding(.top, 4)
                }
                .padding()
            }
            .background(Color.cbBackground)
            .navigationTitle("Photos")
            .inlineTitle()
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Close") { dismiss() }
                }
            }
            .task { await load() }
            .sheet(isPresented: $showPicker) {
                PhotoPicker { data in
                    Task { await sendNew(data) }
                }
                .ignoresSafeArea()
            }
        }
    }

    private func load() async {
        loading = true
        defer { loading = false }
        photos = await model.drawerPhotos()
        if photos.isEmpty && !model.signedInAnywhere {
            error = "Sign in to Sniffies or Grindr first."
        }
    }

    private func sendSaved(_ photo: DrawerPhoto) async {
        guard !busy else { return }
        busy = true
        defer { busy = false }
        do {
            try await onSaved(photo)
            dismiss()
        } catch {
            self.error = error.localizedDescription
        }
    }

    private func sendNew(_ data: Data) async {
        guard !busy else { return }
        busy = true
        error = nil
        defer { busy = false }
        do {
            let stamp = takenOnGrindr
            try await onNew(data, stamp)
            takenOnGrindr = false
            dismiss()
        } catch {
            self.error = error.localizedDescription
        }
    }
}
