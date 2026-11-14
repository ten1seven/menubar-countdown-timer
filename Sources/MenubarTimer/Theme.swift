import SwiftUI

/// Shared visual language for the popover, finish card, and drag bubble: an
/// always-dark surface with a soft status-colored glow, translucent panels,
/// plain system type in fixed sizes, and small tracked uppercase labels.
enum Theme {
    static let surfaceTop = Color(red: 0.07, green: 0.07, blue: 0.08)
    static let surfaceBottom = Color(red: 0.02, green: 0.02, blue: 0.03)
    static let panelFill = Color.white.opacity(0.05)
    static let panelStroke = Color.white.opacity(0.08)
    static let hairline = Color.white.opacity(0.08)
    static let track = Color.white.opacity(0.1)

    static let primary = Color.white
    static let emphasis = Color.white.opacity(0.75)
    static let secondary = Color.white.opacity(0.6)
    static let label = Color.white.opacity(0.5)
    static let tertiary = Color.white.opacity(0.4)

    /// A timer's status color: accent while running, orange in the last
    /// minute (like the menu bar ring), gray while paused.
    static func accent(for timer: CountdownTimer?, at now: Date) -> Color {
        guard let timer else { return .accentColor }
        if timer.isPaused { return tertiary }
        return timer.remaining(at: now) <= 60 ? .orange : .accentColor
    }
}

/// Dark gradient with a radial glow of the accent in the top-right corner.
struct ThemeBackground: View {
    let accent: Color
    var glowRadius: CGFloat = 380
    var glowOpacity: Double = 0.22

    var body: some View {
        ZStack {
            LinearGradient(colors: [Theme.surfaceTop, Theme.surfaceBottom], startPoint: .top, endPoint: .bottom)
            RadialGradient(colors: [accent.opacity(glowOpacity), .clear], center: .topTrailing, startRadius: 0, endRadius: glowRadius)
        }
    }
}

extension View {
    /// Translucent rounded panel with a hairline stroke.
    func themePanel(cornerRadius: CGFloat = 16, padding: CGFloat = 16) -> some View {
        self
            .padding(padding)
            .background(Theme.panelFill, in: RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous).stroke(Theme.panelStroke))
    }
}

/// Small uppercase tracked label used for section titles.
struct ThemeLabel: View {
    let text: String

    init(_ text: String) { self.text = text }

    var body: some View {
        Text(text.uppercased())
            .font(.system(size: 10, weight: .semibold))
            .tracking(0.8)
            .foregroundStyle(Theme.label)
    }
}

struct ThemeHairline: View {
    var body: some View {
        Rectangle().fill(Theme.hairline).frame(height: 1)
    }
}

/// Drawn by hand so buttons look the same in the popover and in the finish
/// card, whose panel usually isn't the key window (system styles gray out).
struct ThemeButtonStyle: ButtonStyle {
    var isProminent = false
    var verticalPadding: CGFloat = 6

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 12, weight: isProminent ? .semibold : .medium))
            .foregroundStyle(isProminent ? Color.white : Theme.emphasis)
            .padding(.horizontal, 12)
            .padding(.vertical, verticalPadding)
            .background(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(isProminent ? Color.accentColor : Color.white.opacity(0.1))
            )
            .opacity(configuration.isPressed ? 0.7 : 1)
            .contentShape(Rectangle())
    }
}
