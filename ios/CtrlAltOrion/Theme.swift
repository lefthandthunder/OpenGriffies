import SwiftUI
#if canImport(UIKit)
import UIKit
#endif

/// The desktop app's palette (static/index.html :root).
extension Color {
    static let cbBackground = Color(hex: 0x0B0B0B)
    static let cbCard = Color(hex: 0x171717)
    static let cbLine = adaptiveContrast(standard: 0x2A2A2A, increased: 0x8B8B8B)
    static let cbText = Color(hex: 0xF5F5F5)
    static let cbMuted = adaptiveContrast(standard: 0x9A9A9A, increased: 0xE0E0E0)
    static let cbBlue = Color(hex: 0x87D9F5)
    static let cbInk = Color(hex: 0x0B1A2E)
    static let cbDanger = Color(hex: 0xFF6B6B)
    static let cbOnline = Color(hex: 0x3DDE6A)
    static let cbSniffies = Color(hex: 0x3EC6FF)
    static let cbGrindr = Color(hex: 0xFF7A00)

    init(hex: UInt32) {
        self.init(
            red: Double((hex >> 16) & 0xFF) / 255,
            green: Double((hex >> 8) & 0xFF) / 255,
            blue: Double(hex & 0xFF) / 255
        )
    }

    /// Any hex color string, with or without the leading #.
    init?(hexString: String) {
        var raw = hexString.trimmingCharacters(in: .whitespacesAndNewlines)
        if raw.hasPrefix("#") { raw.removeFirst() }
        guard raw.count == 6, let value = UInt32(raw, radix: 16) else { return nil }
        self.init(hex: value)
    }

    /// The color as #RRGGBB.
    var hexString: String {
        var red: CGFloat = 0, green: CGFloat = 0, blue: CGFloat = 0, alpha: CGFloat = 0
        UIColor(self).getRed(&red, green: &green, blue: &blue, alpha: &alpha)
        return String(format: "#%02X%02X%02X",
                      Int((red * 255).rounded()), Int((green * 255).rounded()), Int((blue * 255).rounded()))
    }

    private static func adaptiveContrast(standard: UInt32, increased: UInt32) -> Color {
        #if canImport(UIKit)
        return Color(uiColor: UIColor { traits in
            let hex = traits.accessibilityContrast == .high ? increased : standard
            return UIColor(
                red: CGFloat((hex >> 16) & 0xFF) / 255,
                green: CGFloat((hex >> 8) & 0xFF) / 255,
                blue: CGFloat(hex & 0xFF) / 255,
                alpha: 1
            )
        })
        #else
        return Color(hex: standard)
        #endif
    }

    static func of(_ source: Source) -> Color {
        source == .sniffies ? .cbSniffies : .cbGrindr
    }
}

/// The color choices for linked Sniffies accounts. The ids and hex values
/// match the Android app.
struct AccountPalette {
    let id: String
    let name: String
    let color: Color

    static let all: [AccountPalette] = [
        AccountPalette(id: "blue", name: "Blue", color: Color(hex: 0x3EC6FF)),
        AccountPalette(id: "orange", name: "Orange", color: Color(hex: 0xFF7A00)),
        AccountPalette(id: "green", name: "Green", color: Color(hex: 0x3DDE6A)),
        AccountPalette(id: "purple", name: "Purple", color: Color(hex: 0xB06BFF)),
        AccountPalette(id: "pink", name: "Pink", color: Color(hex: 0xFF5CA8)),
        AccountPalette(id: "red", name: "Red", color: Color(hex: 0xFF5252)),
        AccountPalette(id: "yellow", name: "Yellow", color: Color(hex: 0xFFD23F)),
        AccountPalette(id: "teal", name: "Teal", color: Color(hex: 0x2BE0C8)),
    ]

    /// Text color that stays readable on every palette color.
    static let ink = Color(hex: 0x0B1A2E)

    /// Any hex color (#RRGGBB) or a preset id.
    static func color(_ id: String?) -> Color {
        if let id, id.hasPrefix("#"), let custom = Color(hexString: id) { return custom }
        return all.first { $0.id == id }?.color ?? all[0].color
    }

    static func name(_ id: String?) -> String {
        if let id, id.hasPrefix("#") { return "Custom" }
        return all.first { $0.id == id }?.name ?? all[0].name
    }

    static func defaultID(for key: String) -> String {
        switch key {
        case "anon": return "teal"
        case "grindr": return "orange"
        default:
            if key.hasPrefix("s"), let slot = Int(key.dropFirst()), (1...7).contains(slot) {
                return ["blue", "orange", "green", "purple", "pink", "red", "yellow"][slot - 1]
            }
            return "blue"
        }
    }
}

/// Photos the user picked in Accounts. They fill in, at random by profile id,
/// for profiles that have no photo of their own. Stored only on this phone.
final class DefaultPhotoStore: ObservableObject {
    static let shared = DefaultPhotoStore()
    static let limit = 25
    private static let key = "defaultProfilePhotos.v1"

