import SwiftUI

/// Violet brand colours on a dark indigo base. Emerald, blue, amber and coral carry the risk scale.
enum Palette {
    static let bg = Color(red: 0.039, green: 0.027, blue: 0.094)
    static let bgTop = Color(red: 0.086, green: 0.055, blue: 0.188)
    static let card = Color(red: 0.102, green: 0.078, blue: 0.200)
    static let cardHi = Color(red: 0.145, green: 0.114, blue: 0.278)
    static let line = Color.white.opacity(0.09)
    static let text = Color(red: 0.95, green: 0.94, blue: 0.98)
    static let sub = Color(red: 0.675, green: 0.651, blue: 0.788)
    static let dim = Color(red: 0.478, green: 0.451, blue: 0.600)
    /// Brand violet and its two partners for gradients and light text.
    static let accent = Color(red: 0.655, green: 0.545, blue: 0.980)
    static let accentDeep = Color(red: 0.486, green: 0.227, blue: 0.929)
    static let accentBright = Color(red: 0.659, green: 0.333, blue: 0.969)
    static let accentSoft = Color(red: 0.769, green: 0.710, blue: 0.992)
    static let green = Color(red: 0.204, green: 0.827, blue: 0.600)
    /// Colour of anything safe: the safest route, safe zones, confirmations.
    static let safe = green
    static let safeLight = Color(red: 0.431, green: 0.906, blue: 0.718)
    static let blue = Color(red: 0.376, green: 0.647, blue: 0.980)
    static let amber = Color(red: 0.984, green: 0.749, blue: 0.141)
    static let orange = Color(red: 0.984, green: 0.573, blue: 0.235)
    static let coral = Color(red: 0.984, green: 0.443, blue: 0.522)
    static let red = Color(red: 0.937, green: 0.267, blue: 0.267)
    static let violet = accent
    static let ink = Color(red: 0.027, green: 0.020, blue: 0.059)

    static func tier(_ tier: RiskTier) -> Color {
        switch tier {
        case .highSafety: return safe
        case .moderate: return blue
        case .elevated: return amber
        case .highRisk: return coral
        }
    }

    /// Colour for a risk score in 0...1.
    static func risk(_ value: Double) -> Color {
        if value < 0.30 { return safe }
        if value < 0.48 { return blue }
        if value < 0.64 { return amber }
        return coral
    }

    static func pin(_ type: PinType) -> Color {
        switch type {
        case .poorLighting: return amber
        case .deserted: return coral
        case .safeSpot: return safe
        }
    }

    static func level(_ level: EventLevel) -> Color {
        switch level {
        case .info: return sub
        case .good: return safe
        case .warn: return amber
        case .alert: return coral
        }
    }
}

extension EnvironmentValues {
    /// True when a screen is rendered to an image outside a window. Scroll views are replaced by stacks.
    @Entry var isSnapshot = false
}

extension Font {
    /// Bold serif used for titles, as on the slides.
    static func display(_ size: CGFloat) -> Font {
        .system(size: size, weight: .bold, design: .serif)
    }

    static func number(_ size: CGFloat) -> Font {
        .system(size: size, weight: .bold, design: .rounded)
    }
}

/// The dark backdrop behind every screen.
struct AppBackground: View {
    var body: some View {
        ZStack {
            LinearGradient(colors: [Palette.bgTop, Palette.bg], startPoint: .top, endPoint: .bottom)
            RadialGradient(colors: [Palette.accentDeep.opacity(0.30), .clear], center: .topLeading,
                           startRadius: 0, endRadius: 400)
            RadialGradient(colors: [Palette.accentBright.opacity(0.14), .clear], center: .bottomTrailing,
                           startRadius: 0, endRadius: 420)
        }
        .ignoresSafeArea()
    }
}

/// Small spaced capitals above a block, like the section labels on the slides.
struct SectionLabel: View {
    let text: String
    var color = Palette.accent

    var body: some View {
        Text(text.uppercased())
            .font(.system(size: 11, weight: .bold))
            .tracking(1.6)
            .foregroundStyle(color)
    }
}

