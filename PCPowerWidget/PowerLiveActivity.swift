import ActivityKit
import SwiftUI
import WidgetKit

private enum LiveTheme {
    static let bg = Color(red: 9/255, green: 9/255, blue: 11/255)
    static let text = Color(red: 228/255, green: 228/255, blue: 231/255)
    static let textMuted = Color(red: 113/255, green: 113/255, blue: 122/255)
    static let success = Color(red: 16/255, green: 185/255, blue: 129/255)
    static let warning = Color(red: 245/255, green: 158/255, blue: 11/255)
    static let danger = Color(red: 239/255, green: 68/255, blue: 68/255)

    static func accent(for state: PowerActivityAttributes.ContentState) -> Color {
        if state.isDone { return success }
        if state.isError { return danger }
        return warning
    }
}

struct PowerLiveActivity: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: PowerActivityAttributes.self) { context in
            // Lock Screen / Banner presentation
            let state = context.state
            let accent = LiveTheme.accent(for: state)

            HStack(spacing: 12) {
                ZStack {
                    Circle()
                        .fill(accent.opacity(0.18))
                        .frame(width: 36, height: 36)
                    Image(systemName: state.symbolName)
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundColor(accent)
                        .contentTransition(.symbolEffect(.replace))
                        .symbolEffect(.pulse, options: .repeating, isActive: state.isActive)
                }

                VStack(alignment: .leading, spacing: 2) {
                    Text(context.attributes.hostName)
                        .font(.system(size: 10.5, weight: .medium, design: .monospaced))
                        .foregroundColor(LiveTheme.textMuted)
                    Text(state.title)
                        .font(.system(size: 15, weight: .semibold, design: .monospaced))
                        .foregroundColor(LiveTheme.text)
                    Text(state.detail)
                        .font(.system(size: 11.5, design: .monospaced))
                        .foregroundColor(state.isDone ? accent : (state.isError ? LiveTheme.danger : LiveTheme.textMuted))
                        .lineLimit(1)
                }

                Spacer(minLength: 8)

                if state.isActive {
                    Text(state.startedAt, style: .timer)
                        .font(.system(size: 13, weight: .medium, design: .monospaced))
                        .monospacedDigit()
                        .foregroundColor(accent)
                        .frame(minWidth: 38, alignment: .trailing)
                } else {
                    Image(systemName: state.isDone ? "checkmark.circle.fill" : "xmark.circle.fill")
                        .font(.system(size: 22))
                        .foregroundColor(accent)
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 14)
            .activityBackgroundTint(LiveTheme.bg)
            .activitySystemActionForegroundColor(LiveTheme.text)

        } dynamicIsland: { context in
            let state = context.state
            let accent = LiveTheme.accent(for: state)

            return DynamicIsland {
                // Expanded presentation
                DynamicIslandExpandedRegion(.leading) {
                    HStack(spacing: 8) {
                        ZStack {
                            Circle()
                                .fill(accent.opacity(0.18))
                                .frame(width: 26, height: 26)
                            Image(systemName: state.symbolName)
                                .font(.system(size: 13, weight: .semibold))
                                .foregroundColor(accent)
                                .contentTransition(.symbolEffect(.replace))
                                .symbolEffect(.pulse, options: .repeating, isActive: state.isActive)
                        }
                        Text(context.attributes.hostName)
                            .font(.system(size: 12, weight: .semibold, design: .monospaced))
                            .foregroundColor(LiveTheme.text)
                            .lineLimit(1)
                    }
                    .padding(.leading, 4)
                }

                DynamicIslandExpandedRegion(.trailing) {
                    if state.isActive {
                        Text(state.startedAt, style: .timer)
                            .font(.system(size: 13, weight: .semibold, design: .monospaced))
                            .monospacedDigit()
                            .foregroundColor(accent)
                            .padding(.trailing, 4)
                    } else {
                        Label {
                            Text(state.isDone ? "Done" : "Failed")
                                .font(.system(size: 12, weight: .semibold, design: .monospaced))
                        } icon: {
                            Image(systemName: state.isDone ? "checkmark.circle.fill" : "xmark.circle.fill")
                                .font(.system(size: 13, weight: .semibold))
                        }
                        .foregroundColor(accent)
                        .padding(.trailing, 4)
                    }
                }

                DynamicIslandExpandedRegion(.bottom) {
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(state.title)
                                .font(.system(size: 15, weight: .semibold, design: .monospaced))
                                .foregroundColor(LiveTheme.text)
                            Text(state.detail)
                                .font(.system(size: 12, design: .monospaced))
                                .foregroundColor(state.isDone ? accent : (state.isError ? LiveTheme.danger : LiveTheme.textMuted))
                                .lineLimit(1)
                        }
                        Spacer()
                    }
                    .padding(.horizontal, 4)
                    .padding(.top, 2)
                }
            } compactLeading: {
                ZStack {
                    Circle()
                        .fill(accent.opacity(0.22))
                        .frame(width: 22, height: 22)
                    Image(systemName: state.symbolName)
                        .font(.system(size: 11.5, weight: .bold))
                        .foregroundColor(accent)
                        .contentTransition(.symbolEffect(.replace))
                        .symbolEffect(.pulse, options: .repeating, isActive: state.isActive)
                }
                .padding(.leading, 2)
            } compactTrailing: {
                if state.isActive {
                    Text(state.startedAt, style: .timer)
                        .font(.system(size: 11, weight: .semibold, design: .monospaced))
                        .monospacedDigit()
                        .foregroundColor(accent)
                        .lineLimit(1)
                        .minimumScaleFactor(0.75)
                        .frame(width: 34, alignment: .trailing)
                        .padding(.trailing, 2)
                } else {
                    Image(systemName: state.isDone ? "checkmark.circle.fill" : "xmark.circle.fill")
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundColor(accent)
                        .padding(.trailing, 2)
                }
            } minimal: {
                Image(systemName: state.symbolName)
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundColor(accent)
                    .contentTransition(.symbolEffect(.replace))
                    .symbolEffect(.pulse, options: .repeating, isActive: state.isActive)
            }
            .keylineTint(accent)
        }
    }
}