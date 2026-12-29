import MapKit
import SwiftUI
import WebKit

/// Amazon Location map settings. The key comes from AWSMap.plist, which is
/// copied from the desktop app's local-config.json and never committed.
enum MapConfig {
    private static let plist: [String: Any] = {
        guard let url = Bundle.main.url(forResource: "AWSMap", withExtension: "plist"),
              let data = try? Data(contentsOf: url),
              let dict = try? PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any] else { return [:] }
        return dict
    }()

    static var awsKey: String? {
        guard let key = (plist["AWSMapKey"] as? String)?.trimmingCharacters(in: .whitespaces), !key.isEmpty else { return nil }
        return key
    }

    static var usesAWS: Bool { awsKey != nil }

    /// The style MapLibre loads, as JSON text: the AWS dark map, or a free dark
    /// basemap when no key is bundled (same fallback as the desktop app).
    /// The AWS dark map style URL, as a JS string literal.
    static var styleJSON: String {
        guard let key = awsKey, let encoded = key.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) else { return "null" }
        let region = (plist["AWSMapRegion"] as? String) ?? "us-east-1"
        let url = "https://maps.geo.\(region).amazonaws.com/v2/styles/Monochrome/descriptor?color-scheme=Dark&key=\(encoded)"
        let data = try! JSONSerialization.data(withJSONObject: [url])
        return String(String(data: data, encoding: .utf8)!.dropFirst().dropLast())
    }
}

struct MapPickerView: View {
    @EnvironmentObject private var model: AppModel
    @Environment(\.dismiss) private var dismiss

    @State private var chosen: CLLocationCoordinate2D?
    @State private var start: CLLocationCoordinate2D?
    @State private var flyTo: MapFlight?
    @State private var query = ""
    @State private var results: [MKMapItem] = []
    @State private var searching = false
    @State private var error: String?
    @State private var ready = false
    /// Apple's map, used when there is no AWS key or AWS refuses its tiles.
    @State private var appleMap = !MapConfig.usesAWS
    @State private var camera: MapCameraPosition = .automatic

    var body: some View {
        NavigationStack {
            ZStack(alignment: .top) {
                if ready && appleMap {
                    MapReader { proxy in
                        Map(position: $camera) {
                            if let chosen {
                                Annotation("", coordinate: chosen) {
                                    Circle().fill(Color.cbBlue).frame(width: 18, height: 18)
                                        .overlay(Circle().stroke(Color.cbInk, lineWidth: 3))
                                }
                            }
                        }
                        .mapStyle(.standard(pointsOfInterest: .excludingAll))
                        .environment(\.colorScheme, .dark)
                        .onTapGesture { point in
                            if let c = proxy.convert(point, from: .local) {
                                chosen = c
                                results = []
                            }
                        }
                    }
                    .ignoresSafeArea(edges: .bottom)
                } else if ready {
                    MapWebView(start: start, pinned: model.locationMode != .home, flyTo: flyTo) { message in
                        switch message {
                        case .pick(let coordinate):
                            chosen = coordinate
                            results = []
                        case .error(let status):
                            if status == 403 {
                                appleMap = true
                            }
                        }
                    }
                    .ignoresSafeArea(edges: .bottom)
                } else {
                    Color.cbBackground.overlay(ProgressView())
                }

                VStack(spacing: 0) {
                    HStack {
                        Image(systemName: "magnifyingglass").foregroundStyle(Color.cbMuted)
                        TextField("Search for a place", text: $query)
                            .submitLabel(.search)
                            .onSubmit { Task { await search() } }
                        if searching { ProgressView() }
                    }
                    .padding(10)
                    .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 12))
                    if !results.isEmpty {
                        VStack(spacing: 0) {
                            ForEach(results, id: \.self) { item in
                                Button {
                                    let c = item.placemark.coordinate
                                    chosen = c
                                    flyTo = MapFlight(coordinate: c)
                                    camera = .region(MKCoordinateRegion(center: c, latitudinalMeters: 8000, longitudinalMeters: 8000))
                                    results = []
                                    query = item.name ?? query
                                } label: {
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(item.name ?? "Place").foregroundStyle(Color.cbText)
                                        Text(item.placemark.title ?? "")
                                            .font(.caption)
                                            .foregroundStyle(Color.cbMuted)
                                            .lineLimit(1)
                                    }
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                    .padding(10)
                                }
                                Divider().overlay(Color.cbLine)
                            }
                        }
                        .background(Color.cbCard, in: RoundedRectangle(cornerRadius: 12))
                        .padding(.top, 6)
                    }
                    if let error {
                        Text(error)
                            .font(.footnote)
                            .padding(8)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(Color.cbCard, in: RoundedRectangle(cornerRadius: 10))
                            .foregroundStyle(Color.cbDanger)
                            .padding(.top, 6)
                    }
                }
                .padding(10)
            }
            .safeAreaInset(edge: .bottom) {
                VStack(spacing: 8) {
                    Text(chosen.map { String(format: "%.4f, %.4f", $0.latitude, $0.longitude) } ?? "Tap the map to drop a pin.")
                        .font(.footnote.monospacedDigit())
                        .foregroundStyle(Color.cbMuted)
                    Button {
                        Task { await confirm() }
                    } label: {
                        HStack {
                            if model.updatingLocation { ProgressView().tint(Color.cbInk) }
                            Text("Set location here").bold()
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 12)
                        .background(Color.cbBlue, in: RoundedRectangle(cornerRadius: 12))
                        .foregroundStyle(Color.cbInk)
                    }
                    .buttonStyle(.plain)
                    .disabled(chosen == nil || model.updatingLocation)
                    Text("Moves your Sniffies and Grindr profiles to this spot.")
                        .font(.caption2)
                        .foregroundStyle(Color.cbMuted)
                }
                .padding()
                .background(Color.cbBackground.opacity(0.95))
            }
            .navigationTitle("Choose location")
            .inlineTitle()
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
            }
            .hideKeyboardButton()
            .task {
                if let point = await model.mapStart() {
                    let c = CLLocationCoordinate2D(latitude: point.lat, longitude: point.lng)
                    start = c
                    camera = .region(MKCoordinateRegion(center: c, latitudinalMeters: 15000, longitudinalMeters: 15000))
                    if model.locationMode != .home { chosen = c }
                }
                ready = true
            }
        }
    }

    /// Place search. The AWS key only allows maps, not AWS place search, so
    /// this uses Apple's on-device search (the desktop app uses OpenStreetMap).
    private func search() async {
        let text = query.trimmingCharacters(in: .whitespaces)
        guard text.count >= 2 else { return }
        searching = true
        defer { searching = false }
        let request = MKLocalSearch.Request()
        request.naturalLanguageQuery = text
        if let around = chosen ?? start {
            request.region = MKCoordinateRegion(center: around, latitudinalMeters: 200_000, longitudinalMeters: 200_000)
        }
        do {
            results = Array(try await MKLocalSearch(request: request).start().mapItems.prefix(5))
            error = results.isEmpty ? "No places found." : nil
        } catch {
            results = []
            self.error = "No places found."
        }
    }

    private func confirm() async {
        guard let chosen else { return }
        do {
            try await model.usePinnedLocation(lat: chosen.latitude, lng: chosen.longitude)
            dismiss()
        } catch {
            self.error = error.localizedDescription
        }
    }
}

