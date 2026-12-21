import SwiftUI

extension Color {
    init(hex: UInt32, alpha: Double = 1.0) {
        self.init(
            .sRGB,
            red: Double((hex >> 16) & 0xFF) / 255.0,
            green: Double((hex >> 8) & 0xFF) / 255.0,
            blue: Double(hex & 0xFF) / 255.0,
            opacity: alpha
        )
    }
}

enum AisouTheme {
    static let bg = Color(hex: 0x08090D)
    static let surface = Color(hex: 0x14171F)
    static let surface2 = Color(hex: 0x1B1F29)
    static let text = Color(hex: 0xF4F5F7)
    static let muted = Color(hex: 0x9BA1AE)
    static let faint = Color(hex: 0x6C7382)
    static let line = Color(hex: 0x272C38)
    static let accent = Color(hex: 0xFF4D4D)
    static let warm = Color(hex: 0xFF8A3D)
    static let gold = Color(hex: 0xF7C860)
    static let green = Color(hex: 0x5EEAD4)
}

extension View {
    func aisouCard(radius: CGFloat = 16) -> some View {
        self
            .background(AisouTheme.surface)
            .overlay(
                RoundedRectangle(cornerRadius: radius, style: .continuous)
                    .stroke(AisouTheme.line, lineWidth: 1)
            )
            .clipShape(RoundedRectangle(cornerRadius: radius, style: .continuous))
    }
}

struct RemoteImage: View {
    let url: String
    var contentMode: ContentMode = .fill

    var body: some View {
        GeometryReader { geo in
            if let u = URL(string: url), !url.isEmpty {
                AsyncImage(url: u) { phase in
                    switch phase {
                    case .success(let image):
                        image.resizable().aspectRatio(contentMode: contentMode)
                    case .failure(_):
                        placeholder
                    default:
                        placeholder.overlay(ProgressView().tint(AisouTheme.muted))
                    }
                }
            } else {
                placeholder
            }
        }
    }

    private var placeholder: some View {
        Rectangle().fill(AisouTheme.surface2)
    }
}

struct ChipButton: View {
    let title: String
    let selected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 13, weight: selected ? .bold : .regular))
                .foregroundColor(selected ? .white : AisouTheme.muted)
                .padding(.horizontal, 13)
                .padding(.vertical, 7)
                .background(selected ? AisouTheme.accent : AisouTheme.surface2)
                .overlay(
                    Capsule().stroke(selected ? Color.clear : AisouTheme.line, lineWidth: 1)
                )
                .clipShape(Capsule())
        }
        .buttonStyle(.plain)
    }
}

struct AisouTextField: View {
    let title: String
    @Binding var text: String
    var secure: Bool = false

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title).font(.system(size: 11)).foregroundColor(AisouTheme.muted)
            if secure {
                SecureField("", text: $text)
                    .foregroundColor(AisouTheme.text)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
            } else {
                TextField("", text: $text)
                    .foregroundColor(AisouTheme.text)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
            }
            Divider().background(AisouTheme.line)
        }
    }
}

func aisouFormatDate(_ raw: String) -> String {
    let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
    guard let ts = TimeInterval(trimmed), ts > 0 else { return trimmed }
    let formatter = DateFormatter()
    formatter.locale = Locale(identifier: "zh_CN")
    formatter.dateFormat = "yyyy-MM-dd"
    return formatter.string(from: Date(timeIntervalSince1970: ts))
}

func aisouFormatHits(_ hits: Int) -> String {
    if hits >= 10000 {
        let v = (Double(hits) / 1000.0).rounded() / 10.0
        return "\(v)万"
    }
    return String(hits)
}

func aisouMovieMeta(_ m: Movie) -> String {
    var parts: [String] = []
    if let year = m.year { parts.append(String(year)) }
    if let area = m.area, !area.isEmpty { parts.append(area) }
    if !m.genres.isEmpty {
        parts.append(m.genres.prefix(2).joined(separator: " "))
    } else if !m.typeName.isEmpty {
        parts.append(m.typeName)
    }
    return parts.joined(separator: " · ")
}

func aisouPlayableSources(_ d: MovieDetail) -> [Source] {
    d.playableSources()
}
