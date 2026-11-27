import AppKit
import ColimaDesktopCore
import SwiftUI

enum OrbAppearanceMode: String, CaseIterable, Identifiable {
    case orbDark = "OrbStack Dark"
    case light = "Light"
    case system = "System"

    var id: String { rawValue }

    var colorScheme: ColorScheme? {
        switch self {
        case .orbDark: return .dark
        case .light: return .light
        case .system: return nil
        }
    }

    var systemImage: String {
        switch self {
        case .orbDark: return "moon.stars.fill"
        case .light: return "sun.max.fill"
        case .system: return "circle.lefthalf.filled"
        }
    }
}

enum OrbColor {
    static let indigo = Color(red: 0.39, green: 0.40, blue: 0.95)
    static let indigoBright = Color(red: 0.51, green: 0.55, blue: 0.97)
    static let accentBlue = Color(red: 0.23, green: 0.51, blue: 0.96)
    static let cyan = Color(red: 0.02, green: 0.71, blue: 0.83)
    static let emerald = Color(red: 0.06, green: 0.73, blue: 0.51)
    static let running = emerald
    static let purple = Color(red: 0.55, green: 0.36, blue: 0.96)
    static let amber = Color(red: 0.96, green: 0.62, blue: 0.04)
    static let warning = amber
    static let rose = Color(red: 0.96, green: 0.25, blue: 0.37)
    static let magenta = Color(red: 0.93, green: 0.28, blue: 0.60)
    static let stopped = Color(red: 0.48, green: 0.53, blue: 0.62)

    static let terminalBg = Color(red: 0.055, green: 0.067, blue: 0.102)
    static let cardSurface = Color(red: 0.094, green: 0.118, blue: 0.180)
    static let subtleBorder = Color.white.opacity(0.08)
}

enum OrbSurface {
    static func sidebar(_ scheme: ColorScheme) -> Color {
        scheme == .dark
            ? Color(red: 0.055, green: 0.067, blue: 0.102)
            : Color(red: 0.933, green: 0.949, blue: 0.980)
    }

    static func listColumn(_ scheme: ColorScheme) -> Color {
        scheme == .dark
            ? Color(red: 0.071, green: 0.086, blue: 0.133)
            : Color(red: 0.961, green: 0.969, blue: 0.988)
    }

    static func detailCanvas(_ scheme: ColorScheme) -> Color {
        scheme == .dark
            ? Color(red: 0.059, green: 0.075, blue: 0.118)
            : Color(red: 0.980, green: 0.984, blue: 0.992)
    }

    static func card(_ scheme: ColorScheme) -> Color {
        scheme == .dark
            ? Color(red: 0.094, green: 0.118, blue: 0.180)
            : .white
    }

    static func cardElevated(_ scheme: ColorScheme) -> Color {
        scheme == .dark
            ? Color(red: 0.122, green: 0.153, blue: 0.231)
            : Color(red: 0.933, green: 0.953, blue: 0.984)
    }

    static func border(_ scheme: ColorScheme) -> Color {
        scheme == .dark
            ? Color.white.opacity(0.085)
            : Color(red: 0.82, green: 0.86, blue: 0.93)
    }
}

struct WorkloadVisual {
    let symbol: String
    let gradient: [Color]
    let accent: Color

