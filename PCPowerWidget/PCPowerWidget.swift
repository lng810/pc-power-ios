import SwiftUI
import WidgetKit

// MARK: - Palette

private enum WidgetTheme {
    static let bg = Color(red: 9/255, green: 9/255, blue: 11/255)
    static let border = Color(red: 39/255, green: 39/255, blue: 42/255)
    static let controlBg = Color(red: 24/255, green: 24/255, blue: 27/255)
    static let controlArmed = Color(red: 31/255, green: 31/255, blue: 35/255)
    static let text = Color(red: 228/255, green: 228/255, blue: 231/255)
    static let textDim = Color(red: 161/255, green: 161/255, blue: 170/255)
    static let textMuted = Color(red: 113/255, green: 113/255, blue: 122/255)
    static let success = Color(red: 16/255, green: 185/255, blue: 129/255)
    static let warning = Color(red: 245/255, green: 158/255, blue: 11/255)
    static let danger = Color(red: 239/255, green: 68/255, blue: 68/255)
    static let radius: CGFloat = 10
}

// MARK: - Timeline

struct PCPowerWidgetEntry: TimelineEntry {
    let date: Date
    let snapshot: WidgetSnapshot
    let armedAction: String?
    let overrideURL: String?
    let overrideToken: String?
}

struct PCPowerWidgetProvider: AppIntentTimelineProvider {
    func placeholder(in context: Context) -> PCPowerWidgetEntry {
        PCPowerWidgetEntry(date: Date(), snapshot: .placeholder, armedAction: nil, overrideURL: nil, overrideToken: nil)
    }

    func snapshot(for configuration: PCPowerWidgetConfigIntent, in context: Context) async -> PCPowerWidgetEntry {
        if context.isPreview {
            return PCPowerWidgetEntry(date: Date(), snapshot: .placeholder, armedAction: nil, overrideURL: nil, overrideToken: nil)
        }
        let creds = WidgetAPI.resolveCredentials(overrideURL: configuration.relayURL, overrideToken: configuration.deviceToken)
        var snap = SharedStore.loadSnapshot()
        snap.isPaired = !creds.token.isEmpty
        return PCPowerWidgetEntry(
            date: Date(),
            snapshot: snap,
            armedAction: SharedStore.currentArmedAction(),
            overrideURL: configuration.relayURL,
            overrideToken: configuration.deviceToken
        )
    }

    func timeline(for configuration: PCPowerWidgetConfigIntent, in context: Context) async -> Timeline<PCPowerWidgetEntry> {
        let now = Date()
        let armed = SharedStore.currentArmedAction()
        let overrideURL = configuration.relayURL
        let overrideToken = configuration.deviceToken

        // When an action is armed, show it immediately without waiting for network
        if let armed {
            let creds = WidgetAPI.resolveCredentials(overrideURL: overrideURL, overrideToken: overrideToken)
            var cached = SharedStore.loadSnapshot()
            cached.isPaired = !creds.token.isEmpty
            let entry = PCPowerWidgetEntry(date: now, snapshot: cached, armedAction: armed, overrideURL: overrideURL, overrideToken: overrideToken)
            let disarmDate = now.addingTimeInterval(SharedConfig.armDuration + 0.25)
            let clearEntry = PCPowerWidgetEntry(date: disarmDate, snapshot: cached, armedAction: nil, overrideURL: overrideURL, overrideToken: overrideToken)
            return Timeline(entries: [entry, clearEntry], policy: .after(disarmDate.addingTimeInterval(300)))
        }

        let snap = await WidgetAPI.fetchSnapshot(overrideURL: overrideURL, overrideToken: overrideToken)
        let entry = PCPowerWidgetEntry(date: now, snapshot: snap, armedAction: nil, overrideURL: overrideURL, overrideToken: overrideToken)
        let nextRefresh = now.addingTimeInterval(300)
        return Timeline(entries: [entry], policy: .after(nextRefresh))
    }
}

// MARK: - Widget Definition

