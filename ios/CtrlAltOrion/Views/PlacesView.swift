import SwiftUI

/// Sniffies places nearby, in a grid you can sort by who is there or how close.
/// Tap a place to open it and its chat; use Directions for Apple Maps transit.
struct PlacesView: View {
    @EnvironmentObject private var model: AppModel
    @StateObject private var router = Router()
    @State private var sort: PlaceSort = .popular

    private let columns = [GridItem(.adaptive(minimum: 150), spacing: 8)]

    private var sorted: [Place] {
        switch sort {
        case .popular:
            return model.places.sorted {
                if $0.visitors != $1.visitors { return $0.visitors > $1.visitors }
                return ($0.distanceMiles ?? .infinity) < ($1.distanceMiles ?? .infinity)
            }
        case .closest:
            return model.places.sorted {
                let a = $0.distanceMiles ?? .infinity
                let b = $1.distanceMiles ?? .infinity
                if a != b { return a < b }
                return $0.visitors > $1.visitors
            }
        }
    }

    var body: some View {
        NavigationStack(path: $router.path) {
            ScrollView {
                VStack(spacing: 10) {
                    Picker("Sort", selection: $sort) {
                        ForEach(PlaceSort.allCases) { Text($0.label).tag($0) }
                    }
                    .pickerStyle(.segmented)
                    .padding(.horizontal, 8)

                    WarningBanner(lines: model.placeWarnings)
                        .padding(.horizontal, 8)

                    if model.sniffiesEmail == nil {
                        ContentUnavailableView(
                            "Sign in to Sniffies",
                            systemImage: "mappin.and.ellipse",
                            description: Text("Places come from your Sniffies account.")
                        )
                        .padding(.top, 60)
                    } else if sorted.isEmpty && !model.loadingPlaces {
                        ContentUnavailableView(
                            "No places nearby yet",
                            systemImage: "mappin.slash",
                            description: Text("Pull down to refresh, or update your location.")
                        )
                        .padding(.top, 60)
                    }

                    LazyVGrid(columns: columns, spacing: 8) {
                        ForEach(sorted) { place in
                            PlaceCard(place: place) { router.openPlace(place) }
                        }
                    }
                    .padding(.horizontal, 8)
                }
                .padding(.bottom, 12)
            }
            .background(Color.cbBackground)
            .refreshable { await model.refreshPlaces() }
            .overlay {
                if model.loadingPlaces && model.places.isEmpty { ProgressView() }
            }
            .navigationTitle("Places")
            .inlineTitle()
            .routeDestinations()
            .task {
                if model.places.isEmpty { await model.refreshPlaces() }
            }
        }
        .environmentObject(router)
    }
}

struct PlaceCard: View {
    let place: Place
    var open: () -> Void = {}

    var body: some View {
        ZStack(alignment: .topLeading) {
            Button(action: open) {
                card
            }
            .buttonStyle(.plain)
            .accessibilityLabel("\(place.name), open place chat")

            if let url = place.directionsURL {
                Link(destination: url) {
                    Label("Directions", systemImage: "arrow.triangle.turn.up.right.diamond.fill")
                        .font(.caption2.bold())
                        .padding(.horizontal, 7)
                        .padding(.vertical, 4)
                        .background(.ultraThinMaterial, in: Capsule())
                        .foregroundStyle(Color.cbText)
                }
                .buttonStyle(.plain)
                .padding(6)
                .accessibilityLabel("Get directions to \(place.name) in Apple Maps")
            }
        }
    }

    private var card: some View {
        VStack(alignment: .leading, spacing: 0) {
            RemoteImage(urls: place.photo, privacy: false)
                .aspectRatio(4 / 3, contentMode: .fit)
                .frame(maxWidth: .infinity)
                .clipped()
                .overlay(alignment: .topTrailing) {
                    if place.visitors > 0 {
                        Text("\(min(place.visitors, 99)) here")
                            .font(.caption2.bold())
                            .padding(.horizontal, 7)
                            .padding(.vertical, 3)
                            .background(Color.cbBlue, in: Capsule())
                            .foregroundStyle(Color.cbInk)
                            .padding(6)
                    }
                }
                .overlay(alignment: .bottomLeading) {
                    if place.photo.isEmpty {
                        Text(place.name.prefix(1).uppercased())
                            .font(.title.bold())
                            .foregroundStyle(Color.cbMuted)
                            .padding(8)
                    }
                }
            VStack(alignment: .leading, spacing: 3) {
                Text(place.name)
                    .font(.subheadline.weight(.semibold))
                    .lineLimit(1)
                Text(subtitle)
                    .font(.caption)
                    .foregroundStyle(Color.cbMuted)
                    .lineLimit(1)
            }
            .padding(8)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .background(Color.cbCard)
        .clipShape(RoundedRectangle(cornerRadius: 12))
        .overlay(RoundedRectangle(cornerRadius: 12).stroke(Color.cbLine))
    }

    private var subtitle: String {
        var parts: [String] = []
        if !place.type.isEmpty { parts.append(place.type) }
        if let miles = Units.miles(place.distanceMiles) { parts.append(miles) }
        if place.campus { parts.append("Campus") }
        if place.darkroom { parts.append("Darkroom") }
        return parts.joined(separator: " · ")
    }
}