    @Published private(set) var names: [String] = []
    private let defaults = UserDefaults.standard

    init() {
        names = defaults.stringArray(forKey: Self.key) ?? []
    }

    private var directory: URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        let dir = base.appendingPathComponent("DefaultPhotos", isDirectory: true)
        if !FileManager.default.fileExists(atPath: dir.path) {
            try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        }
        return dir
    }

    func path(for name: String) -> String {
        directory.appendingPathComponent(name).path
    }

    func add(jpeg: Data) throws {
        guard names.count < Self.limit else {
            throw ApiError(status: 400, message: "You can keep up to \(Self.limit) default photos.")
        }
        let name = UUID().uuidString.lowercased() + ".jpg"
        try jpeg.write(to: directory.appendingPathComponent(name), options: .atomic)
        names.append(name)
        defaults.set(names, forKey: Self.key)
    }

    func remove(_ name: String) {
        try? FileManager.default.removeItem(at: directory.appendingPathComponent(name))
        names.removeAll { $0 == name }
        defaults.set(names, forKey: Self.key)
    }

    func clear() {
        for name in names {
            try? FileManager.default.removeItem(at: directory.appendingPathComponent(name))
        }
        names = []
        defaults.set(names, forKey: Self.key)
    }

    /// Stable pseudo-random pick for a profile. The same person gets the same
    /// default photo each time.
    func pick(seed: String?) -> URL? {
        guard !names.isEmpty else { return nil }
        var hash: UInt64 = 1469598103934665603
        for byte in (seed ?? "").utf8 {
            hash ^= UInt64(byte)
            hash = hash &* 1099511628211
        }
        let index = Int(hash % UInt64(names.count))
        return directory.appendingPathComponent(names[index])
    }
}

/// Shows a JPEG saved on this phone (default profile photo thumbnails).
struct LocalFileImage: View {
    let path: String

    var body: some View {
        if let image = UIImage(contentsOfFile: path) {
            Image(uiImage: image)
                .resizable()
                .aspectRatio(contentMode: .fill)
        } else {
            Color.cbCard
        }
    }
}

extension View {
    /// Small title in the navigation bar (iOS only; a no-op elsewhere).
    @ViewBuilder func inlineTitle() -> some View {
        #if os(iOS)
        self.navigationBarTitleDisplayMode(.inline)
        #else
        self
        #endif
    }

    /// Email keyboard, no autocapitalisation or autocorrect.
    @ViewBuilder func emailField() -> some View {
        #if os(iOS)
        self.keyboardType(.emailAddress)
            .textInputAutocapitalization(.never)
            .autocorrectionDisabled()
            .textContentType(.username)
        #else
        self.autocorrectionDisabled()
        #endif
    }

    /// Adds a Done button above the keyboard to lower it when you stop typing.
    @ViewBuilder func hideKeyboardButton() -> some View {
        #if os(iOS)
        self.toolbar {
            ToolbarItemGroup(placement: .keyboard) {
                Spacer()
                Button("Done") {
                    UIApplication.shared.sendAction(
                        #selector(UIResponder.resignFirstResponder),
                        to: nil, from: nil, for: nil
                    )
                }
                .font(.system(size: 16, weight: .semibold))
                .accessibilityLabel("Hide keyboard")
            }
        }
        #else
        self
        #endif
    }
}

/// An image with fallbacks: tries each URL in turn, then shows a silhouette.
/// When Privacy mode is on, photos stay blurred behind an eye button until
/// tapped, then hide themselves again, like the desktop app.
struct RemoteImage: View {
    let urls: [URL]
    var fill = true
    /// Off for place photos, which privacy mode does not hide.
    var privacy = true
    /// Run when the photo itself is tapped (not the eye button).
    var onTap: (() -> Void)? = nil
    var eyeSize: CGFloat = 26
    var openActionLabel: Text? = nil
    /// Profile id used to pick a random default photo when `urls` is empty.
    var seed: String? = nil

    @ObservedObject private var photoPool = DefaultPhotoStore.shared
    @AppStorage("privacyMode") private var privacyMode = false
    @State private var index = 0
    @State private var revealed = false
    @State private var hideTask: Task<Void, Never>?
    @FocusState private var openFocused: Bool

    private var locked: Bool { privacy && privacyMode && !revealed }