struct PCPowerWidget: Widget {
    let kind: String = SharedConfig.widgetKind

    var body: some WidgetConfiguration {
        AppIntentConfiguration(kind: kind, intent: PCPowerWidgetConfigIntent.self, provider: PCPowerWidgetProvider()) { entry in
            PCPowerWidgetEntryView(entry: entry)
                .containerBackground(WidgetTheme.bg, for: .widget)
        }
        .configurationDisplayName("PC Power")
        .description("Monitor and control your PC with Wake, Lock, Sleep, Reboot, and Shutdown.")
        .supportedFamilies([.systemSmall, .systemMedium, .systemLarge])
    }
}

// MARK: - Views

struct PCPowerWidgetEntryView: View {
    @Environment(\.widgetFamily) private var family
    let entry: PCPowerWidgetEntry

    var body: some View {
        switch family {
        case .systemSmall:
            SmallWidgetView(entry: entry)
        case .systemMedium:
            MediumWidgetView(entry: entry)
        case .systemLarge:
            LargeWidgetView(entry: entry)
        default:
            SmallWidgetView(entry: entry)
        }
    }
}

// 1x1 (systemSmall)
private struct SmallWidgetView: View {
    @Environment(\.widgetRenderingMode) private var renderingMode
    let entry: PCPowerWidgetEntry

    private var snap: WidgetSnapshot { entry.snapshot }
    private var isFullColor: Bool { renderingMode == .fullColor }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            // Top Status Row
            HStack(spacing: 6) {
                StatusDot(snapshot: snap, size: 8)
                Text(snap.statusShortLabel)
                    .font(.system(size: 12.5, weight: .semibold, design: .monospaced))
                    .foregroundColor(isFullColor ? (snap.online ? WidgetTheme.text : WidgetTheme.textDim) : .primary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                Spacer(minLength: 4)
                Text(snap.latencyShortText)
                    .font(.system(size: 11, design: .monospaced))
                    .monospacedDigit()
                    .foregroundColor(isFullColor ? WidgetTheme.textMuted : .secondary)
            }

            Spacer(minLength: 6)

            // Hostname
            Text(SharedConfig.hostName)
                .font(.system(size: 11, weight: .medium, design: .monospaced))
                .foregroundColor(isFullColor ? WidgetTheme.textMuted : .secondary)
                .lineLimit(1)
                .minimumScaleFactor(0.75)

            Spacer(minLength: 8)

            // Smart Action Row
            if !snap.isPaired {
                Text("Edit widget to pair")
                    .font(.system(size: 10.5, design: .monospaced))
                    .foregroundColor(isFullColor ? WidgetTheme.warning : .primary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            } else if snap.online {
                HStack(spacing: 6) {
                    WidgetIconButton(
                        systemImage: "moon",
                        action: "sleep",
                        overrideURL: entry.overrideURL,
                        overrideToken: entry.overrideToken,
                        isPrimary: false,
                        isEnabled: true,
                        tint: WidgetTheme.text
                    )
                    WidgetIconButton(
                        systemImage: entry.armedAction == "shutdown" ? "checkmark" : "power",
                        action: "shutdown",
                        overrideURL: entry.overrideURL,
                        overrideToken: entry.overrideToken,
                        isPrimary: false,
                        isEnabled: true,
                        isArmed: entry.armedAction == "shutdown",
                        tint: WidgetTheme.danger
                    )
                }
            } else {
                WidgetIconButton(
                    systemImage: "bolt.fill",
                    action: "wake",
                    overrideURL: entry.overrideURL,
                    overrideToken: entry.overrideToken,
                    isPrimary: true,
                    isEnabled: true,
                    tint: WidgetTheme.bg
                )
            }
        }
        .padding(2)
    }
}

// 1x2 (systemMedium)
private struct MediumWidgetView: View {
    @Environment(\.widgetRenderingMode) private var renderingMode
    let entry: PCPowerWidgetEntry