struct CardStyle: ViewModifier {
    var border: Color?
    var padding: CGFloat = 16
    var radius: CGFloat = 22
    var fill = Palette.card

    func body(content: Content) -> some View {
        content
            .padding(padding)
            .background(
                RoundedRectangle(cornerRadius: radius, style: .continuous)
                    .fill(fill)
            )
            .overlay(
                RoundedRectangle(cornerRadius: radius, style: .continuous)
                    .strokeBorder(border?.opacity(0.55) ?? Palette.line, lineWidth: 1)
            )
    }
}

extension View {
    func card(border: Color? = nil, padding: CGFloat = 16, radius: CGFloat = 22,
              fill: Color = Palette.card) -> some View {
        modifier(CardStyle(border: border, padding: padding, radius: radius, fill: fill))
    }
}

/// Scrolls on device, stacks when rendered to an image.
struct ScreenScroll<Content: View>: View {
    @Environment(\.isSnapshot) private var isSnapshot
    @ViewBuilder var content: Content

    var body: some View {
        if isSnapshot {
            VStack(spacing: 0) {
                content
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
            }
        } else {
            ScrollView(.vertical) {
                content
            }
            .scrollIndicators(.hidden)
        }
    }
}

/// Horizontal row that scrolls on device.
struct RowScroll<Content: View>: View {
    @Environment(\.isSnapshot) private var isSnapshot
    var spacing: CGFloat = 10
    @ViewBuilder var content: Content

    var body: some View {
        if isSnapshot {
            LeadingClip { HStack(spacing: spacing) { content } }
                .clipped()
        } else {
            ScrollView(.horizontal) {
                HStack(spacing: spacing) { content }
            }
            .scrollIndicators(.hidden)
        }
    }
}

/// Takes the offered width and pins its single child to the leading edge, whatever the child's width.
struct LeadingClip: Layout {
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let ideal = subviews.first?.sizeThatFits(.unspecified) ?? .zero
        return CGSize(width: proposal.width ?? ideal.width, height: ideal.height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        subviews.first?.place(at: bounds.origin, anchor: .topLeading, proposal: .unspecified)
    }
}

struct Pill: View {
    let text: String
    var symbol: String?
    var color = Palette.accent
    var filled = false

    var body: some View {
        HStack(spacing: 5) {
            if let symbol {
                Image(systemName: symbol).font(.system(size: 10, weight: .bold))
            }
            Text(text).font(.system(size: 11, weight: .semibold))
        }
        .foregroundStyle(filled ? Palette.ink : color)
        .padding(.horizontal, 10)
        .padding(.vertical, 5)
        .background(Capsule().fill(filled ? color : color.opacity(0.14)))
        .overlay(Capsule().strokeBorder(color.opacity(filled ? 0 : 0.35), lineWidth: 1))
    }
}

struct PrimaryButtonStyle: ButtonStyle {
    var colors: [Color] = [Palette.accentDeep, Palette.accentBright]
    var foreground: Color = .white

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 16, weight: .bold))
            .foregroundStyle(foreground)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 15)
            .background(
                LinearGradient(colors: colors, startPoint: .leading, endPoint: .trailing),
                in: RoundedRectangle(cornerRadius: 16, style: .continuous)
            )
            .shadow(color: colors.first?.opacity(0.35) ?? .clear, radius: 14, y: 6)
            .opacity(configuration.isPressed ? 0.8 : 1)
            .scaleEffect(configuration.isPressed ? 0.98 : 1)
    }
}

struct SoftButtonStyle: ButtonStyle {
    var color = Palette.text
    var fill = Palette.cardHi

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 14, weight: .semibold))
            .foregroundStyle(color)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 12)
            .background(fill, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(color.opacity(0.22), lineWidth: 1))
            .opacity(configuration.isPressed ? 0.7 : 1)
    }
}

/// Icon in a tinted rounded square.
struct IconBadge: View {
    let symbol: String
    var color = Palette.accent
    var size: CGFloat = 38

    var body: some View {
        Image(systemName: symbol)
            .font(.system(size: size * 0.42, weight: .semibold))
            .foregroundStyle(color)
            .frame(width: size, height: size)
            .background(color.opacity(0.15), in: RoundedRectangle(cornerRadius: size * 0.3, style: .continuous))
    }
}

