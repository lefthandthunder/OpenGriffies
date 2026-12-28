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
            Color.cbCard
            Image(systemName: "person.fill")
                .resizable()
                .scaledToFit()
                .padding(24)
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
    @AppStorage(WidgetStyleKeys.networkLogos, store: WidgetStore.defaults) private var showLogos = true

    var body: some View {
        if showLogos {
            Image(source == .sniffies ? "LogoSniffies" : "LogoGrindr")
                .resizable()
                .interpolation(.high)
                .scaledToFit()
                .frame(width: 13, height: 13)
                .padding(2.5)
                .background(Color.black.opacity(0.45), in: Circle())
                .accessibilityLabel(source.label)
        } else {
            Text(source.label)
                .font(.system(size: 10, weight: .semibold))
                .foregroundStyle(Color.cbText)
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
