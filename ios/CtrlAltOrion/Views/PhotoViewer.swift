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
    @State private var error: String?
    @State private var showPicker = false
    @State private var pendingCrop: Data?
    @State private var cropInput: CropInput?
    @State private var sentFromCrop = false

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
                    Button {
                        error = nil
                        showPicker = true
                    } label: {
                        Label("New photo", systemImage: "photo.badge.plus")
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
            .sheet(isPresented: $showPicker, onDismiss: {
                if let data = pendingCrop {
                    pendingCrop = nil
                    cropInput = CropInput(data: data)
                }
            }) {
                PhotoPicker { data in
                    pendingCrop = data
                    showPicker = false
                }
                .ignoresSafeArea()
            }
            .fullScreenCover(item: $cropInput, onDismiss: {
                if sentFromCrop {
                    sentFromCrop = false
                    dismiss()
                }
            }) { input in
                PhotoCropView(
                    data: input.data,
                    takenOnGrindrAvailable: takenOnGrindrAvailable,
                    onSend: { data, stamp in
                        try await onNew(data, stamp)
                        sentFromCrop = true
                    }
                )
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

}

/// Identifiable wrapper so a picked photo opens the crop screen.
struct CropInput: Identifiable {
    let id = UUID()
    let data: Data
}

/// Crop a new photo before sending it. The Taken on Grindr switch sits here too.
struct PhotoCropView: View {
    let data: Data
    let takenOnGrindrAvailable: Bool
    let onSend: (Data, Bool) async throws -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var image: UIImage?
    @State private var zoom: CGFloat = 1
    @State private var baseZoom: CGFloat = 1
    @State private var offset: CGSize = .zero
    @State private var baseOffset: CGSize = .zero
    @State private var stamp = false
    @State private var sending = false
    @State private var error: String?
    @State private var side: CGFloat = 0

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("Crop photo")
                    .font(.headline)
                Spacer()
                Button("Cancel") { dismiss() }
                    .disabled(sending)
            }
            Text("Pinch to zoom. Drag to move the photo.")
                .font(.caption)
                .foregroundStyle(Color.cbMuted)
            if let error {
                Text(error)
                    .font(.footnote)
                    .foregroundStyle(Color.cbDanger)
            }
            GeometryReader { geo in
                let s = min(geo.size.width, geo.size.height)
                ZStack {
                    Color.black
                    if let image {
                        Image(uiImage: image)
                            .resizable()
                            .scaledToFill()
                            .frame(width: s, height: s)
                            .scaleEffect(zoom)
                            .offset(offset)
                    } else if error == nil {
                        ProgressView()
                    }
                }
                .frame(width: s, height: s)
                .clipShape(RoundedRectangle(cornerRadius: 12))
                .contentShape(Rectangle())
                .gesture(magnify(side: s))
                .simultaneousGesture(drag(side: s))
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .onAppear { side = s }
                .onChange(of: s) { _, value in side = value }
            }
            if takenOnGrindrAvailable {
                Toggle(isOn: $stamp) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Taken on Grindr").font(.subheadline.bold())
                        Text("Adds the timestamp stamp. The photo looks just taken.")
                            .font(.caption)
                            .foregroundStyle(Color.cbMuted)
                    }
                }
                .disabled(sending)
            }
            Button {
                Task { await send() }
            } label: {
                Text(sending ? "Sending…" : "Send")
                    .font(.headline)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 10)
            }
            .buttonStyle(.borderedProminent)
            .disabled(sending || image == nil || side <= 0)
        }
        .padding()
        .background(Color.cbBackground.ignoresSafeArea())
        .task {
            guard image == nil else { return }
            let raw = data
            let loaded = await Task.detached(priority: .userInitiated) {
                UIImage(data: raw).flatMap { ImagePrep.upright($0) }
            }.value
            if let loaded {
                image = loaded
            } else {
                error = "That photo couldn't be read."
            }
        }
    }

    private var imgWidth: CGFloat { image?.size.width ?? 0 }
    private var imgHeight: CGFloat { image?.size.height ?? 0 }

    private func clamped(_ off: CGSize, zoom z: CGFloat, side s: CGFloat) -> CGSize {
        guard imgWidth > 0, imgHeight > 0, s > 0 else { return off }
        let k = (s / min(imgWidth, imgHeight)) * z
        let maxX = max(0, (imgWidth * k - s) / 2)
        let maxY = max(0, (imgHeight * k - s) / 2)
        return CGSize(
            width: min(max(off.width, -maxX), maxX),
            height: min(max(off.height, -maxY), maxY)
        )
    }

    private func magnify(side s: CGFloat) -> some Gesture {
        MagnifyGesture()
            .onChanged { value in
                let next = min(max(baseZoom * value.magnification, 1), 4)
                zoom = next
                offset = clamped(offset, zoom: next, side: s)
            }
            .onEnded { _ in
                baseZoom = zoom
                baseOffset = offset
            }
    }

    private func drag(side s: CGFloat) -> some Gesture {
        DragGesture()
            .onChanged { value in
                let move = CGSize(
                    width: baseOffset.width + value.translation.width,
                    height: baseOffset.height + value.translation.height
                )
                offset = clamped(move, zoom: zoom, side: s)
            }
            .onEnded { _ in
                baseOffset = offset
            }
    }

    private func send() async {
        guard !sending, image != nil, side > 0 else { return }
        sending = true
        error = nil
        defer { sending = false }
        do {
            let raw = data
            let z = zoom
            let off = offset
            let s = side
            let cropped = try await Task.detached(priority: .userInitiated) {
                try ImagePrep.cropSquare(raw, zoom: z, offset: off, viewSide: s)
            }.value
            try await onSend(cropped, stamp)
            dismiss()
        } catch {
            self.error = error.localizedDescription
        }
    }
}
