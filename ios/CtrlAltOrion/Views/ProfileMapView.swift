import MapKit
import SwiftUI

/// A profile's location on a map: coordinates, neighborhood, distance away
/// and a Get directions button for Apple Maps. Uses the coordinates from the
/// profile when it sends them; otherwise geocodes the neighborhood as an
/// approximate point.
struct ProfileSpotView: View {
    let spot: ProfileSpot

    @State private var coordinate: CLLocationCoordinate2D?
    @State private var camera: MapCameraPosition = .automatic
    @State private var loading = true
    @State private var approximate = false
    @State private var note: String?

    private var canDirections: Bool {
        coordinate != nil || !spot.neighborhood.isEmpty
    }

    private var hasCoordinates: Bool {
        spot.latitude != nil && spot.longitude != nil
    }

    private var directionsURL: URL? {
        if let coordinate {
            return Directions.url(
                name: spot.name,
                address: spot.neighborhood,
                latitude: coordinate.latitude,
                longitude: coordinate.longitude,
                mode: "d"
            )
        }
        if !spot.neighborhood.isEmpty {
            return Directions.url(name: spot.neighborhood, address: "", latitude: nil, longitude: nil, mode: "d")
        }
        return nil
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                header
                mapCard
                if let coordinate {
                    coordinateBlock(coordinate)
                }
                if let note {
                    Text(note)
                        .font(.caption)
                        .foregroundStyle(Color.cbMuted)
                }
                if canDirections, let url = directionsURL {
                    Link(destination: url) {
                        Label("Get directions", systemImage: "arrow.triangle.turn.up.right.diamond.fill")
                            .font(.headline)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 12)
                            .background(Color.cbBlue, in: RoundedRectangle(cornerRadius: 12))
                            .foregroundStyle(Color.cbInk)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Get directions in Apple Maps")
                } else if !loading {
                    Text("This person does not share a location.")
                        .font(.subheadline)
                        .foregroundStyle(Color.cbMuted)
                }
            }
            .padding()
            .padding(.bottom, 12)
        }
        .background(Color.cbBackground)
        .navigationTitle("Location")
        .inlineTitle()
        .task { await resolve() }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(spot.name)
                .font(.title2.bold())
            if let miles = Units.miles(spot.distanceMiles) {
                Label("\(miles) away", systemImage: "location")
                    .font(.headline)
                    .foregroundStyle(Color.cbBlue)
            }
            if !spot.neighborhood.isEmpty {
                Label(spot.neighborhood, systemImage: "mappin.and.ellipse")
                    .font(.subheadline)
                    .foregroundStyle(Color.cbMuted)
            }
        }
    }

    private var mapCard: some View {
        ZStack {
            if let coordinate {
                Map(position: $camera) {
                    Annotation(spot.name, coordinate: coordinate) {
                        Circle()
                            .fill(Color.cbBlue)
                            .frame(width: 18, height: 18)
                            .overlay(Circle().stroke(Color.cbInk, lineWidth: 3))
                    }
                }
                .mapStyle(.standard(pointsOfInterest: .excludingAll))
                .environment(\.colorScheme, .dark)
            } else if loading {
                ProgressView()
            } else {
                VStack(spacing: 8) {
                    Image(systemName: "mappin.slash")
                        .font(.title2)
                        .foregroundStyle(Color.cbMuted)
                    Text(note ?? "No location to show.")
                        .font(.footnote)
                        .foregroundStyle(Color.cbMuted)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal)
                }
            }
        }
        .frame(height: 300)
        .clipShape(RoundedRectangle(cornerRadius: 12))
        .overlay(RoundedRectangle(cornerRadius: 12).stroke(Color.cbLine))
    }

    private func coordinateBlock(_ coordinate: CLLocationCoordinate2D) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("Coordinates")
                .font(.caption)
                .foregroundStyle(Color.cbMuted)
            Text(String(format: "%.5f, %.5f", coordinate.latitude, coordinate.longitude))
                .font(.footnote.monospacedDigit())
                .textSelection(.enabled)
            Text(approximate ? "Approximate point for this neighborhood. The exact position is not shared." : "Approximate point shared by this profile.")
                .font(.caption2)
                .foregroundStyle(Color.cbMuted)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(12)
        .background(Color.cbCard, in: RoundedRectangle(cornerRadius: 12))
    }

    private func resolve() async {
        defer { loading = false }
        if let lat = spot.latitude, let lng = spot.longitude,
           (-90...90).contains(lat), (-180...180).contains(lng), !(lat == 0 && lng == 0) {
            set(CLLocationCoordinate2D(latitude: lat, longitude: lng), approximate: false)
            return
        }
        let hood = spot.neighborhood.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !hood.isEmpty else {
            note = "This profile does not share coordinates or a neighborhood."
            return
        }
        let request = MKLocalSearch.Request()
        request.naturalLanguageQuery = hood
        do {
            let response = try await MKLocalSearch(request: request).start()
            if let item = response.mapItems.first {
                set(item.placemark.coordinate, approximate: true)
            } else {
                note = "Could not find \(hood) on the map. Get directions still opens Apple Maps."
            }
        } catch {
            note = "Could not find \(hood) on the map. Get directions still opens Apple Maps."
        }
    }

    private func set(_ point: CLLocationCoordinate2D, approximate: Bool) {
        coordinate = point
        self.approximate = approximate
        camera = .region(MKCoordinateRegion(center: point, latitudinalMeters: 3000, longitudinalMeters: 3000))
    }
}