    var body: some View {
        ZStack {
            if let onTap, let openActionLabel {
                // Keep the profile action and the privacy reveal as sibling buttons.
                Button(action: onTap) {
                    styledImage.contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(openActionLabel)
                .focused($openFocused)
                .overlay {
                    if openFocused {
                        Rectangle().strokeBorder(Color.cbBlue, lineWidth: 3)
                            .allowsHitTesting(false)
                            .accessibilityHidden(true)
                    }
                }
            } else if let onTap {
                styledImage
                    .contentShape(Rectangle())
                    .onTapGesture { onTap() }
            } else {
                // No tap handler: let touches reach a Button around this photo.
                styledImage
            }
            if locked {
                Button { reveal() } label: {
                    Image(systemName: "eye.fill")
                        .font(.system(size: max(11, eyeSize * 0.45), weight: .semibold))
                        .foregroundStyle(Color.cbInk)
                        .frame(width: eyeSize, height: eyeSize)
                        .background(Color.cbBlue, in: Circle())
                        .shadow(radius: 3)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Reveal photo")
            }
        }
        .onChange(of: urls) { _, _ in index = 0; revealed = false }
        .onChange(of: privacyMode) { _, on in if !on { revealed = false } }
    }

    private var styledImage: some View {
        imageLayer
            .blur(radius: locked ? 24 : 0)
            .overlay {
                if locked {
                    ZStack {
                        Color.black.opacity(0.4)
                        Image(systemName: "person.fill")
                            .resizable()
                            .scaledToFit()
                            .padding(22)
                            .foregroundStyle(Color.white.opacity(0.35))
                    }
                }
            }
    }

    @ViewBuilder private var imageLayer: some View {
        if !urls.isEmpty {
            if index < urls.count {
                AsyncImage(url: urls[index], transaction: Transaction(animation: .easeOut(duration: 0.15))) { phase in
                    switch phase {
                    case .success(let image):
                        image.resizable().aspectRatio(contentMode: fill ? .fill : .fit)
                    case .failure:
                        placeholder.onAppear { index += 1 }
                    default:
                        placeholder.overlay(ProgressView().tint(.cbMuted))
                    }
                }
                .id(index)
            } else {
                placeholder
            }
        } else if let seed, let path = photoPool.pick(seed: seed)?.path, let image = UIImage(contentsOfFile: path) {
            Image(uiImage: image)
                .resizable()
                .aspectRatio(contentMode: fill ? .fill : .fit)
                .id(path)
        } else {
            placeholder
        }
    }

    private func reveal() {
        hideTask?.cancel()
        revealed = true
        hideTask = Task { @MainActor in
            try? await Task.sleep(for: .seconds(2))
            if !Task.isCancelled { revealed = false }
        }
    }

    private var placeholder: some View {
        ZStack {
            LinearGradient(colors: [Color.cbCard, Color(hex: 0x101010)], startPoint: .top, endPoint: .bottom)
            Image(systemName: "person.fill")
                .resizable()
                .scaledToFit()
                .padding(22)
                .foregroundStyle(Color.cbLine)
        }
    }
}

/// A light green glow around a name when that person is online.
extension View {
    func onlineGlow(_ online: Bool) -> some View {
        self
            .shadow(color: online ? Color.cbOnline.opacity(0.95) : .clear, radius: online ? 4 : 0)
            .shadow(color: online ? Color.cbOnline.opacity(0.45) : .clear, radius: online ? 10 : 0)
    }
}

/// The Sniffies or Grindr mark. Shows a tiny site logo, or plain small text
/// when "Show network logos" is off in Accounts.
struct SourceTag: View {
    let source: Source
    /// Account color: tints the network logo. nil keeps the original logo colors.
    var tint: Color? = nil
    @AppStorage(WidgetStyleKeys.networkLogos, store: WidgetStore.defaults) private var showLogos = true

    var body: some View {
        if showLogos {
            if let tint {
                Image(source == .sniffies ? "LogoSniffies" : "LogoGrindr")
                    .renderingMode(.template)
                    .resizable()
                    .interpolation(.high)
                    .scaledToFit()
                    .frame(width: 13, height: 13)
                    .foregroundStyle(tint)
                    .padding(2.5)
                    .background(Color.black.opacity(0.45), in: Circle())
                    .accessibilityLabel(source.label)
            } else {
                Image(source == .sniffies ? "LogoSniffies" : "LogoGrindr")
                    .resizable()
                    .interpolation(.high)
                    .scaledToFit()
                    .frame(width: 13, height: 13)
                    .padding(2.5)
                    .background(Color.black.opacity(0.45), in: Circle())
                    .accessibilityLabel(source.label)
            }
        } else {
            Text(source.label)
                .font(.system(size: 10, weight: .semibold))
                .foregroundStyle(tint ?? Color.cbText)
                .shadow(color: .black.opacity(0.7), radius: 2)
        }
    }
}

/// A dismissible line of text at the top of a screen.
struct WarningBanner: View {
    let lines: [String]
    var body: some View {
        if !lines.isEmpty {
            VStack(alignment: .leading, spacing: 4) {
                ForEach(lines, id: \.self) { line in
                    Label(line, systemImage: "exclamationmark.triangle.fill")
                        .font(.footnote)
                        .foregroundStyle(Color.cbBlue)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(10)
            .background(Color.cbCard, in: RoundedRectangle(cornerRadius: 10))
        }
    }
}
