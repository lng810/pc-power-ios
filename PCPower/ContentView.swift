import SwiftUI

struct ContentView: View {
    @ObservedObject var vm: PowerViewModel
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        ZStack {
            Theme.bg.ignoresSafeArea()

            if !vm.isPaired || vm.showSettings {
                PairingCardView(vm: vm)
                    .padding(.horizontal, 16)
                    .transition(.opacity)
            } else {
                DashboardCardView(vm: vm)
                    .padding(.horizontal, 16)
                    .transition(.opacity)
            }
        }
        .animation(.easeInOut(duration: 0.18), value: vm.isPaired)
        .animation(.easeInOut(duration: 0.18), value: vm.showSettings)
        .onChange(of: scenePhase) { _, newPhase in
            vm.handleScenePhase(newPhase)
        }
    }
}

// MARK: - Main Tactical Hardware Dashboard Card

private struct DashboardCardView: View {
    @ObservedObject var vm: PowerViewModel

    private let columns = [
        GridItem(.flexible(), spacing: 8),
        GridItem(.flexible(), spacing: 8)
    ]

    var body: some View {
        VStack(spacing: 0) {
            // Header
            HStack(spacing: 10) {
                HStack(spacing: 8) {
                    Image(systemName: "desktopcomputer")
                        .font(.system(size: 14, weight: .medium))
                        .foregroundColor(Theme.textMuted)
                    Text("DESKTOP-LOKOFB2")
                        .font(.system(size: 13.5, weight: .semibold, design: .monospaced))
                        .foregroundColor(Theme.text)
                        .lineLimit(1)
                        .minimumScaleFactor(0.85)
                }

                Spacer(minLength: 8)

                Button {
                    vm.manualRefresh()
                } label: {
                    StatusBadgeView(state: vm.badgeState)
                }
                .buttonStyle(.plain)

                Button {
                    Haptics.impact(.light)
                    vm.showSettings = true
                } label: {
                    Image(systemName: "gearshape")
                        .font(.system(size: 13, weight: .medium))
                        .foregroundColor(Theme.textMuted)
                        .padding(4)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Connection settings")
            }
            .padding(.bottom, 14)

            DividerLine()

            // Telemetry List
            VStack(spacing: 7) {
                TelemetryRow(key: "Target IP", value: vm.targetIP)
                TelemetryRow(key: "MAC Addr", value: vm.targetMAC)
                TelemetryRow(
                    key: "Latency",
                    value: vm.latency.map { String(format: "%.1f ms", $0) } ?? "—"
                )
                TelemetryRow(
                    key: "RDP (3389)",
                    value: vm.isOnline ? (vm.rdpReady ? "Ready" : "Closed") : "—",
                    valueColor: vm.isOnline ? (vm.rdpReady ? Theme.success : Theme.warning) : Theme.textDim
                )
                TelemetryRow(key: "Last Action", value: vm.formattedLastAction())
            }
            .padding(.vertical, 14)

            DividerLine()

            // Primary Wake CTA
            VStack(spacing: 8) {
                Button {
                    vm.wake()
                } label: {
                    HStack(spacing: 8) {
                        Image(systemName: "bolt.fill")
                            .font(.system(size: 12.5, weight: .semibold))
                        Text("Wake My PC")
                    }
                }
                .buttonStyle(PrimaryCTAButtonStyle())
                .disabled(!vm.wakeEnabled)

                // 2x2 Mechanical Power Controls
                LazyVGrid(columns: columns, spacing: 8) {
                    ForEach(PowerAction.allCases) { action in
                        let isArmed = vm.armedAction == action
                        Button {
                            vm.handleTileTap(action)
                        } label: {
                            HStack(spacing: 7) {
                                Image(systemName: action.systemImage)
                                    .font(.system(size: 13, weight: .medium))
                                    .foregroundColor(tileIconColor(for: action, isArmed: isArmed))
                                Text(isArmed ? action.confirmLabel : action.label)
                                    .font(.system(size: 12.5, weight: .medium))
                                    .foregroundColor(isArmed ? tileAccent(for: action) : Theme.text)
                                    .lineLimit(1)
                                    .minimumScaleFactor(0.8)
                            }
                        }
                        .buttonStyle(
                            MechanicalTileButtonStyle(
                                borderColor: isArmed ? tileAccent(for: action) : Theme.cardBorder,
                                backgroundColor: isArmed ? Theme.controlHover : Theme.controlBg
                            )
                        )
                        .disabled(!vm.controlsEnabled)
                    }
                }
            }
            .padding(.top, 14)

            // Inline Log Line
            if !vm.logText.isEmpty {
                LogLineView(text: vm.logText, tone: vm.logTone)
                    .padding(.top, 12)
                    .transition(.opacity)
            }
        }
        .padding(18)
        .frame(maxWidth: 380)
        .background(
            RoundedRectangle(cornerRadius: Theme.cardRadius)
                .fill(Theme.cardBg)
        )
        .overlay(
            RoundedRectangle(cornerRadius: Theme.cardRadius)
                .stroke(Theme.cardBorder, lineWidth: 1)
        )
    }

    private func tileAccent(for action: PowerAction) -> Color {
        if action.isDanger { return Theme.danger }
        if action.isWarning { return Theme.warning }
        return Theme.text
    }

    private func tileIconColor(for action: PowerAction, isArmed: Bool) -> Color {
        if isArmed { return tileAccent(for: action) }
        return Theme.textMuted
    }
}

// MARK: - Pairing / Settings Card

private struct PairingCardView: View {
    @ObservedObject var vm: PowerViewModel
    @State private var urlInput: String = ""
    @State private var tokenInput: String = ""
    @FocusState private var focusedField: Field?