    static func resolve(image: String, name: String) -> WorkloadVisual {
        let key = "\(image.lowercased()) \(name.lowercased())"

        if key.contains("postgres") || key.contains("postgis") || key.contains("-pg") || key.hasSuffix("pg") {
            return WorkloadVisual(
                symbol: "cylinder.split.1x2.fill",
                gradient: [Color(red: 0.20, green: 0.45, blue: 0.78), Color(red: 0.14, green: 0.31, blue: 0.58)],
                accent: OrbColor.accentBlue
            )
        }
        if key.contains("mysql") || key.contains("mariadb") {
            return WorkloadVisual(
                symbol: "cylinder.split.1x2.fill",
                gradient: [Color(red: 0.04, green: 0.58, blue: 0.68), OrbColor.amber],
                accent: OrbColor.cyan
            )
        }
        if key.contains("redis") || key.contains("valkey") || key.contains("memcached") {
            return WorkloadVisual(
                symbol: "bolt.horizontal.fill",
                gradient: [OrbColor.rose, Color(red: 0.80, green: 0.12, blue: 0.22)],
                accent: OrbColor.rose
            )
        }
        if key.contains("nginx") || key.contains("caddy") || key.contains("traefik") || key.contains("envoy") || key.contains("gateway") || key.contains("proxy") {
            return WorkloadVisual(
                symbol: "arrow.triangle.branch",
                gradient: [OrbColor.emerald, Color(red: 0.02, green: 0.52, blue: 0.38)],
                accent: OrbColor.emerald
            )
        }
        if key.contains("cloudflared") || key.contains("cloudflare") {
            return WorkloadVisual(
                symbol: "cloud.fill",
                gradient: [OrbColor.amber, Color(red: 0.92, green: 0.38, blue: 0.08)],
                accent: OrbColor.amber
            )
        }
        if key.contains("python") || key.contains("django") || key.contains("fastapi") || key.contains("celery") || key.contains("sync") {
            return WorkloadVisual(
                symbol: "terminal.fill",
                gradient: [OrbColor.indigo, OrbColor.purple],
                accent: OrbColor.indigo
            )
        }
        if key.contains("node") || key.contains("bun") || key.contains("next") || key.contains("vite") || key.contains("web") || key.contains("storefront") || key.contains("frontend") {
            return WorkloadVisual(
                symbol: "globe",
                gradient: [OrbColor.cyan, OrbColor.accentBlue],
                accent: OrbColor.cyan
            )
        }
        if key.contains("mongo") {
            return WorkloadVisual(
                symbol: "leaf.fill",
                gradient: [OrbColor.emerald, Color(red: 0.08, green: 0.55, blue: 0.28)],
                accent: OrbColor.emerald
            )
        }
        if key.contains("ubuntu") || key.contains("debian") || key.contains("alpine") || key.contains("busybox") || key.contains("fedora") {
            return WorkloadVisual(
                symbol: "terminal.fill",
                gradient: [OrbColor.purple, OrbColor.indigo],
                accent: OrbColor.purple
            )
        }

        let fallbackPalettes: [([Color], Color)] = [
            ([OrbColor.indigo, OrbColor.purple], OrbColor.indigo),
            ([OrbColor.cyan, OrbColor.accentBlue], OrbColor.cyan),
            ([OrbColor.emerald, OrbColor.cyan], OrbColor.emerald),
            ([OrbColor.amber, OrbColor.rose], OrbColor.amber),
            ([OrbColor.magenta, OrbColor.purple], OrbColor.magenta)
        ]
        let hash = key.unicodeScalars.reduce(0) { ($0 &* 31) &+ Int($1.value) }
        let pick = fallbackPalettes[abs(hash) % fallbackPalettes.count]
        return WorkloadVisual(symbol: "cube.fill", gradient: pick.0, accent: pick.1)
    }
}

struct OrbSquircleIcon: View {
    let symbol: String
    let gradient: [Color]
    var size: CGFloat = 28
    var dotState: StatusDotView.State? = nil
    var dimmed: Bool = false

    var body: some View {
        ZStack(alignment: .bottomTrailing) {
            ZStack {
                RoundedRectangle(cornerRadius: size * 0.27, style: .continuous)
                    .fill(
                        LinearGradient(
                            colors: gradient,
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: size * 0.27, style: .continuous)
                            .stroke(Color.white.opacity(0.24), lineWidth: 0.75)
                    )
                    .shadow(color: (gradient.first ?? OrbColor.indigo).opacity(dimmed ? 0.12 : 0.35), radius: size * 0.16, x: 0, y: 2)

                Image(systemName: symbol)
                    .font(.system(size: size * 0.45, weight: .semibold))
                    .foregroundStyle(.white)
            }
            .frame(width: size, height: size)
            .opacity(dimmed ? 0.55 : 1.0)

            if let dotState {
                StatusDotView(state: dotState, size: max(7, size * 0.28))
                    .padding(1)
                    .background(Circle().fill(Color.black.opacity(0.65)))
                    .offset(x: 2, y: 2)
            }
        }
    }