/// Large number with a caption, as on the results slide.
struct StatTile: View {
    let value: String
    let label: String
    var color = Palette.accent

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(value)
                .font(.display(24))
                .foregroundStyle(color)
                .minimumScaleFactor(0.6)
                .lineLimit(1)
            Text(label)
                .font(.system(size: 11))
                .foregroundStyle(Palette.sub)
                .lineLimit(3)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .card(border: color, padding: 12, radius: 16)
    }
}

/// Horizontal bar for a risk score.
struct RiskBar: View {
    let value: Double
    var height: CGFloat = 8

    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .leading) {
                Capsule().fill(Color.white.opacity(0.08))
                Capsule()
                    .fill(LinearGradient(colors: [Palette.risk(value).opacity(0.7), Palette.risk(value)],
                                         startPoint: .leading, endPoint: .trailing))
                    .frame(width: max(height, geo.size.width * min(1, max(0, value))))
            }
        }
        .frame(height: height)
    }
}

/// Share of a route in each of the four safety tiers.
struct TierBar: View {
    let shares: [Double]
    var height: CGFloat = 8

    var body: some View {
        GeometryReader { geo in
            HStack(spacing: 2) {
                ForEach(RiskTier.allCases, id: \.rawValue) { tier in
                    let share = tier.rawValue < shares.count ? shares[tier.rawValue] : 0
                    if share > 0.004 {
                        RoundedRectangle(cornerRadius: height / 2, style: .continuous)
                            .fill(Palette.tier(tier))
                            .frame(width: max(3, (geo.size.width - 6) * share))
                    }
                }
                Spacer(minLength: 0)
            }
        }
        .frame(height: height)
    }
}

/// Title block at the top of a tab.
struct ScreenHeader<Trailing: View>: View {
    let label: String
    let title: String
    @ViewBuilder var trailing: Trailing

    var body: some View {
        HStack(alignment: .bottom) {
            VStack(alignment: .leading, spacing: 6) {
                SectionLabel(text: label)
                Text(title)
                    .font(.display(27))
                    .foregroundStyle(Palette.text)
                    .fixedSize(horizontal: false, vertical: true)
                RoundedRectangle(cornerRadius: 2)
                    .fill(Palette.accent)
                    .frame(width: 44, height: 4)
            }
            Spacer(minLength: 8)
            trailing
        }
    }
}

extension ScreenHeader where Trailing == EmptyView {
    init(label: String, title: String) {
        self.init(label: label, title: title) { EmptyView() }
    }
}

/// The Kavach mark: a shield with signal arcs.
struct LogoMark: View {
    var size: CGFloat = 64

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: size * 0.28, style: .continuous)
                .fill(LinearGradient(colors: [Palette.accentDeep, Palette.accentBright], startPoint: .topLeading,
                                     endPoint: .bottomTrailing))
            Image(systemName: "shield.fill")
                .font(.system(size: size * 0.56, weight: .bold))
                .foregroundStyle(Palette.ink.opacity(0.9))
            Image(systemName: "dot.radiowaves.left.and.right")
                .font(.system(size: size * 0.26, weight: .heavy))
                .foregroundStyle(Palette.accentSoft)
                .offset(y: -size * 0.02)
        }
        .frame(width: size, height: size)
        .shadow(color: Palette.accentDeep.opacity(0.55), radius: size * 0.3, y: size * 0.1)
    }
}

enum Format {
    static func minutes(_ value: Double) -> String {
        value >= 100 ? String(format: "%.0f min", value) : String(format: "%.1f min", value)
    }

    static func km(_ metres: Double) -> String {
        metres >= 1000 ? String(format: "%.1f km", metres / 1000) : String(format: "%.0f m", metres)
    }

    static func risk(_ value: Double) -> String { String(format: "%.2f", value) }

    static func percent(_ value: Double) -> String { String(format: "%.0f%%", value * 100) }

    static func clock(_ seconds: Double) -> String {
        let total = max(0, Int(seconds.rounded()))
        return String(format: "%d:%02d", total / 60, total % 60)
    }
}
