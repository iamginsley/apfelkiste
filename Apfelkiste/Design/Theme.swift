import AppKit
import SwiftUI

// Apfelkiste has its own look, a crate at the market: opaque surfaces instead of glass, flat colors instead
// of gradients, condensed heavy lettering like on price signs. Two rules carry the meaning:
//   - Red (.remove) always and only means "goes to the Trash".
//   - Green, yellow and brown always and only mean how long an app has been lying around.
// All colors are tokens in the asset catalog with a light and a dark value.

extension Font {
    /// Market sign lettering for names, titles and amounts. Everything else is the system text font.
    static func sign(_ size: CGFloat) -> Font {
        .system(size: size, weight: .heavy).width(.compressed).monospacedDigit()
    }
    static let size = Font.body.monospacedDigit()
}

enum Theme {
    static let minTapSize: CGFloat = 44
    static let listIconSize: CGFloat = 26
    static let gutter: CGFloat = 16
    static let panelRadius: CGFloat = 14
    static let controlRadius: CGFloat = 8
}

private struct PanelBackground: ViewModifier {
    @Environment(\.colorSchemeContrast) private var contrast

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: Theme.panelRadius, style: .continuous)
        content
            .background(.surface, in: shape)
            .clipShape(shape)
            .overlay(shape.strokeBorder(.ink.opacity(contrast == .increased ? 0.6 : 0.1)))
    }
}

extension View {
    /// Opaque sheet the content lies on.
    func panel() -> some View { modifier(PanelBackground()) }
}

/// Flat button for sections and secondary actions.
struct FlatButtonStyle: ButtonStyle {
    var isSelected = false
    var fillsWidth = false
    @Environment(\.isEnabled) private var isEnabled
    @State private var isHovered = false

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .fontWeight(isSelected ? .semibold : .medium)
            .foregroundStyle(isSelected ? .surface : .ink)
            .lineLimit(1)
            .padding(.horizontal, 12)
            .frame(maxWidth: fillsWidth ? .infinity : nil, minHeight: 32)
            .background(fill, in: .rect(cornerRadius: Theme.controlRadius))
            .opacity(isEnabled ? (configuration.isPressed ? 0.7 : 1) : 0.45)
            .contentShape(.rect(cornerRadius: Theme.controlRadius))
            .onHover { isHovered = $0 }
    }

    private var fill: Color {
        if isSelected { return .ink }
        return isHovered ? .controlSelected : .control
    }
}

/// The one big action of a view. Red only for things that go to the Trash.
struct LargeButtonStyle: ButtonStyle {
    var fill: Color = .remove
    var text: Color = .white
    var fillsWidth = true
    @Environment(\.isEnabled) private var isEnabled
    @State private var isHovered = false

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.sign(22))
            .foregroundStyle(text)
            .lineLimit(1)
            .padding(.horizontal, 20)
            .frame(maxWidth: fillsWidth ? .infinity : nil, minHeight: 48)
            .background(fill.opacity(isHovered && isEnabled ? 0.88 : 1), in: .rect(cornerRadius: 10))
            .opacity(isEnabled ? (configuration.isPressed ? 0.7 : 1) : 0.4)
            .contentShape(.rect(cornerRadius: 10))
            .onHover { isHovered = $0 }
    }
}

extension Int64 {
    /// "1,2 GB", like Finder.
    var fileSize: String { formatted(.byteCount(style: .file)) }
}

extension Freshness {
    var color: Color {
        switch self {
        case .fresh: .appleFresh
        case .ripening: .appleRipening
        case .windfall: .appleWindfall
        }
    }
}

/// "Läuft gerade", "Vor 3 Tagen", "Gestern", or "Keine Spur" when nothing shows the app was ever used.
func lastUsedText(_ app: InstalledApp) -> String {
    if app.isRunning { return String(localized: "Läuft gerade") }
    guard let date = app.lastUsed else { return String(localized: "Keine Spur") }
    if Calendar.current.isDateInToday(date) { return String(localized: "Heute") }
    return date.formatted(.relative(presentation: .named)).capitalizedSentence
}

private extension String {
    var capitalizedSentence: String { prefix(1).uppercased() + dropFirst() }
}