    private var snap: WidgetSnapshot { entry.snapshot }
    private var isFullColor: Bool { renderingMode == .fullColor }

    var body: some View {
        VStack(spacing: 12) {
            // Header
            HStack(alignment: .center, spacing: 8) {
                VStack(alignment: .leading, spacing: 5) {
                    Text(SharedConfig.hostName)
                        .font(.system(size: 10.5, weight: .medium, design: .monospaced))
                        .foregroundColor(isFullColor ? WidgetTheme.textMuted : .secondary)
                        .lineLimit(1)
                    HStack(spacing: 7) {
                        StatusDot(snapshot: snap, size: 10)
                        Text(snap.isPaired ? snap.statusLabel : "Edit to pair")
                            .font(.system(size: 18, weight: .semibold, design: .monospaced))
                            .foregroundColor(isFullColor ? (snap.online ? WidgetTheme.text : WidgetTheme.textDim) : .primary)
                            .lineLimit(1)
                            .minimumScaleFactor(0.8)
                    }
                }
                Spacer(minLength: 6)
                Text(snap.latencyFullText)
                    .font(.system(size: 12, weight: .medium, design: .monospaced))
                    .monospacedDigit()
                    .foregroundColor(isFullColor ? (snap.online ? WidgetTheme.textDim : WidgetTheme.textMuted) : .secondary)
            }
            .padding(.bottom, 10)
            .overlay(alignment: .bottom) {
                Hairline()
            }

            // 3 Icon Actions: Wake | Sleep | Shutdown (double-tap)
            HStack(spacing: 8) {
                WidgetIconButton(
                    systemImage: "bolt.fill",
                    action: "wake",
                    overrideURL: entry.overrideURL,
                    overrideToken: entry.overrideToken,
                    isPrimary: snap.isPaired && !snap.online,
                    isEnabled: snap.isPaired && !snap.online,
                    tint: snap.isPaired && !snap.online ? WidgetTheme.bg : WidgetTheme.textMuted,
                    verticalPadding: 11
                )
                WidgetIconButton(
                    systemImage: "moon",
                    action: "sleep",
                    overrideURL: entry.overrideURL,
                    overrideToken: entry.overrideToken,
                    isPrimary: false,
                    isEnabled: snap.isPaired && snap.online,
                    tint: WidgetTheme.text,
                    verticalPadding: 11
                )
                WidgetIconButton(
                    systemImage: entry.armedAction == "shutdown" ? "checkmark" : "power",
                    action: "shutdown",
                    overrideURL: entry.overrideURL,
                    overrideToken: entry.overrideToken,
                    isPrimary: false,
                    isEnabled: snap.isPaired && snap.online,
                    isArmed: entry.armedAction == "shutdown",
                    tint: WidgetTheme.danger,
                    verticalPadding: 11
                )
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .center)
        .padding(.horizontal, 2)
    }
}

// 2x2 (systemLarge)
private struct LargeWidgetView: View {
    @Environment(\.widgetRenderingMode) private var renderingMode
    let entry: PCPowerWidgetEntry

    private var snap: WidgetSnapshot { entry.snapshot }
    private var isFullColor: Bool { renderingMode == .fullColor }

