import SwiftUI

struct ContentView: View {
    @ObservedObject var vm: PowerViewModel
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        ZStack {
            Theme.bg.ignoresSafeArea()

            if !vm.isPaired || vm.showSettings {
                PairingView(vm: vm)
                    .transition(.opacity)
            } else {
                DashboardView(vm: vm)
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

// MARK: - Main Tactical Hardware Dashboard (Option 2 + 3 Blend)

private struct DashboardView: View {
    @ObservedObject var vm: PowerViewModel

    private let columns = [
        GridItem(.flexible(), spacing: 10),
        GridItem(.flexible(), spacing: 10)
    ]

    var body: some View {
        VStack(spacing: 0) {
            // Top Bar
            HStack(spacing: 10) {
                HStack(spacing: 8) {
                    Image(systemName: "desktopcomputer")
                        .font(.system(size: 14, weight: .medium))
                        .foregroundColor(Theme.textMuted)
                    Text("DESKTOP-LOKOFB2")
                        .font(.system(size: 14, weight: .semibold, design: .monospaced))
                        .foregroundColor(Theme.text)
                        .lineLimit(1)
                        .minimumScaleFactor(0.85)
                }

                Spacer(minLength: 8)

                Button {
                    Haptics.impact(.light)
                    vm.showSettings = true
                } label: {
                    Image(systemName: "gearshape")
                        .font(.system(size: 15, weight: .medium))
                        .foregroundColor(Theme.textMuted)
                        .padding(6)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Connection settings")
            }
            .padding(.bottom, 16)

            DividerLine()

            // Large Power State Hero (tap to refresh)
            Button {
                vm.manualRefresh()
            } label: {
                HeroStatusView(state: vm.badgeState, latency: vm.latency)
            }
            .buttonStyle(.plain)
            .padding(.vertical, 20)

            DividerLine()

            // Full Telemetry Block
            VStack(spacing: 10) {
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
            .padding(.vertical, 18)

            DividerLine()

            Spacer(minLength: 16)

            // Bottom Thumb Zone
            VStack(spacing: 12) {
                Group {
                    if !vm.logText.isEmpty {
                        LogLineView(text: vm.logText, tone: vm.logTone)
                            .transition(.opacity)
                    } else {
                        Color.clear
                    }
                }
                .frame(minHeight: 22)

                Button {
                    vm.wake()
                } label: {
                    HStack(spacing: 8) {
                        Image(systemName: "bolt.fill")
                            .font(.system(size: 13.5, weight: .semibold))
                        Text("Wake My PC")
                            .font(.system(size: 14.5, weight: .semibold))
                    }
                    .padding(.vertical, 4)
                }
                .buttonStyle(PrimaryCTAButtonStyle())
                .disabled(!vm.wakeEnabled)

                // 2x2 Mechanical Power Controls (Stacked Icon + Label)
                LazyVGrid(columns: columns, spacing: 10) {
                    ForEach(PowerAction.allCases) { action in
                        let isArmed = vm.armedAction == action
                        Button {
                            vm.handleTileTap(action)
                        } label: {
                            VStack(spacing: 8) {
                                Image(systemName: action.systemImage)
                                    .font(.system(size: 19, weight: .medium))
                                    .foregroundColor(tileIconColor(for: action, isArmed: isArmed))
                                Text(isArmed ? action.confirmLabel : action.label)
                                    .font(.system(size: 13, weight: .medium))
                                    .foregroundColor(isArmed ? tileAccent(for: action) : Theme.text)
                                    .lineLimit(1)
                                    .minimumScaleFactor(0.8)
                            }
                            .padding(.vertical, 10)
                        }
                        .buttonStyle(
                            MechanicalTileButtonStyle(
                                borderColor: isArmed ? tileAccent(for: action) : Theme.cardBorder,
                                backgroundColor: isArmed ? Theme.controlHover : Theme.controlBg,
                                armAccent: isArmed ? tileAccent(for: action) : nil,
                                armDuration: PowerViewModel.armDuration
                            )
                        )
                        .disabled(!vm.controlsEnabled)
                    }
                }
            }
            .padding(.bottom, 12)
        }
        .padding(.horizontal, 20)
        .padding(.top, 16)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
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

// MARK: - Full-Screen Pairing / Connection Settings (Option 2 + 3 Blend)

private struct PairingView: View {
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
            // Top Bar
            HStack(spacing: 10) {
                HStack(spacing: 8) {
                    Image(systemName: "key.fill")
                        .font(.system(size: 13.5, weight: .medium))
                        .foregroundColor(Theme.textMuted)
                    Text(vm.isPaired ? "CONNECTION SETTINGS" : "DEVICE PAIRING")
                        .font(.system(size: 14, weight: .semibold, design: .monospaced))
                        .foregroundColor(Theme.text)
                        .lineLimit(1)
                        .minimumScaleFactor(0.85)
                }

                Spacer(minLength: 8)

                if vm.isPaired {
                    Button {
                        Haptics.impact(.light)
                        vm.showSettings = false
                    } label: {
                        Text("Done")
                            .font(.system(size: 13, weight: .medium, design: .monospaced))
                            .foregroundColor(Theme.textDim)
                            .padding(.vertical, 4)
                            .padding(.horizontal, 6)
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.bottom, 16)

            DividerLine()

            // Status Hero
            HStack(alignment: .center, spacing: 12) {
                VStack(alignment: .leading, spacing: 6) {
                    Text("STORAGE")
                        .font(.system(size: 10.5, weight: .medium, design: .monospaced))
                        .foregroundColor(Theme.textMuted)
                        .kerning(0.8)

                    HStack(spacing: 10) {
                        Circle()
                            .fill(vm.isPaired ? Theme.success : Theme.warning)
                            .frame(width: 11, height: 11)
                        Text(vm.isPaired ? "Paired" : "Setup Required")
                            .font(.system(size: 26, weight: .semibold, design: .monospaced))
                            .foregroundColor(vm.isPaired ? Theme.text : Theme.textDim)
                            .lineLimit(1)
                            .minimumScaleFactor(0.75)
                    }
                }

                Spacer(minLength: 8)

                VStack(alignment: .trailing, spacing: 6) {
                    Text("VAULT")
                        .font(.system(size: 10.5, weight: .medium, design: .monospaced))
                        .foregroundColor(Theme.textMuted)
                        .kerning(0.8)

                    Text("Keychain")
                        .font(.system(size: 14, weight: .medium, design: .monospaced))
                        .foregroundColor(Theme.textDim)
                }
            }
            .padding(.vertical, 20)

            DividerLine()

            // Fields
            VStack(alignment: .leading, spacing: 16) {
                Text("Enter your Raspberry Pi relay URL and master device key. Credentials are saved securely in the iOS Keychain.")
                    .font(.system(size: 13))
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
                    SecureField(vm.isPaired ? "Enter new pairing token" : "Paste pairing token", text: $tokenInput)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .focused($focusedField, equals: .token)
                        .recessedField(isFocused: focusedField == .token, isError: vm.pairingError != nil)
                }
            }
            .padding(.vertical, 18)

            DividerLine()

            // Widget Sync Diagnostic
            VStack(spacing: 4) {
                HStack {
                    Text("WIDGET SYNC")
                        .font(.system(size: 10.5, weight: .medium, design: .monospaced))
                        .foregroundColor(Theme.textMuted)
                        .kerning(0.6)
                    Spacer()
                    Text(SharedStore.syncStatusText)
                        .font(.system(size: 11.5, weight: .regular, design: .monospaced))
                        .foregroundColor(SharedStore.isSyncAvailable ? Theme.success : Theme.warning)
                }
                HStack {
                    Spacer()
                    Text(SharedStore.diagnosticSummary)
                        .font(.system(size: 10, design: .monospaced))
                        .foregroundColor(Theme.textMuted)
                }
            }
            .padding(.vertical, 12)

            DividerLine()

            Spacer(minLength: 16)

            // Bottom Thumb Zone
            VStack(spacing: 12) {
                Group {
                    if let err = vm.pairingError {
                        LogLineView(text: err, tone: .error)
                            .transition(.opacity)
                    } else {
                        Color.clear
                    }
                }
                .frame(minHeight: 22)

                Button {
                    focusedField = nil
                    Task {
                        await vm.pair(url: urlInput, token: tokenInput)
                    }
                } label: {
                    Group {
                        if vm.isPairing {
                            ProgressView()
                                .tint(Theme.bg)
                        } else {
                            Text(vm.isPaired ? "Verify & Update Key" : "Pair Device")
                                .font(.system(size: 14.5, weight: .semibold))
                        }
                    }
                    .padding(.vertical, 4)
                }
                .buttonStyle(PrimaryCTAButtonStyle())
                .disabled(vm.isPairing)

                if vm.isPaired {
                    Button {
                        focusedField = nil
                        vm.unpair()
                    } label: {
                        HStack(spacing: 8) {
                            Image(systemName: "trash")
                                .font(.system(size: 13.5, weight: .medium))
                            Text("Clear Keychain & Unpair")
                                .font(.system(size: 13, weight: .medium))
                        }
                        .foregroundColor(Theme.danger)
                        .padding(.vertical, 4)
                    }
                    .buttonStyle(MechanicalTileButtonStyle(borderColor: Theme.cardBorder))
                }
            }
            .padding(.bottom, 12)
        }
        .padding(.horizontal, 20)
        .padding(.top, 16)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .contentShape(Rectangle())
        .onTapGesture {
            focusedField = nil
        }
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
                .contentTransition(.numericText())
                .animation(.easeOut(duration: 0.22), value: value)
                .foregroundColor(valueColor)
                .lineLimit(1)
        }
    }
}

private struct HeroStatusView: View {
    let state: BadgeState
    let latency: Double?
    @State private var pulse = false

    var body: some View {
        HStack(alignment: .center, spacing: 12) {
            VStack(alignment: .leading, spacing: 6) {
                Text("POWER STATE")
                    .font(.system(size: 10.5, weight: .medium, design: .monospaced))
                    .foregroundColor(Theme.textMuted)
                    .kerning(0.8)

                HStack(spacing: 10) {
                    ZStack {
                        Circle()
                            .fill(dotColor)
                            .frame(width: 22, height: 22)
                            .blur(radius: 7)
                            .opacity(glowOpacity)
                            .animation(
                                isPulsing
                                    ? .easeInOut(duration: 0.75).repeatForever(autoreverses: true)
                                    : .easeOut(duration: 0.35),
                                value: pulse
                            )
                        Circle()
                            .fill(dotColor)
                            .frame(width: 11, height: 11)
                            .opacity(isPulsing ? (pulse ? 0.35 : 1.0) : 1.0)
                            .animation(
                                isPulsing
                                    ? .easeInOut(duration: 0.75).repeatForever(autoreverses: true)
                                    : .default,
                                value: pulse
                            )
                    }
                    .frame(width: 14, height: 14)
                    Text(labelText)
                        .font(.system(size: 28, weight: .semibold, design: .monospaced))
                        .foregroundColor(textColor)
                        .lineLimit(1)
                        .minimumScaleFactor(0.75)
                }
            }

            Spacer(minLength: 8)

            VStack(alignment: .trailing, spacing: 6) {
                Text("RELAY")
                    .font(.system(size: 10.5, weight: .medium, design: .monospaced))
                    .foregroundColor(Theme.textMuted)
                    .kerning(0.8)

                Text(latency.map { String(format: "%.1f ms", $0) } ?? "—")
                    .font(.system(size: 14, weight: .medium, design: .monospaced))
                    .monospacedDigit()
                    .contentTransition(.numericText())
                    .animation(.easeOut(duration: 0.22), value: latency)
                    .foregroundColor(latency == nil ? Theme.textMuted : Theme.textDim)
            }
        }
        .contentShape(Rectangle())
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

    private var glowOpacity: Double {
        switch state {
        case .online: return 0.38
        case .transitioning: return pulse ? 0.12 : 0.45
        case .checking: return 0.22
        case .offline, .unreachable: return 0.16
        }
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
        case .offline, .unreachable, .checking: return Theme.textDim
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
    @State private var pulse = false

    var body: some View {
        HStack(spacing: 7) {
            Circle()
                .fill(color)
                .frame(width: 6, height: 6)
                .opacity(isPulsing ? (pulse ? 0.4 : 1.0) : 1.0)
                .animation(
                    isPulsing
                        ? .easeInOut(duration: 0.75).repeatForever(autoreverses: true)
                        : .default,
                    value: pulse
                )
            Text(text)
                .font(.system(size: 11.5, design: .monospaced))
                .monospacedDigit()
                .contentTransition(.numericText())
                .animation(.easeOut(duration: 0.2), value: text)
                .foregroundColor(color == Theme.textMuted ? Theme.textDim : color)
                .lineLimit(2)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
        .onAppear {
            pulse = isPulsing
        }
        .onChange(of: tone) { _, _ in
            pulse = isPulsing
        }
    }

    private var isPulsing: Bool {
        tone == .pending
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