    static func forSection(_ section: SidebarSection, size: CGFloat = 24) -> OrbSquircleIcon {
        switch section {
        case .containers:
            return OrbSquircleIcon(symbol: "shippingbox.fill", gradient: [OrbColor.accentBlue, OrbColor.indigo], size: size)
        case .images:
            return OrbSquircleIcon(symbol: "square.stack.3d.up.fill", gradient: [OrbColor.purple, OrbColor.magenta], size: size)
        case .volumes:
            return OrbSquircleIcon(symbol: "externaldrive.fill", gradient: [OrbColor.amber, Color(red: 0.92, green: 0.35, blue: 0.05)], size: size)
        case .networks:
            return OrbSquircleIcon(symbol: "network", gradient: [OrbColor.cyan, OrbColor.accentBlue], size: size)
        case .machines:
            return OrbSquircleIcon(symbol: "cpu.fill", gradient: [OrbColor.emerald, OrbColor.cyan], size: size)
        }
    }
}

struct OrbIconActionButton: View {
    let systemImage: String
    let tint: Color
    var size: CGFloat = 24
    var disabled: Bool = false
    let action: () -> Void

    @State private var isHovering = false

    var body: some View {
        Button(action: action) {
            Image(systemName: systemImage)
                .font(.system(size: size * 0.43, weight: .semibold))
                .foregroundStyle(disabled ? Color.secondary.opacity(0.5) : tint)
                .frame(width: size, height: size)
                .background(
                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .fill(tint.opacity(disabled ? 0.06 : (isHovering ? 0.28 : 0.16)))
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .stroke(tint.opacity(disabled ? 0.08 : (isHovering ? 0.45 : 0.22)), lineWidth: 0.75)
                )
        }
        .buttonStyle(.plain)
        .disabled(disabled)
        .onHover { hovering in
            isHovering = hovering
        }
    }
}

struct OrbHeaderBanner<Content: View>: View {
    let accent: Color
    @ViewBuilder let content: Content

    @Environment(\.colorScheme) private var colorScheme

    init(accent: Color, @ViewBuilder content: () -> Content) {
        self.accent = accent
        self.content = content()
    }

    var body: some View {
        content
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                LinearGradient(
                    colors: [
                        accent.opacity(colorScheme == .dark ? 0.16 : 0.10),
                        OrbSurface.detailCanvas(colorScheme)
                    ],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
            )
            .overlay(alignment: .bottom) {
                Rectangle()
                    .fill(OrbSurface.border(colorScheme))
                    .frame(height: 1)
            }
    }
}

struct OrbSelectableRow<Content: View>: View {
    let isSelected: Bool
    var accent: Color = OrbColor.indigo
    let onTap: () -> Void
    @ViewBuilder let content: Content

    @Environment(\.colorScheme) private var colorScheme
    @State private var isHovering = false

    var body: some View {
        content
            .padding(.vertical, 7)
            .padding(.horizontal, 9)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: 9, style: .continuous)
                    .fill(rowBackground)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 9, style: .continuous)
                    .stroke(
                        isSelected ? accent.opacity(0.55) : (isHovering ? OrbSurface.border(colorScheme) : Color.clear),
                        lineWidth: isSelected ? 1.1 : 0.75
                    )
            )
            .shadow(color: isSelected ? accent.opacity(0.14) : .clear, radius: 5, x: 0, y: 2)
            .contentShape(Rectangle())
            .onHover { hovering in
                isHovering = hovering
            }
            .onTapGesture(perform: onTap)
    }

    private var rowBackground: AnyShapeStyle {
        if isSelected {
            return AnyShapeStyle(
                LinearGradient(
                    colors: [accent.opacity(colorScheme == .dark ? 0.24 : 0.14), OrbColor.accentBlue.opacity(colorScheme == .dark ? 0.12 : 0.08)],
                    startPoint: .leading,
                    endPoint: .trailing
                )
            )
        }
        if isHovering {
            return AnyShapeStyle(OrbSurface.cardElevated(colorScheme).opacity(0.85))
        }
        return AnyShapeStyle(Color.clear)
    }
}

struct StatusDotView: View {
    enum State {
        case running
        case unhealthy
        case starting
        case paused
        case stopped
    }

    let state: State
    var size: CGFloat = 8

    var body: some View {
        Circle()
            .fill(fillColor)
            .frame(width: size, height: size)
            .overlay {
                if state == .unhealthy {
                    Circle()
                        .stroke(OrbColor.warning, lineWidth: 1.5)
                        .frame(width: size + 4, height: size + 4)
                }
            }
            .shadow(color: glowColor, radius: 3.5, x: 0, y: 0)
    }