    var body: some View {
        VStack(spacing: 0) {
            // Top Bar
            HStack {
                Text(SharedConfig.hostName)
                    .font(.system(size: 12, weight: .semibold, design: .monospaced))
                    .foregroundColor(isFullColor ? WidgetTheme.text : .primary)
                    .lineLimit(1)
                Spacer()
                Button(intent: PowerActionIntent(action: "refresh", overrideURL: entry.overrideURL, overrideToken: entry.overrideToken)) {
                    Image(systemName: "arrow.clockwise")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundColor(isFullColor ? WidgetTheme.textMuted : .secondary)
                        .padding(4)
                }
                .buttonStyle(.plain)
            }
            .padding(.bottom, 10)

            Hairline()

            // Hero Status
            HStack(alignment: .center) {
                HStack(spacing: 9) {
                    StatusDot(snapshot: snap, size: 11)
                    Text(snap.isPaired ? snap.statusLabel : "Edit widget to pair")
                        .font(.system(size: snap.isPaired ? 22 : 16, weight: .semibold, design: .monospaced))
                        .foregroundColor(isFullColor ? (snap.online ? WidgetTheme.text : WidgetTheme.textDim) : .primary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.75)
                }
                Spacer()
                Text(snap.latencyFullText)
                    .font(.system(size: 12.5, weight: .medium, design: .monospaced))
                    .monospacedDigit()
                    .foregroundColor(isFullColor ? (snap.online ? WidgetTheme.textDim : WidgetTheme.textMuted) : .secondary)
            }
            .padding(.vertical, 14)

            Hairline()

            // Compact Telemetry
            VStack(spacing: 8) {
                TelemetryRow(label: "TARGET IP", value: snap.targetIP)
                TelemetryRow(label: "LAST ACTION", value: snap.lastActionText)
            }
            .padding(.vertical, 12)

            Hairline()

            Spacer(minLength: 10)

            // Action Zone
            VStack(spacing: 8) {
                WidgetIconButton(
                    systemImage: "bolt.fill",
                    action: "wake",
                    overrideURL: entry.overrideURL,
                    overrideToken: entry.overrideToken,
                    isPrimary: snap.isPaired && !snap.online,
                    isEnabled: snap.isPaired && !snap.online,
                    tint: snap.isPaired && !snap.online ? WidgetTheme.bg : WidgetTheme.textMuted,
                    verticalPadding: 10
                )

                HStack(spacing: 8) {
                    WidgetIconButton(
                        systemImage: "lock",
                        action: "lock",
                        overrideURL: entry.overrideURL,
                        overrideToken: entry.overrideToken,
                        isPrimary: false,
                        isEnabled: snap.isPaired && snap.online,
                        tint: WidgetTheme.text,
                        verticalPadding: 11
                    )
                    WidgetIconButton(
                        systemImage: "moon",
                        action: "sleep",
                        overrideURL: entry.overrideURL,
                        overrideToken: entry.overrideToken,
                        isPrimary: false,
                        isEnabled: snap.isPaired && snap.online,
                        tint: WidgetTheme.text,
                        verticalPadding: 11
                    )
                }

                HStack(spacing: 8) {
                    WidgetIconButton(
                        systemImage: entry.armedAction == "reboot" ? "checkmark" : "arrow.clockwise",
                        action: "reboot",
                        overrideURL: entry.overrideURL,
                        overrideToken: entry.overrideToken,
                        isPrimary: false,
                        isEnabled: snap.isPaired && snap.online,
                        isArmed: entry.armedAction == "reboot",
                        tint: entry.armedAction == "reboot" ? WidgetTheme.warning : WidgetTheme.text,
                        verticalPadding: 11
                    )
                    WidgetIconButton(
                        systemImage: entry.armedAction == "shutdown" ? "checkmark" : "power",
                        action: "shutdown",
                        overrideURL: entry.overrideURL,
                        overrideToken: entry.overrideToken,
                        isPrimary: false,
                        isEnabled: snap.isPaired && snap.online,
                        isArmed: entry.armedAction == "shutdown",
                        tint: WidgetTheme.danger,
                        verticalPadding: 11
                    )
                }
            }
        }
        .padding(2)
    }
}

// MARK: - Subcomponents

private struct Hairline: View {
    @Environment(\.widgetRenderingMode) private var renderingMode

    var body: some View {
        Rectangle()
            .fill(renderingMode == .fullColor ? WidgetTheme.border : Color.primary.opacity(0.18))
            .frame(height: 1)
    }
}

private struct TelemetryRow: View {
    @Environment(\.widgetRenderingMode) private var renderingMode
    let label: String
    let value: String

