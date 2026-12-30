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
}

struct PCPowerWidgetProvider: TimelineProvider {
    func placeholder(in context: Context) -> PCPowerWidgetEntry {
        PCPowerWidgetEntry(date: Date(), snapshot: .placeholder, armedAction: nil)
    }

    func getSnapshot(in context: Context, completion: @escaping (PCPowerWidgetEntry) -> Void) {
        let snap = context.isPreview ? .placeholder : SharedStore.loadSnapshot()
        completion(PCPowerWidgetEntry(date: Date(), snapshot: snap, armedAction: SharedStore.currentArmedAction()))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<PCPowerWidgetEntry>) -> Void) {
        Task {
            let now = Date()
            let armed = SharedStore.currentArmedAction()

            if let armed {
                let cached = SharedStore.loadSnapshot()
                let entry = PCPowerWidgetEntry(date: now, snapshot: cached, armedAction: armed)
                let disarmDate = now.addingTimeInterval(SharedConfig.armDuration + 0.25)
                let clearEntry = PCPowerWidgetEntry(date: disarmDate, snapshot: cached, armedAction: nil)
                completion(Timeline(entries: [entry, clearEntry], policy: .after(disarmDate.addingTimeInterval(300))))
                return
            }

            let snap = await WidgetAPI.fetchSnapshot()
            let entry = PCPowerWidgetEntry(date: now, snapshot: snap, armedAction: nil)
            let nextRefresh = now.addingTimeInterval(300)
            completion(Timeline(entries: [entry], policy: .after(nextRefresh)))
        }
    }
}

// MARK: - Widget Definition

