import AppKit
import SwiftUI

/// The app list, sortable by every column like "Programs and Features".
struct AppTable: View {
    @Environment(AppsViewModel.self) private var model
    @State private var scroller = TableScroller()

    var body: some View {
        @Bindable var model = model
        let maxSize = max(model.visibleApps.compactMap(\.size).max() ?? 1, 1)
        Table(model.visibleApps, selection: $model.selection, sortOrder: $model.sortOrder) {
            TableColumn("Name", value: \.sortName) { app in
                HStack(spacing: 8) {
                    AppIconView(url: app.url)
                    Text(app.name)
                        .fontWeight(.medium)
                    if app.isProtected {
                        Image(systemName: "lock.fill")
                            .foregroundStyle(.inkSecondary)
                            .imageScale(.small)
                            .help("Gehört zu macOS und kann nicht entfernt werden")
                            .accessibilityLabel("Geschützt")
                    }
                }
            }
            .width(min: 160, ideal: 190)

            TableColumn("Version", value: \.sortVersion) { app in
                Text(app.version ?? "–")
                    .foregroundStyle(.inkSecondary)
            }
            .width(min: 50, ideal: 64)

            TableColumn("Größe", value: \.sortSize) { app in
                HStack(spacing: 8) {
                    if let size = app.size {
                        SizeBar(fraction: Double(size) / Double(maxSize))
                        Spacer(minLength: 0)
                        Text(size.fileSize)
                    } else {
                        Spacer(minLength: 0)
                        Text("…").foregroundStyle(.tertiary).accessibilityLabel("Wird ermittelt")
                    }
                }
                .font(.size)
            }
            .width(min: 110, ideal: 130)

            TableColumn("Herkunft", value: \.sortSource) { app in
                Text(app.source.title)
                    .foregroundStyle(.inkSecondary)
            }
            .width(min: 80, ideal: 104)

            TableColumn("Zuletzt aktiv", value: \.sortLastUsed) { app in
                HStack(spacing: 6) {
                    FreshnessApple(freshness: model.freshness(of: app))
                    Text(lastUsedText(app))
                }
                .accessibilityElement(children: .combine)
            }
            .width(min: 120, ideal: 150)
        }
        .tableStyle(.inset)
        .alternatingRowBackgrounds(.disabled)
        .scrollContentBackground(.hidden)
        .contentMargins(.bottom, 8, for: .scrollContent)
        .onChange(of: model.revealRequest) { _, id in
            guard let id else { return }
            // Keys go to the list now, so arrows and typing continue from the picked app.
            scroller.focus()
            if let row = model.visibleApps.firstIndex(where: { $0.id == id }) { scroller.scroll(toRow: row) }
            model.revealRequest = nil
        }
        .contextMenu(forSelectionType: InstalledApp.ID.self) { ids in
            let apps = model.apps.filter { ids.contains($0.id) }
            if let app = apps.first, apps.count == 1 {
                Button("Öffnen") { NSWorkspace.shared.open(app.url) }
                Button("Im Finder zeigen") { NSWorkspace.shared.activateFileViewerSelecting([app.url]) }
                Divider()
                Button("Zurücksetzen …") { model.requestReset(app) }
                    .disabled(app.isProtected)
                Button("Entfernen …", role: .destructive) { model.requestUninstall(app) }
                    .disabled(app.isProtected)
            }
        } primaryAction: { ids in
            guard ids.count == 1, let app = model.apps.first(where: { ids.contains($0.id) }) else { return }
            NSWorkspace.shared.open(app.url)
        }
        // Type to select, like Finder: letters typed while the list has focus jump to the matching app.
        .onKeyPress(phases: .down) { press in
            guard press.modifiers.isDisjoint(with: [.command, .control, .option]),
                  press.characters.count == 1, let character = press.characters.first,
                  character.isLetter || character.isNumber || character == " " || character.isPunctuation,
                  let id = model.typeSelect(character) else { return .ignored }
            if let row = model.visibleApps.firstIndex(where: { $0.id == id }) { scroller.scroll(toRow: row) }
            return .handled
        }
        .background(TableFinder(scroller: scroller))
    }
}

/// Scrolls the list's own NSTableView. SwiftUI's `ScrollViewReader.scrollTo` on a macOS `Table` can scroll
/// the views around it too, which pushed the whole window content (hero and sidebar) up.
@MainActor
final class TableScroller {
    weak var tableView: NSTableView?

    func focus() {
        guard let tableView else { return }
        tableView.window?.makeFirstResponder(tableView)
    }

    /// AppKit would put the cursor into the search field, and typing would filter instead of jump.
    func focusAtLaunch() {
        guard !Self.didFocusAtLaunch else { return }
        Self.didFocusAtLaunch = true
        focus()
    }

    private static var didFocusAtLaunch = false

    func scroll(toRow row: Int) {
        guard let tableView, row < tableView.numberOfRows else { return }
        // Only the table's own clip view moves.
        tableView.scrollRowToVisible(row)
    }
}

/// Finds the NSTableView behind the SwiftUI Table it sits behind. SwiftUI builds it as an NSOutlineView.
private struct TableFinder: NSViewRepresentable {
    let scroller: TableScroller

    func makeNSView(context: Context) -> NSView { NSView() }

    func updateNSView(_ view: NSView, context: Context) {
        guard scroller.tableView == nil else { return }
        DispatchQueue.main.async {
            var ancestor = view.superview
            while let current = ancestor {
                if let table = Self.table(in: current) {
                    scroller.tableView = table
                    scroller.focusAtLaunch()
                    return
                }
                ancestor = current.superview
            }
        }
    }

    private static func table(in view: NSView) -> NSTableView? {
        if let table = view as? NSTableView { return table }
        for subview in view.subviews {
            if let table = table(in: subview) { return table }
        }
        return nil
    }
}

/// A slim bar next to the size, relative to the biggest app in view, so heavy apps stand out while scanning.
private struct SizeBar: View {
    let fraction: Double

    var body: some View {
        Rectangle()
            .fill(.ink.opacity(0.12))
            .overlay(alignment: .leading) {
                Rectangle().fill(.ink).frame(width: max(2, 44 * min(max(fraction, 0), 1)))
            }
            .frame(width: 44, height: 5)
            .accessibilityHidden(true)
    }
}