    private var fillColor: Color {
        switch state {
        case .running: return OrbColor.running
        case .unhealthy: return OrbColor.warning
        case .starting: return OrbColor.warning
        case .paused: return OrbColor.accentBlue
        case .stopped: return OrbColor.stopped
        }
    }

    private var glowColor: Color {
        switch state {
        case .running: return OrbColor.running.opacity(0.55)
        case .unhealthy, .starting: return OrbColor.warning.opacity(0.45)
        case .paused, .stopped: return .clear
        }
    }
}

extension ContainerSummary {
    var statusDotState: StatusDotView.State {
        switch state {
        case .running:
            return healthStatus == .unhealthy ? .unhealthy : .running
        case .restarting:
            return .starting
        case .paused:
            return .paused
        case .exited, .created, .dead, .unknown:
            return .stopped
        }
    }
}

struct PortPillButton: View {
    let mapping: PortMapping
    @State private var copied = false

    var body: some View {
        Button {
            if mapping.isLikelyHTTP, let url = mapping.localhostURL {
                NSWorkspace.shared.open(url)
            } else if let hostPort = mapping.hostPort {
                copy("localhost:\(hostPort)")
            } else {
                copy("\(mapping.containerPort)/\(mapping.proto)")
            }
        } label: {
            HStack(spacing: 4) {
                if mapping.isLikelyHTTP {
                    Image(systemName: "arrow.up.right.square")
                        .font(.system(size: 9, weight: .semibold))
                }
                Text(copied ? "Copied" : mapping.displayBadge)
                    .font(.system(size: 10.5, weight: .semibold, design: .monospaced))
            }
            .padding(.horizontal, 7)
            .padding(.vertical, 2.5)
            .background(pillBackground)
            .foregroundStyle(pillForeground)
            .clipShape(RoundedRectangle(cornerRadius: 5, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 5, style: .continuous)
                    .stroke(pillBorder, lineWidth: 0.75)
            )
        }
        .buttonStyle(.plain)
        .help(helpText)
        .contextMenu {
            if let url = mapping.localhostURL {
                Button("Open \(url.absoluteString)") {
                    NSWorkspace.shared.open(url)
                }
            }
            if let hp = mapping.hostPort {
                Button("Copy localhost:\(hp)") {
                    copy("localhost:\(hp)")
                }
            }
            Button("Copy \(mapping.displayBadge)") {
                copy(mapping.displayBadge)
            }
        }
    }

    private var pillBackground: Color {
        if copied {
            return OrbColor.emerald.opacity(0.20)
        }
        if mapping.isLikelyHTTP {
            return OrbColor.cyan.opacity(0.16)
        }
        if mapping.isPublished {
            return OrbColor.indigoBright.opacity(0.15)
        }
        return Color.secondary.opacity(0.12)
    }

    private var pillForeground: Color {
        if copied { return OrbColor.emerald }
        if mapping.isLikelyHTTP { return OrbColor.cyan }
        if mapping.isPublished { return OrbColor.indigoBright }
        return .secondary
    }

    private var pillBorder: Color {
        if copied { return OrbColor.emerald.opacity(0.42) }
        if mapping.isLikelyHTTP { return OrbColor.cyan.opacity(0.38) }
        if mapping.isPublished { return OrbColor.indigoBright.opacity(0.28) }
        return Color.secondary.opacity(0.18)
    }

    private var helpText: String {
        if mapping.isLikelyHTTP, let url = mapping.localhostURL {
            return "Open \(url.absoluteString) in browser"
        }
        if let hp = mapping.hostPort {
            return "Click to copy localhost:\(hp)"
        }
        return "Exposed container port \(mapping.containerPort)/\(mapping.proto)"
    }

    private func copy(_ text: String) {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
        copied = true
        Task {
            try? await Task.sleep(for: .seconds(1.2))
            copied = false
        }
    }
}

