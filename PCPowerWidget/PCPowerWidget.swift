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

            // When an action is armed, show it immediately without waiting for network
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
    let entry: PCPowerWidgetEntry

    private var snap: WidgetSnapshot { entry.snapshot }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            // Top Status Row
            HStack(spacing: 6) {
                StatusDot(snapshot: snap, size: 8)
                Text(snap.statusShortLabel)
                    .font(.system(size: 12.5, weight: .semibold, design: .monospaced))
                    .foregroundColor(snap.online ? WidgetTheme.text : WidgetTheme.textDim)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                Spacer(minLength: 4)
                Text(snap.latencyShortText)
                    .font(.system(size: 11, design: .monospaced))
                    .monospacedDigit()
                    .foregroundColor(WidgetTheme.textMuted)
            }

            Spacer(minLength: 6)

            // Hostname
            Text(SharedConfig.hostName)
                .font(.system(size: 11, weight: .medium, design: .monospaced))
                .foregroundColor(WidgetTheme.textMuted)
                .lineLimit(1)
                .minimumScaleFactor(0.75)

            Spacer(minLength: 8)

            // Smart Action Row
            if !snap.isPaired {
                Text("Open app to pair")
                    .font(.system(size: 11, design: .monospaced))
                    .foregroundColor(WidgetTheme.warning)
            } else if snap.online {
                HStack(spacing: 6) {
                    WidgetIconButton(
                        systemImage: "moon",
                        action: "sleep",
                        isPrimary: false,
                        isEnabled: true,
                        tint: WidgetTheme.text
                    )
                    WidgetIconButton(
                        systemImage: entry.armedAction == "shutdown" ? "checkmark" : "power",
                        action: "shutdown",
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
    let entry: PCPowerWidgetEntry

    private var snap: WidgetSnapshot { entry.snapshot }

    var body: some View {
        VStack(spacing: 12) {
            // Header
            HStack(alignment: .center, spacing: 8) {
                VStack(alignment: .leading, spacing: 5) {
                    Text(SharedConfig.hostName)
                        .font(.system(size: 10.5, weight: .medium, design: .monospaced))
                        .foregroundColor(WidgetTheme.textMuted)
                        .lineLimit(1)
                    HStack(spacing: 7) {
                        StatusDot(snapshot: snap, size: 10)
                        Text(snap.statusLabel)
                            .font(.system(size: 18, weight: .semibold, design: .monospaced))
                            .foregroundColor(snap.online ? WidgetTheme.text : WidgetTheme.textDim)
                            .lineLimit(1)
                            .minimumScaleFactor(0.8)
                    }
                }
                Spacer(minLength: 6)
                Text(snap.latencyFullText)
                    .font(.system(size: 12, weight: .medium, design: .monospaced))
                    .monospacedDigit()
                    .foregroundColor(snap.online ? WidgetTheme.textDim : WidgetTheme.textMuted)
            }
            .padding(.bottom, 10)
            .overlay(alignment: .bottom) {
                Rectangle().fill(WidgetTheme.border).frame(height: 1)
            }

            // 3 Icon Actions: Wake | Sleep | Shutdown (double-tap)
            HStack(spacing: 8) {
                WidgetIconButton(
                    systemImage: "bolt.fill",
                    action: "wake",
                    isPrimary: snap.isPaired && !snap.online,
                    isEnabled: snap.isPaired && !snap.online,
                    tint: snap.isPaired && !snap.online ? WidgetTheme.bg : WidgetTheme.textMuted,
                    verticalPadding: 11
                )
                WidgetIconButton(
                    systemImage: "moon",
                    action: "sleep",
                    isPrimary: false,
                    isEnabled: snap.isPaired && snap.online,
                    tint: WidgetTheme.text,
                    verticalPadding: 11
                )
                WidgetIconButton(
                    systemImage: entry.armedAction == "shutdown" ? "checkmark" : "power",
                    action: "shutdown",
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
    let entry: PCPowerWidgetEntry

    private var snap: WidgetSnapshot { entry.snapshot }

    var body: some View {
        VStack(spacing: 0) {
            // Top Bar
            HStack {
                Text(SharedConfig.hostName)
                    .font(.system(size: 12, weight: .semibold, design: .monospaced))
                    .foregroundColor(WidgetTheme.text)
                    .lineLimit(1)
                Spacer()
                Button(intent: PowerActionIntent(action: "refresh")) {
                    Image(systemName: "arrow.clockwise")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundColor(WidgetTheme.textMuted)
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
                    Text(snap.statusLabel)
                        .font(.system(size: 22, weight: .semibold, design: .monospaced))
                        .foregroundColor(snap.online ? WidgetTheme.text : WidgetTheme.textDim)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                }
                Spacer()
                Text(snap.latencyFullText)
                    .font(.system(size: 12.5, weight: .medium, design: .monospaced))
                    .monospacedDigit()
                    .foregroundColor(snap.online ? WidgetTheme.textDim : WidgetTheme.textMuted)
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
                    isPrimary: snap.isPaired && !snap.online,
                    isEnabled: snap.isPaired && !snap.online,
                    tint: snap.isPaired && !snap.online ? WidgetTheme.bg : WidgetTheme.textMuted,
                    verticalPadding: 10
                )

                HStack(spacing: 8) {
                    WidgetIconButton(
                        systemImage: "lock",
                        action: "lock",
                        isPrimary: false,
                        isEnabled: snap.isPaired && snap.online,
                        tint: WidgetTheme.text,
                        verticalPadding: 11
                    )
                    WidgetIconButton(
                        systemImage: "moon",
                        action: "sleep",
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
                        isPrimary: false,
                        isEnabled: snap.isPaired && snap.online,
                        isArmed: entry.armedAction == "reboot",
                        tint: entry.armedAction == "reboot" ? WidgetTheme.warning : WidgetTheme.text,
                        verticalPadding: 11
                    )
                    WidgetIconButton(
                        systemImage: entry.armedAction == "shutdown" ? "checkmark" : "power",
                        action: "shutdown",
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
    var body: some View {
        Rectangle()
            .fill(WidgetTheme.border)
            .frame(height: 1)
    }
}

private struct TelemetryRow: View {
    let label: String
    let value: String

    var body: some View {
        HStack {
            Text(label)
                .font(.system(size: 10.5, weight: .medium, design: .monospaced))
                .foregroundColor(WidgetTheme.textMuted)
            Spacer()
            Text(value)
                .font(.system(size: 11, design: .monospaced))
                .monospacedDigit()
                .foregroundColor(WidgetTheme.textDim)
                .lineLimit(1)
        }
    }
}

private struct StatusDot: View {
    let snapshot: WidgetSnapshot
    let size: CGFloat

    private var color: Color {
        if !snapshot.isPaired { return WidgetTheme.warning }
        if snapshot.online { return WidgetTheme.success }
        if snapshot.powerState == "waking" || snapshot.powerState == "reboot" { return WidgetTheme.warning }
        return WidgetTheme.danger
    }

    var body: some View {
        ZStack {
            Circle()
                .fill(color)
                .frame(width: size * 2, height: size * 2)
                .blur(radius: size * 0.55)
                .opacity(snapshot.online ? 0.42 : 0.24)
            Circle()
                .fill(color)
                .frame(width: size, height: size)
        }
        .frame(width: size + 2, height: size + 2)
    }
}

private struct WidgetIconButton: View {
    let systemImage: String
    let action: String
    var isPrimary: Bool = false
    var isEnabled: Bool = true
    var isArmed: Bool = false
    var tint: Color = WidgetTheme.text
    var verticalPadding: CGFloat = 9

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: WidgetTheme.radius, style: .continuous)
        let fill: Color = !isEnabled
            ? WidgetTheme.controlBg
            : (isPrimary ? WidgetTheme.text : (isArmed ? WidgetTheme.controlArmed : WidgetTheme.controlBg))
        let stroke: Color = !isEnabled
            ? WidgetTheme.border
            : (isPrimary ? WidgetTheme.text : (isArmed ? tint : WidgetTheme.border))

        Button(intent: PowerActionIntent(action: action)) {
            Image(systemName: systemImage)
                .font(.system(size: 15, weight: isPrimary || isArmed ? .semibold : .medium))
                .foregroundColor(isEnabled ? tint : WidgetTheme.textMuted)
                .frame(maxWidth: .infinity)
                .padding(.vertical, verticalPadding)
                .background(shape.fill(fill))
                .overlay(shape.stroke(stroke, lineWidth: isArmed ? 1.5 : 1))
                .opacity(isEnabled ? 1.0 : 0.42)
        }
        .buttonStyle(.plain)
        .disabled(!isEnabled)
    }
}
