import SwiftUI

@main
struct ApfelkisteApp: App {
    @State private var model = AppsViewModel(repository: Self.makeRepository())

    var body: some Scene {
        Window("Apfelkiste", id: "main") {
            AppsView()
                .environment(model)
                .frame(minWidth: 1080, minHeight: 640)
        }
        .windowStyle(.hiddenTitleBar)
        .defaultSize(width: 1240, height: 800)
        .commands {
            CommandGroup(after: .textEditing) {
                Button("Apps durchsuchen") { model.isSearchFocused = true }
                    .keyboardShortcut("f")
            }
            CommandMenu("Kiste") {
                ForEach(Array(AppFilter.inOrder.enumerated()), id: \.element) { index, filter in
                    Button(filter.windowTitle) { model.filter = filter }
                        .keyboardShortcut(KeyEquivalent(Character("\(index + 1)")), modifiers: .command)
                }
            }
            CommandGroup(after: .toolbar) {
                Button("Neu laden") { Task { await model.load() } }
                    .keyboardShortcut("r")
                Button(model.showsInspector ? "Informationen ausblenden" : "Informationen einblenden") {
                    model.showsInspector.toggle()
                }
                .keyboardShortcut("i", modifiers: [.command, .option])
            }
            CommandGroup(after: .pasteboard) {
                Button("Zurücksetzen …") { model.requestReset() }
                    .keyboardShortcut(.delete, modifiers: [.command, .option])
                    .disabled(model.inspectedApp.map { $0.isProtected } ?? true)
                Button("Entfernen …") { model.requestUninstall() }
                    .keyboardShortcut(.delete, modifiers: .command)
                    .disabled(model.inspectedApp.map { $0.isProtected } ?? true)
            }
        }

        Settings {
            SettingsView()
                .environment(model)
        }
    }

    private static func makeRepository() -> AppRepository {
        #if DEBUG
        if LaunchFlags.demo { return DemoAppRepository() }
        #endif
        return LocalAppRepository()
    }
}

/// Launch arguments for screenshots and UI tests. Only honored in Debug builds.
enum LaunchFlags {
    #if DEBUG
    static let demo = ProcessInfo.processInfo.arguments.contains("-ApfelkisteDemo")
    /// `-ApfelkisteFilter windfall|orphans|appStore|homebrew|direct|apple` opens that sidebar entry.
    static let filter: AppFilter? = {
        guard let raw = UserDefaults.standard.string(forKey: "ApfelkisteFilter") else { return nil }
        if raw == "windfall" { return .windfall }
        if raw == "orphans" { return .orphans }
        return AppSource(rawValue: raw).map(AppFilter.source)
    }()
    /// `-ApfelkisteSelect <name>` selects that app (and opens its inspector).
    static let select = UserDefaults.standard.string(forKey: "ApfelkisteSelect")
    /// `-ApfelkisteUninstall` opens the uninstall sheet for the selected app.
    static let uninstall = ProcessInfo.processInfo.arguments.contains("-ApfelkisteUninstall")
    /// `-ApfelkisteNoAccess` pretends Full Disk Access is missing, to try the hint without revoking it.
    static let noAccess = ProcessInfo.processInfo.arguments.contains("-ApfelkisteNoAccess")
    #else
    static let noAccess = false
    static let demo = false
    static let filter: AppFilter? = nil
    static let select: String? = nil
    static let uninstall = false
    #endif
}