    var body: some View {
        let isFullColor = renderingMode == .fullColor
        HStack {
            Text(label)
                .font(.system(size: 10.5, weight: .medium, design: .monospaced))
                .foregroundColor(isFullColor ? WidgetTheme.textMuted : .secondary)
            Spacer()
            Text(value)
                .font(.system(size: 11, design: .monospaced))
                .monospacedDigit()
                .foregroundColor(isFullColor ? WidgetTheme.textDim : .primary)
                .lineLimit(1)
        }
    }
}

private struct StatusDot: View {
    @Environment(\.widgetRenderingMode) private var renderingMode
    let snapshot: WidgetSnapshot
    let size: CGFloat

    private var color: Color {
        if !snapshot.isPaired { return WidgetTheme.warning }
        if snapshot.online { return WidgetTheme.success }
        if snapshot.powerState == "waking" || snapshot.powerState == "reboot" { return WidgetTheme.warning }
        return WidgetTheme.danger
    }

    var body: some View {
        let isFullColor = renderingMode == .fullColor
        ZStack {
            if isFullColor {
                Circle()
                    .fill(color)
                    .frame(width: size * 2, height: size * 2)
                    .blur(radius: size * 0.55)
                    .opacity(snapshot.online ? 0.42 : 0.24)
            }
            Circle()
                .fill(isFullColor ? color : .primary)
                .frame(width: size, height: size)
                .opacity(snapshot.online || !isFullColor ? 1.0 : 0.9)
                .widgetAccentable(snapshot.online || snapshot.powerState == "waking")
        }
        .frame(width: size + 2, height: size + 2)
    }
}

private struct WidgetIconButton: View {
    @Environment(\.widgetRenderingMode) private var renderingMode
    let systemImage: String
    let action: String
    var overrideURL: String? = nil
    var overrideToken: String? = nil
    var isPrimary: Bool = false
    var isEnabled: Bool = true
    var isArmed: Bool = false
    var tint: Color = WidgetTheme.text
    var verticalPadding: CGFloat = 9

    var body: some View {
        let isFullColor = renderingMode == .fullColor
        let shape = RoundedRectangle(cornerRadius: WidgetTheme.radius, style: .continuous)

        let fill: Color = {
            if isFullColor {
                if !isEnabled { return WidgetTheme.controlBg }
                if isPrimary { return WidgetTheme.text }
                if isArmed { return WidgetTheme.controlArmed }
                return WidgetTheme.controlBg
            }
            // Clear / Tinted / Liquid Glass modes: translucent outline instead of solid white slab
            if !isEnabled { return Color.clear }
            if isPrimary { return Color.primary.opacity(0.18) }
            if isArmed { return Color.primary.opacity(0.24) }
            return Color.primary.opacity(0.06)
        }()

        let stroke: Color = {
            if isFullColor {
                if !isEnabled { return WidgetTheme.border }
                if isPrimary { return WidgetTheme.text }
                if isArmed { return tint }
                return WidgetTheme.border
            }
            if !isEnabled { return Color.primary.opacity(0.14) }
            if isArmed { return Color.primary.opacity(0.85) }
            if isPrimary { return Color.primary.opacity(0.55) }
            return Color.primary.opacity(0.24)
        }()

        let iconColor: Color = {
            if isFullColor {
                return isEnabled ? tint : WidgetTheme.textMuted
            }
            return isEnabled ? .primary : .secondary
        }()

        Button(intent: PowerActionIntent(action: action, overrideURL: overrideURL, overrideToken: overrideToken)) {
            Image(systemName: systemImage)
                .font(.system(size: 15, weight: isPrimary || isArmed ? .semibold : .medium))
                .foregroundColor(iconColor)
                .widgetAccentable(isArmed || isPrimary)
                .frame(maxWidth: .infinity)
                .padding(.vertical, verticalPadding)
                .background(shape.fill(fill))
                .overlay(shape.stroke(stroke, lineWidth: isArmed ? 1.5 : 1))
                .opacity(isEnabled ? 1.0 : (isFullColor ? 0.42 : 0.35))
        }
        .buttonStyle(.plain)
        .disabled(!isEnabled)
    }
}
