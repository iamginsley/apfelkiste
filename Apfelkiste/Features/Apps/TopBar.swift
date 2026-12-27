import SwiftUI

/// Everything above the crate in one line: sections, search, reload, details. Replaces title bar and sidebar.
struct TopBar: View {
    @Environment(AppsViewModel.self) private var model
    /// Room for the window's traffic lights.
    private static let trafficLights: CGFloat = 78

    var body: some View {
        HStack(spacing: 6) {
            ForEach(AppFilter.inOrder, id: \.self) { filter in
                if filter == .source(.appStore) {
                    Rectangle().fill(.ink.opacity(0.15)).frame(width: 1, height: 18).padding(.horizontal, 4)
                }
                section(filter)
            }
            Spacer(minLength: 8)
            SearchField()
                .frame(minWidth: 130, maxWidth: 240)
            Button("Neu laden", systemImage: "arrow.clockwise") { Task { await model.load() } }
                .buttonStyle(FlatIconStyle())
                .help("Apps neu einlesen (⌘R)")
                .disabled(model.isLoading)
            Button(model.showsInspector ? "Tafel ausblenden" : "Tafel einblenden", systemImage: "sidebar.right") {
                model.showsInspector.toggle()
            }
            .buttonStyle(FlatIconStyle())
            .help("Tafel rechts ein- oder ausblenden (⌥⌘I)")
        }
        .padding(.leading, Self.trafficLights)
        .padding(.trailing, Theme.gutter)
        .frame(height: 52)
        .background { Color.clear.contentShape(.rect).gesture(WindowDragGesture()) }
    }

    private func section(_ filter: AppFilter) -> some View {
        let isSelected = model.filter == filter
        return Button { model.filter = filter } label: {
            HStack(spacing: 5) {
                Text(filter.shortTitle)
                Text("\(model.count(filter))")
                    .monospacedDigit()
                    .opacity(isSelected ? 0.85 : 0.75)
            }
            .fixedSize()
        }
        .buttonStyle(FlatButtonStyle(isSelected: isSelected))
        .help(filter.explanation(windfallDays: model.windfallDays))
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

private struct SearchField: View {
    @Environment(AppsViewModel.self) private var model
    @FocusState private var isFocused: Bool

    var body: some View {
        @Bindable var model = model
        HStack(spacing: 8) {
            Image(systemName: "magnifyingglass").foregroundStyle(.inkSecondary).accessibilityHidden(true)
            TextField("Suchen", text: $model.searchText)
                .textFieldStyle(.plain)
                .focused($isFocused)
                .accessibilityLabel("Apps durchsuchen")
                .onExitCommand {
                    model.searchText = ""
                    isFocused = false
                }
            if !model.searchText.isEmpty {
                Button("Suche leeren", systemImage: "xmark") { model.searchText = "" }
                    .labelStyle(.iconOnly)
                    .buttonStyle(.plain)
                    .foregroundStyle(.inkSecondary)
            }
        }
        .padding(.horizontal, 10)
        .frame(height: 32)
        .background(.surface, in: .rect(cornerRadius: Theme.controlRadius))
        .overlay {
            RoundedRectangle(cornerRadius: Theme.controlRadius)
                .strokeBorder(isFocused ? Color.accentColor : .ink.opacity(0.12), lineWidth: isFocused ? 2 : 1)
        }
        .onChange(of: model.isSearchFocused) { _, wanted in
            guard wanted else { return }
            isFocused = true
            model.isSearchFocused = false
        }
    }
}

/// Icon without a background until the pointer is over it.
private struct FlatIconStyle: ButtonStyle {
    @Environment(\.isEnabled) private var isEnabled
    @State private var isHovered = false

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .labelStyle(.iconOnly)
            .foregroundStyle(.ink)
            .frame(width: 32, height: 32)
            .background(isHovered ? Color.control : .clear, in: .rect(cornerRadius: Theme.controlRadius))
            .opacity(isEnabled ? (configuration.isPressed ? 0.6 : 1) : 0.4)
            .contentShape(.rect)
            .onHover { isHovered = $0 }
    }
}

extension AppFilter {
    static let inOrder: [AppFilter] = [.all, .windfall, .orphans, .source(.appStore), .source(.homebrew),
                                       .source(.direct), .source(.apple)]

    /// For the Window menu, Mission Control and the "Kiste" menu.
    var windowTitle: String {
        switch self {
        case .all: String(localized: "Alle Apps")
        case .windfall: Freshness.windfall.title
        case .orphans: String(localized: "Reste")
        case .source(let source): source.title
        }
    }

    var shortTitle: String {
        switch self {
        case .all: String(localized: "Alle")
        case .source(.direct): String(localized: "Direkt")
        default: windowTitle
        }
    }

    /// Lettering on the crate.
    var crateTitle: String { self == .all ? String(localized: "Deine Kiste") : windowTitle }

    func explanation(windfallDays: Int) -> String {
        switch self {
        case .all: String(localized: "Alle Apps auf deinem Mac")
        case .windfall: String(localized: "Apps, die du seit \(windfallDays) Tagen nicht benutzt hast")
        case .orphans: String(localized: "Was gelöschte Apps zurückgelassen haben")
        case .source(.appStore): String(localized: "Aus dem Mac App Store")
        case .source(.homebrew): String(localized: "Per Homebrew installiert")
        case .source(.direct): String(localized: "Direkt aus dem Netz geladen")
        case .source(.apple): String(localized: "Apps von Apple")
        }
    }
}
