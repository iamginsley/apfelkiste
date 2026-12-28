import AppKit
import SwiftUI

/// The main window: sections on top, the crate with every app as an apple, the list below it, and the panel
/// with details and the big actions on the right.
struct AppsView: View {
    @Environment(AppsViewModel.self) private var model
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// A third of the window, so the apples grow with it.
    @State private var crateHeight: CGFloat = 250

    var body: some View {
        @Bindable var model = model
        VStack(spacing: 0) {
            TopBar()
            HStack(alignment: .top, spacing: Theme.gutter) {
                VStack(spacing: Theme.gutter) {
                    CrateView()
                        .frame(height: crateHeight)
                    if !model.hasFullDiskAccess && !model.accessHintDismissed {
                        AccessHint()
                            .transition(.opacity)
                    }
                    if model.filter == .orphans {
                        OrphanList()
                            .panel()
                    } else {
                        AppTable()
                            .overlay { emptyState }
                            .panel()
                    }
                }
                if model.showsInspector {
                    SidePanel()
                        .frame(width: 300)
                        .panel()
                        .transition(.move(edge: .trailing).combined(with: .opacity))
                }
            }
            .padding([.horizontal, .bottom], Theme.gutter)
        }
        .onGeometryChange(for: CGFloat.self) { min(max($0.size.height * 0.33, 190), 440).rounded() } action: { crateHeight = $0 }
        .foregroundStyle(.ink)
        .background(.ground)
        .ignoresSafeArea(edges: .top)
        .animation(reduceMotion ? nil : .default, value: model.hasFullDiskAccess)
        .animation(reduceMotion ? nil : .spring(duration: 0.35), value: model.showsInspector)
        .navigationTitle(model.filter.windowTitle)
        .sheet(item: $model.removalRequest) { request in
            UninstallSheet(model: UninstallViewModel(app: request.app, mode: request.mode, repository: model.repository,
                                                     otherBundleIDs: model.otherBundleIDs))
        }
        .task {
            await model.load()
            applyLaunchFlags()
        }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            // Coming back from System Settings: with Full Disk Access, look again for what was hidden.
            let hadAccess = model.hasFullDiskAccess
            model.refreshAccess()
            model.markRunning()
            if !hadAccess && model.hasFullDiskAccess { Task { await model.loadOrphans() } }
        }
    }

    @ViewBuilder
    private var emptyState: some View {
        if model.isLoading && model.apps.isEmpty {
            ProgressView("Apfelkiste wird gefüllt …")
        } else if model.visibleApps.isEmpty && !model.searchText.isEmpty {
            ContentUnavailableView.search(text: model.searchText)
        } else if model.visibleApps.isEmpty && model.filter == .windfall {
            ContentUnavailableView {
                Label { Text("Kein Fallobst") } icon: { FreshnessApple(freshness: .fresh, size: 44) }
            } description: {
                Text("Alles frisch gepflückt. Jede App war in den letzten \(model.windfallDays) Tagen aktiv.")
            }
        } else if model.visibleApps.isEmpty && !model.isLoading {
            ContentUnavailableView("Keine Apps", systemImage: "shippingbox",
                                   description: Text("In dieser Kategorie liegt nichts."))
        }
    }

    private func applyLaunchFlags() {
        if let filter = LaunchFlags.filter { model.filter = filter }
        if let name = LaunchFlags.select, let app = model.apps.first(where: { $0.name == name }) {
            model.selection = [app.id]
            if LaunchFlags.uninstall { model.requestUninstall(app) }
        }
    }
}

#if DEBUG
#Preview {
    AppsView()
        .environment(AppsViewModel(repository: DemoAppRepository()))
        .frame(width: 1240, height: 800)
}
#endif
