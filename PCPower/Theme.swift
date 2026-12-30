import SwiftUI
import UIKit

enum Theme {
    // Surfaces
    static let bg = Color(hex: 0x09090B)
    static let cardBg = Color(hex: 0x111113)
    static let cardBorder = Color(hex: 0x27272A)
    static let controlBg = Color(hex: 0x18181B)
    static let controlHover = Color(hex: 0x1F1F23)
    static let borderHover = Color(hex: 0x3F3F46)
    static let borderFocus = Color(hex: 0x52525B)

    // Text
    static let text = Color(hex: 0xE4E4E7)
    static let textHover = Color(hex: 0xF4F4F5)
    static let textDim = Color(hex: 0xA1A1AA)
    static let textMuted = Color(hex: 0x71717A)
    static let placeholder = Color(hex: 0x52525B)

    // Semantic Status
    static let success = Color(hex: 0x10B981)
    static let warning = Color(hex: 0xF59E0B)
    static let danger = Color(hex: 0xEF4444)

    // Radii
    static let cardRadius: CGFloat = 8
    static let controlRadius: CGFloat = 6
}

extension Color {
    init(hex: UInt32, alpha: Double = 1.0) {
        let r = Double((hex >> 16) & 0xFF) / 255.0
        let g = Double((hex >> 8) & 0xFF) / 255.0
        let b = Double(hex & 0xFF) / 255.0
        self.init(.sRGB, red: r, green: g, blue: b, opacity: alpha)
    }
}

enum Haptics {
    static func impact(_ style: UIImpactFeedbackGenerator.FeedbackStyle = .light) {
        let generator = UIImpactFeedbackGenerator(style: style)
        generator.prepare()
        generator.impactOccurred()
    }

    static func notify(_ type: UINotificationFeedbackGenerator.FeedbackType) {
        let generator = UINotificationFeedbackGenerator()
        generator.prepare()
        generator.notificationOccurred(type)
    }
}

struct PrimaryCTAButtonStyle: ButtonStyle {
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 13.5, weight: .semibold))
            .foregroundColor(isEnabled ? Theme.bg : Theme.textMuted)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 12)
            .padding(.horizontal, 14)
            .background(
                RoundedRectangle(cornerRadius: Theme.controlRadius)
                    .fill(
                        !isEnabled
                            ? Theme.controlBg
                            : (configuration.isPressed ? Theme.textHover : Theme.text)
                    )
            )
            .overlay(
                RoundedRectangle(cornerRadius: Theme.controlRadius)
                    .stroke(isEnabled ? Theme.text : Theme.cardBorder, lineWidth: 1)
            )
            .offset(y: configuration.isPressed && isEnabled ? 1 : 0)
            .animation(.easeOut(duration: 0.08), value: configuration.isPressed)
    }
}

struct MechanicalTileButtonStyle: ButtonStyle {
    var borderColor: Color = Theme.cardBorder
    var backgroundColor: Color = Theme.controlBg
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .frame(maxWidth: .infinity)
            .padding(.vertical, 13)
            .padding(.horizontal, 10)
            .background(
                ZStack {
                    RoundedRectangle(cornerRadius: Theme.controlRadius)
                        .fill(configuration.isPressed && isEnabled ? Theme.controlHover : backgroundColor)
                    // Subtle top highlight simulating raised mechanical keycap
                    if !(configuration.isPressed && isEnabled) {
                        RoundedRectangle(cornerRadius: Theme.controlRadius)
                            .strokeBorder(
                                LinearGradient(
                                    colors: [Color.white.opacity(0.08), Color.clear],
                                    startPoint: .top,
                                    endPoint: .center
                                ),
                                lineWidth: 1
                            )
                    }
                }
            )
            .overlay(
                RoundedRectangle(cornerRadius: Theme.controlRadius)
                    .stroke(configuration.isPressed && isEnabled ? Theme.borderHover : borderColor, lineWidth: 1)
            )
            .opacity(isEnabled ? 1.0 : 0.35)
            .offset(y: configuration.isPressed && isEnabled ? 1 : 0)
            .animation(.easeOut(duration: 0.08), value: configuration.isPressed)
    }
}

struct RecessedFieldModifier: ViewModifier {
    var isFocused: Bool
    var isError: Bool = false

    func body(content: Content) -> some View {
        content
            .font(.system(size: 13.5, design: .monospaced))
            .foregroundColor(Theme.text)
            .padding(.vertical, 10)
            .padding(.horizontal, 12)
            .background(
                RoundedRectangle(cornerRadius: Theme.controlRadius)
                    .fill(Theme.bg)
                    .overlay(
                        RoundedRectangle(cornerRadius: Theme.controlRadius)
                            .stroke(Color.black.opacity(0.75), lineWidth: 1)
                            .blur(radius: 1.5)
                            .offset(y: 1)
                            .mask(RoundedRectangle(cornerRadius: Theme.controlRadius))
                    )
            )
            .overlay(
                RoundedRectangle(cornerRadius: Theme.controlRadius)
                    .stroke(
                        isError
                            ? Theme.danger
                            : (isFocused ? Theme.borderFocus : Theme.cardBorder),
                        lineWidth: 1
                    )
            )
    }
}

extension View {
    func recessedField(isFocused: Bool, isError: Bool = false) -> some View {
        modifier(RecessedFieldModifier(isFocused: isFocused, isError: isError))
    }
}