    private enum Field {
        case url
        case token
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                HStack(spacing: 8) {
                    Image(systemName: "key.fill")
                        .font(.system(size: 13, weight: .medium))
                        .foregroundColor(Theme.textMuted)
                    Text(vm.isPaired ? "CONNECTION SETTINGS" : "DEVICE PAIRING")
                        .font(.system(size: 13.5, weight: .semibold, design: .monospaced))
                        .foregroundColor(Theme.text)
                }

                Spacer()

                if vm.isPaired {
                    Button {
                        vm.showSettings = false
                    } label: {
                        Text("Done")
                            .font(.system(size: 12, weight: .medium, design: .monospaced))
                            .foregroundColor(Theme.textDim)
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.bottom, 14)

            DividerLine()

            VStack(alignment: .leading, spacing: 12) {
                Text("Enter your Raspberry Pi relay URL and master device key. Credentials are stored in the iOS Keychain.")
                    .font(.system(size: 12.5))
                    .foregroundColor(Theme.textDim)
                    .fixedSize(horizontal: false, vertical: true)

                VStack(alignment: .leading, spacing: 6) {
                    Text("RELAY URL")
                        .font(.system(size: 10.5, weight: .medium, design: .monospaced))
                        .foregroundColor(Theme.textMuted)
                        .kerning(0.8)
                    TextField("https://wake.lng810.com", text: $urlInput)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .keyboardType(.URL)
                        .focused($focusedField, equals: .url)
                        .recessedField(isFocused: focusedField == .url)
                }

                VStack(alignment: .leading, spacing: 6) {
                    Text("DEVICE TOKEN")
                        .font(.system(size: 10.5, weight: .medium, design: .monospaced))
                        .foregroundColor(Theme.textMuted)
                        .kerning(0.8)
                    SecureField("Paste pairing token", text: $tokenInput)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .focused($focusedField, equals: .token)
                        .recessedField(isFocused: focusedField == .token, isError: vm.pairingError != nil)
                }

                if let err = vm.pairingError {
                    LogLineView(text: err, tone: .error)
                }

                Button {
                    focusedField = nil
                    Task {
                        await vm.pair(url: urlInput, token: tokenInput)
                    }
                } label: {
                    if vm.isPairing {
                        ProgressView()
                            .tint(Theme.bg)
                    } else {
                        Text(vm.isPaired ? "Verify & Update Key" : "Pair Device")
                    }
                }
                .buttonStyle(PrimaryCTAButtonStyle())
                .disabled(vm.isPairing)

                if vm.isPaired {
                    Button {
                        vm.unpair()
                    } label: {
                        HStack(spacing: 6) {
                            Image(systemName: "trash")
                                .font(.system(size: 12))
                            Text("Clear Keychain & Unpair")
                                .font(.system(size: 12.5, weight: .medium))
                        }
                        .foregroundColor(Theme.danger)
                    }
                    .buttonStyle(MechanicalTileButtonStyle(borderColor: Theme.cardBorder))
                }
            }
            .padding(.top, 14)
        }
        .padding(18)
        .frame(maxWidth: 380)
        .background(
            RoundedRectangle(cornerRadius: Theme.cardRadius)
                .fill(Theme.cardBg)
        )
        .overlay(
            RoundedRectangle(cornerRadius: Theme.cardRadius)
                .stroke(Theme.cardBorder, lineWidth: 1)
        )
        .onAppear {
            urlInput = vm.serverURL
            tokenInput = ""
            vm.pairingError = nil
        }
    }
}

// MARK: - Subcomponents

private struct DividerLine: View {
    var body: some View {
        Rectangle()
            .fill(Theme.cardBorder)
            .frame(height: 1)
    }
}

private struct TelemetryRow: View {
    let key: String
    let value: String
    var valueColor: Color = Theme.textDim