struct ResourceBarView: View {
    let ratio: Double
    var tint: Color = OrbColor.accentBlue
    var height: CGFloat = 5

    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .leading) {
                Capsule()
                    .fill(colorScheme == .dark ? Color.white.opacity(0.08) : Color.black.opacity(0.08))
                Capsule()
                    .fill(
                        LinearGradient(
                            colors: [barColor, barSecondaryColor],
                            startPoint: .leading,
                            endPoint: .trailing
                        )
                    )
                    .frame(width: max(0, min(geo.size.width, geo.size.width * CGFloat(ratio))))
                    .shadow(color: barColor.opacity(0.45), radius: 3, x: 0, y: 0)
            }
        }
        .frame(height: height)
    }

    private var barColor: Color {
        if ratio > 0.88 { return OrbColor.rose }
        if ratio > 0.72 { return OrbColor.amber }
        return tint
    }

    private var barSecondaryColor: Color {
        if ratio > 0.88 { return OrbColor.amber }
        if ratio > 0.72 { return OrbColor.rose }
        return tint.opacity(0.75)
    }
}

struct SparklineView: View {
    let values: [Double]
    let maxValue: Double
    let tint: Color

    var body: some View {
        Canvas { context, size in
            let points = values.isEmpty ? [0.0, 0.0] : (values.count == 1 ? [values[0], values[0]] : values)
            let effectiveMax = max(maxValue, points.max() ?? 1.0, 1.0)

            var linePath = Path()
            var fillPath = Path()

            for (index, val) in points.enumerated() {
                let x = points.count <= 1 ? 0 : size.width * CGFloat(index) / CGFloat(points.count - 1)
                let normalized = min(max(val / effectiveMax, 0), 1)
                let y = size.height - (size.height * 0.86 * CGFloat(normalized)) - size.height * 0.07

                if index == 0 {
                    linePath.move(to: CGPoint(x: x, y: y))
                    fillPath.move(to: CGPoint(x: x, y: size.height))
                    fillPath.addLine(to: CGPoint(x: x, y: y))
                } else {
                    linePath.addLine(to: CGPoint(x: x, y: y))
                    fillPath.addLine(to: CGPoint(x: x, y: y))
                }
            }

            fillPath.addLine(to: CGPoint(x: size.width, y: size.height))
            fillPath.closeSubpath()

            context.fill(
                fillPath,
                with: .linearGradient(
                    Gradient(colors: [tint.opacity(0.35), tint.opacity(0.03)]),
                    startPoint: .zero,
                    endPoint: CGPoint(x: 0, y: size.height)
                )
            )
            context.stroke(linePath, with: .color(tint), lineWidth: 2.0)
        }
    }
}

struct BadgePill: View {
    let text: String
    var color: Color = .secondary

    var body: some View {
        Text(text)
            .font(.system(size: 10.5, weight: .semibold))
            .foregroundStyle(color)
            .padding(.horizontal, 7)
            .padding(.vertical, 2)
            .background(color.opacity(0.15))
            .overlay(
                Capsule()
                    .stroke(color.opacity(0.25), lineWidth: 0.5)
            )
            .clipShape(Capsule())
    }
}

struct OrbCard<Content: View>: View {
    let title: String?
    let icon: String?
    let iconTint: Color
    @ViewBuilder let content: Content

    @Environment(\.colorScheme) private var colorScheme

    init(_ title: String? = nil, icon: String? = nil, iconTint: Color = OrbColor.indigoBright, @ViewBuilder content: () -> Content) {
        self.title = title
        self.icon = icon
        self.iconTint = iconTint
        self.content = content()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            if let title {
                HStack(spacing: 6) {
                    if let icon {
                        Image(systemName: icon)
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(iconTint)
                    }
                    Text(title)
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(.secondary)
                }
            }
            content
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(OrbSurface.card(colorScheme))
        .clipShape(RoundedRectangle(cornerRadius: 11, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 11, style: .continuous)
                .stroke(OrbSurface.border(colorScheme), lineWidth: 0.75)
        )
    }
}

struct EmptyDetailPlaceholder: View {
    let systemImage: String
    let title: String
    let subtitle: String
    var accent: Color = OrbColor.indigo

    var body: some View {
        VStack(spacing: 12) {
            ZStack {
                Circle()
                    .fill(accent.opacity(0.12))
                    .frame(width: 60, height: 60)
                Image(systemName: systemImage)
                    .font(.system(size: 26, weight: .medium))
                    .foregroundStyle(accent.opacity(0.85))
            }
            Text(title)
                .font(.headline)
                .foregroundStyle(.primary)
            Text(subtitle)
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .frame(maxWidth: 320)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}
