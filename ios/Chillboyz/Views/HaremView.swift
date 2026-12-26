import SwiftUI
import UIKit

/// The Harem grid: profiles you hearted, shown from local saved photos and
/// details, so they still open after a block or a deleted account.
struct HaremView: View {
    @EnvironmentObject private var model: AppModel

    private let columns = [GridItem(.adaptive(minimum: 110), spacing: 2)]

    private var sorted: [HaremProfile] {
        model.harem.sorted { $0.savedAt > $1.savedAt }
    }

    var body: some View {
        ScrollView {
            if sorted.isEmpty {
                ContentUnavailableView(
                    "Your Harem is empty",
                    systemImage: "heart",
                    description: Text("Tap the heart on a profile or community post to save it here.")
                )
                .padding(.top, 60)
            } else {
                LazyVGrid(columns: columns, spacing: 2) {
                    ForEach(sorted) { item in
                        NavigationLink(value: Route.haremProfile(item)) {
                            HaremCell(item: item)
                        }
                        .buttonStyle(.plain)
                        .contextMenu {
                            Button(role: .destructive) {
                                model.removeHared(item)
                            } label: {
                                Label("Remove from Harem", systemImage: "heart.slash")
                            }
                        }
                    }
                }
            }
        }
        .background(Color.cbBackground)
        .navigationTitle("Harem")
        .inlineTitle()
    }
}

struct HaremCell: View {
    @EnvironmentObject private var model: AppModel
    let item: HaremProfile

    var body: some View {
        Color.cbCard
            .aspectRatio(1, contentMode: .fit)
            .overlay {
                LocalPhoto(path: item.photos.first.map { model.haremPhotoPath($0) })
            }
            .clipped()
            .overlay(alignment: .bottomLeading) {
                Text(caption)
                    .font(.caption.weight(.semibold))
                    .lineLimit(1)
                    .foregroundStyle(.white)
                    .onlineGlow(item.online)
                    .padding(6)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(LinearGradient(colors: [.clear, .black.opacity(0.75)], startPoint: .top, endPoint: .bottom))
                    .allowsHitTesting(false)
            }
            .overlay(alignment: .topLeading) {
                SourceTag(source: item.source)
                    .padding(5)
                    .allowsHitTesting(false)
            }
            .overlay(alignment: .topTrailing) {
                Image(systemName: "heart.fill")
                    .font(.caption)
                    .foregroundStyle(Color.cbDanger)
                    .padding(5)
                    .allowsHitTesting(false)
            }
    }

    private var caption: String {
        var parts: [String] = []
        if !item.name.isEmpty { parts.append(item.name) }
        if let age = item.age { parts.append("\(age)") }
        return parts.joined(separator: " · ").ifEmpty(item.source.label)
    }
}

/// One saved profile, read only from local data. No network calls.
struct HaremProfileView: View {
    @EnvironmentObject private var model: AppModel
    @Environment(\.dismiss) private var dismiss
    let item: HaremProfile

    @State private var confirmRemove = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                TabView {
                    if item.photos.isEmpty {
                        LocalPhoto(path: nil)
                    } else {
                        ForEach(item.photos, id: \.self) { name in
                            LocalPhoto(path: model.haremPhotoPath(name))
                                .clipped()
                        }
                    }
                }
                #if os(iOS)
                .tabViewStyle(.page(indexDisplayMode: item.photos.count > 1 ? .always : .never))
                #endif
                .aspectRatio(4 / 5, contentMode: .fit)
                .background(Color.cbCard)

                VStack(alignment: .leading, spacing: 12) {
                    HStack(spacing: 8) {
                        Text(heading).font(.title2.bold()).onlineGlow(item.online)
                        Spacer()
                        SourceTag(source: item.source)
                    }
                    if let miles = Units.miles(item.distanceMiles) {
                        Label(miles, systemImage: "location").foregroundStyle(Color.cbMuted)
                    }
                    if !item.blurb.isEmpty {
                        Text(item.blurb)
                    }
                    Label("Saved \(item.savedAt.formatted(date: .abbreviated, time: .shortened))", systemImage: "heart.fill")
                        .font(.footnote)
                        .foregroundStyle(Color.cbMuted)

                    if !item.stats.isEmpty {
                        VStack(spacing: 0) {
                            ForEach(item.stats, id: \.self) { row in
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
                    }

                    if item.source == .sniffies {
                        Button {
                            let link = ProfileLink.string(for: item.userId)
                            Pasteboard.copy(link)
                            model.notice = "Copied \(link)"
                        } label: {
                            Label("Copy profile link", systemImage: "doc.on.doc")
                                .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.bordered)
                    }

                    Button(role: .destructive) {
                        confirmRemove = true
                    } label: {
                        Label("Remove from Harem", systemImage: "heart.slash")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.bordered)
                    .padding(.top, 4)
                }
                .padding(.horizontal)
                .padding(.bottom, 24)
            }
        }
        .background(Color.cbBackground)
        .navigationTitle(heading)
        .inlineTitle()
        .confirmationDialog("Remove from Harem?", isPresented: $confirmRemove, titleVisibility: .visible) {
            Button("Remove", role: .destructive) {
                model.removeHared(item)
                dismiss()
            }
        }
    }

    private var heading: String {
        let parts = [item.name.isEmpty ? nil : item.name, item.age.map(String.init)].compactMap { $0 }
        return parts.joined(separator: ", ").ifEmpty(item.source.label)
    }
}

/// A photo saved in the Harem folder, or a placeholder.
struct LocalPhoto: View {
    let path: String?

    var body: some View {
        if let path, let image = UIImage(contentsOfFile: path) {
            Image(uiImage: image)
                .resizable()
                .aspectRatio(contentMode: .fill)
        } else {
            ZStack {
                Color.cbCard
                Image(systemName: "person.fill")
                    .resizable()
                    .scaledToFit()
                    .padding(24)
                    .foregroundStyle(Color.cbLine)
            }
        }
    }
}