    var body: some View {
        HStack {
            Text(key.uppercased())
                .font(.system(size: 10.5, weight: .medium, design: .monospaced))
                .foregroundColor(Theme.textMuted)
                .kerning(0.6)
            Spacer()
            Text(value)
                .font(.system(size: 11.5, weight: .regular, design: .monospaced))
                .monospacedDigit()
                .foregroundColor(valueColor)
                .lineLimit(1)
        }
    }
}

private struct StatusBadgeView: View {
    let state: BadgeState
    @State private var pulse = false

    var body: some View {
        HStack(spacing: 6) {
            Circle()
                .fill(dotColor)
                .frame(width: 7, height: 7)
                .opacity(isPulsing ? (pulse ? 0.4 : 1.0) : 1.0)
                .animation(
                    isPulsing
                        ? .easeInOut(duration: 0.75).repeatForever(autoreverses: true)
                        : .default,
                    value: pulse
                )
            Text(labelText)
                .font(.system(size: 11, weight: .medium, design: .monospaced))
                .foregroundColor(textColor)
        }
        .onAppear {
            pulse = isPulsing
        }
        .onChange(of: state) { _, _ in
            pulse = isPulsing
        }
    }

    private var isPulsing: Bool {
        if case .transitioning = state { return true }
        return false
    }

    private var dotColor: Color {
        switch state {
        case .online: return Theme.success
        case .offline, .unreachable: return Theme.danger
        case .transitioning, .checking: return Theme.warning
        }
    }

    private var textColor: Color {
        switch state {
        case .online: return Theme.text
        case .transitioning: return Theme.warning
        case .offline, .unreachable, .checking: return Theme.textMuted
        }
    }

    private var labelText: String {
        switch state {
        case .checking: return "Checking..."
        case .online: return "Online"
        case .offline(let text): return text
        case .transitioning(let text): return text
        case .unreachable: return "Unreachable"
        }
    }
}

private struct LogLineView: View {
    let text: String
    let tone: LogTone

    var body: some View {
        HStack(spacing: 7) {
            Circle()
                .fill(color)
                .frame(width: 6, height: 6)
            Text(text)
                .font(.system(size: 11.5, design: .monospaced))
                .monospacedDigit()
                .foregroundColor(color == Theme.textMuted ? Theme.textDim : color)
                .lineLimit(2)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
    }

    private var color: Color {
        switch tone {
        case .success: return Theme.success
        case .error: return Theme.danger
        case .pending: return Theme.warning
        case .info: return Theme.textMuted
        }
    }
}