struct PCPowerWidget: Widget {
    let kind: String = SharedConfig.widgetKind

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: PCPowerWidgetProvider()) { entry in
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
            VStack(alignment: .leading, spacing: 4) {
                Text(SharedConfig.hostName)
                    .font(.system(size: 10.5, weight: .medium, design: .monospaced))
                    .foregroundColor(isFullColor ? WidgetTheme.textMuted : .secondary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)

                HStack(spacing: 6) {
                    StatusDot(snapshot: snap, size: 8)
                    Text(snap.statusShortLabel)
                        .font(.system(size: 13.5, weight: .semibold, design: .monospaced))
                        .foregroundColor(isFullColor ? (snap.online ? WidgetTheme.text : WidgetTheme.textDim) : .primary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                    Spacer(minLength: 4)
                    Text(snap.latencyShortText)
                        .font(.system(size: 11, design: .monospaced))
                        .monospacedDigit()
                        .foregroundColor(isFullColor ? WidgetTheme.textMuted : .secondary)
                }
            }
            .padding(.bottom, 10)
            .overlay(alignment: .bottom) {
                Hairline()
            }

            Spacer(minLength: 10)

            if !snap.isPaired {
                Text("Open app to pair")
                    .font(.system(size: 10.5, design: .monospaced))
                    .foregroundColor(isFullColor ? WidgetTheme.warning : .primary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            } else if snap.online {
                HStack(spacing: 6) {
                    WidgetIconButton(
                        systemImage: "moon",
                        action: "sleep",
                        isPrimary: false,
                        isEnabled: true,
                        tint: WidgetTheme.text,
                        iconSize: 16,
                        fillHeight: true
                    )
                    WidgetIconButton(
                        systemImage: entry.armedAction == "shutdown" ? "checkmark" : "power",
                        action: "shutdown",
                        isPrimary: false,
                        isEnabled: true,
                        isArmed: entry.armedAction == "shutdown",
                        tint: WidgetTheme.danger,
                        iconSize: 16,
                        fillHeight: true
                    )
                }
            } else {
                WidgetIconButton(
                    systemImage: "bolt.fill",
                    action: "wake",
                    isPrimary: true,
                    isEnabled: true,
                    tint: WidgetTheme.bg,
                    iconSize: 17,
                    fillHeight: true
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
        VStack(spacing: 0) {
            HStack(alignment: .center, spacing: 8) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(SharedConfig.hostName)
                        .font(.system(size: 11, weight: .medium, design: .monospaced))
                        .foregroundColor(isFullColor ? WidgetTheme.textMuted : .secondary)
                        .lineLimit(1)
                    HStack(spacing: 8) {
                        StatusDot(snapshot: snap, size: 11)
                        Text(snap.isPaired ? snap.statusLabel : "Open app to pair")
                            .font(.system(size: snap.isPaired ? 19 : 15.5, weight: .semibold, design: .monospaced))
                            .foregroundColor(isFullColor ? (snap.online ? WidgetTheme.text : WidgetTheme.textDim) : .primary)
                            .lineLimit(1)
                            .minimumScaleFactor(0.8)
                    }
                }
                Spacer(minLength: 6)
                Text(snap.latencyFullText)
                    .font(.system(size: 12.5, weight: .medium, design: .monospaced))
                    .monospacedDigit()
                    .foregroundColor(isFullColor ? (snap.online ? WidgetTheme.textDim : WidgetTheme.textMuted) : .secondary)
            }
            .padding(.bottom, 12)
            .overlay(alignment: .bottom) {
                Hairline()
            }

            Spacer(minLength: 12)

            HStack(spacing: 8) {
                WidgetIconButton(
                    systemImage: "bolt.fill",
                    action: "wake",
                    isPrimary: snap.isPaired && !snap.online,
                    isEnabled: snap.isPaired && !snap.online,
                    tint: snap.isPaired && !snap.online ? WidgetTheme.bg : WidgetTheme.textMuted,
                    iconSize: 17,
                    fillHeight: true
                )
                WidgetIconButton(
                    systemImage: "moon",
                    action: "sleep",
                    isPrimary: false,
                    isEnabled: snap.isPaired && snap.online,
                    tint: WidgetTheme.text,
                    iconSize: 17,
                    fillHeight: true
                )
                WidgetIconButton(
                    systemImage: entry.armedAction == "shutdown" ? "checkmark" : "power",
                    action: "shutdown",
                    isPrimary: false,
                    isEnabled: snap.isPaired && snap.online,
                    isArmed: entry.armedAction == "shutdown",
                    tint: WidgetTheme.danger,
                    iconSize: 17,
                    fillHeight: true
                )
            }
        }
        .padding(2)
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
            HStack {
                Text(SharedConfig.hostName)
                    .font(.system(size: 12, weight: .semibold, design: .monospaced))
                    .foregroundColor(isFullColor ? WidgetTheme.text : .primary)
                    .lineLimit(1)
                Spacer()
                Button(intent: PowerActionIntent(action: "refresh")) {
                    Image(systemName: "arrow.clockwise")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundColor(isFullColor ? WidgetTheme.textMuted : .secondary)
                        .padding(4)
                }
                .buttonStyle(.plain)
            }
            .padding(.bottom, 10)

            Hairline()

            HStack(alignment: .center) {
                HStack(spacing: 9) {
                    StatusDot(snapshot: snap, size: 11)
                    Text(snap.isPaired ? snap.statusLabel : "Open app to pair")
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

            VStack(spacing: 8) {
                TelemetryRow(label: "TARGET IP", value: snap.targetIP)
                TelemetryRow(label: "LAST ACTION", value: snap.lastActionText)
            }
            .padding(.vertical, 12)

            Hairline()

            VStack(spacing: 8) {
                WidgetIconButton(
                    systemImage: "bolt.fill",
                    action: "wake",
                    isPrimary: snap.isPaired && !snap.online,
                    isEnabled: snap.isPaired && !snap.online,
                    tint: snap.isPaired && !snap.online ? WidgetTheme.bg : WidgetTheme.textMuted,
                    iconSize: 16,
                    fillHeight: true
                )

                HStack(spacing: 8) {
                    WidgetIconButton(
                        systemImage: "lock",
                        action: "lock",
                        isPrimary: false,
                        isEnabled: snap.isPaired && snap.online,
                        tint: WidgetTheme.text,
                        iconSize: 16,
                        fillHeight: true
                    )
                    WidgetIconButton(
                        systemImage: "moon",
                        action: "sleep",
                        isPrimary: false,
                        isEnabled: snap.isPaired && snap.online,
                        tint: WidgetTheme.text,
                        iconSize: 16,
                        fillHeight: true
                    )
                }

                HStack(spacing: 8) {
                    WidgetIconButton(
                        systemImage: entry.armedAction == "reboot" ? "checkmark" : "arrow.clockwise",
                        action: "reboot",
                        isPrimary: false,
                        isEnabled: snap.isPaired && snap.online,
                        isArmed: entry.armedAction == "reboot",
                        tint: entry.armedAction == "reboot" ? WidgetTheme.warning : WidgetTheme.text,
                        iconSize: 16,
                        fillHeight: true
                    )
                    WidgetIconButton(
                        systemImage: entry.armedAction == "shutdown" ? "checkmark" : "power",
                        action: "shutdown",
                        isPrimary: false,
                        isEnabled: snap.isPaired && snap.online,
                        isArmed: entry.armedAction == "shutdown",
                        tint: WidgetTheme.danger,
                        iconSize: 16,
                        fillHeight: true
                    )
                }
            }
            .padding(.top, 12)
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
        if ["waking", "sleeping", "shutting_down", "reboot", "rebooting", "locking"].contains(snapshot.powerState) { return WidgetTheme.warning }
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
        }
        .frame(width: size + 2, height: size + 2)
    }
}

private struct WidgetIconButton: View {
    @Environment(\.widgetRenderingMode) private var renderingMode
    let systemImage: String
    let action: String
    var isPrimary: Bool = false
    var isEnabled: Bool = true
    var isArmed: Bool = false
    var tint: Color = WidgetTheme.text
    var verticalPadding: CGFloat = 9
    var iconSize: CGFloat = 15
    var fillHeight: Bool = false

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
            if !isEnabled { return Color.primary.opacity(0.28) }
            if isArmed { return Color.primary.opacity(0.85) }
            if isPrimary { return Color.primary.opacity(0.60) }
            return Color.primary.opacity(0.32)
        }()

        let iconColor: Color = {
            if isFullColor {
                return isEnabled ? tint : WidgetTheme.textMuted
            }
            return isEnabled ? .primary : .secondary
        }()

        Button(intent: PowerActionIntent(action: action)) {
            Image(systemName: systemImage)
                .font(.system(size: iconSize, weight: isPrimary || isArmed ? .semibold : .medium))
                .foregroundColor(iconColor)
                .frame(maxWidth: .infinity, maxHeight: fillHeight ? .infinity : nil)
                .padding(.vertical, fillHeight ? 0 : verticalPadding)
                .background(shape.fill(fill))
                .overlay(shape.stroke(stroke, lineWidth: isArmed ? 1.5 : 1))
                .opacity(isEnabled ? 1.0 : (isFullColor ? 0.42 : 0.45))
        }
        .buttonStyle(.plain)
        .disabled(!isEnabled)
    }
}