struct MapFlight: Equatable {
    let coordinate: CLLocationCoordinate2D
    let id = UUID()

    static func == (a: MapFlight, b: MapFlight) -> Bool { a.id == b.id }
}

enum MapMessage {
    case pick(CLLocationCoordinate2D)
    case error(Int)
}

/// MapLibre GL (the desktop app's map library) in a web view, drawing the AWS map.
struct MapWebView: UIViewRepresentable {
    let start: CLLocationCoordinate2D?
    let pinned: Bool
    let flyTo: MapFlight?
    let onMessage: (MapMessage) -> Void

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    func makeUIView(context: Context) -> WKWebView {
        let config = WKWebViewConfiguration()
        config.userContentController.add(context.coordinator, name: "map")
        let web = WKWebView(frame: .zero, configuration: config)
        web.isOpaque = false
        web.backgroundColor = UIColor(Color.cbBackground)
        web.scrollView.isScrollEnabled = false
        web.navigationDelegate = context.coordinator
        if let page = Bundle.main.url(forResource: "map", withExtension: "html") {
            web.loadFileURL(page, allowingReadAccessTo: page.deletingLastPathComponent())
        }
        return web
    }

    func updateUIView(_ web: WKWebView, context: Context) {
        context.coordinator.parent = self
        if let flyTo, flyTo != context.coordinator.lastFlight {
            context.coordinator.lastFlight = flyTo
            web.evaluateJavaScript("setPin(\(flyTo.coordinate.latitude), \(flyTo.coordinate.longitude), 13)")
        }
    }

    static func dismantleUIView(_ web: WKWebView, coordinator: Coordinator) {
        web.configuration.userContentController.removeScriptMessageHandler(forName: "map")
    }

    final class Coordinator: NSObject, WKScriptMessageHandler, WKNavigationDelegate {
        var parent: MapWebView
        var lastFlight: MapFlight?
        var fellBack = false

        init(_ parent: MapWebView) { self.parent = parent }

        func webView(_ web: WKWebView, didFinish navigation: WKNavigation!) {
            let lat = parent.start?.latitude ?? 39.8
            let lng = parent.start?.longitude ?? -98.5
            let zoom = parent.start == nil ? 3.5 : 12
            let pinned = parent.start != nil && parent.pinned
            web.evaluateJavaScript("start(\(MapConfig.styleJSON), \(lat), \(lng), \(zoom), \(pinned))")
        }

        func userContentController(_ controller: WKUserContentController, didReceive message: WKScriptMessage) {
            guard let body = message.body as? [String: Any], let type = body["type"] as? String else { return }
            switch type {
            case "pick":
                if let lat = body["lat"] as? Double, let lng = body["lng"] as? Double {
                    parent.onMessage(.pick(CLLocationCoordinate2D(latitude: lat, longitude: lng)))
                }
            case "error":
                let status = (body["status"] as? Int) ?? 0
                // AWS keys can be limited to certain sites. Swap to the backup map once.
                if status == 403, !fellBack {
                    fellBack = true
                    parent.onMessage(.error(status))
                }
            default:
                break
            }
        }
    }
}
