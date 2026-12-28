import AppKit
import SwiftUI

/// Leftovers grouped by the removed app's bundle ID; expand a group to see each folder.
struct OrphanList: View {
    @Environment(AppsViewModel.self) private var model

    var body: some View {
        List {
            if !model.orphansLeftBehind.isEmpty {
                leftBehindHint
            }
            ForEach(model.visibleOrphans) { group in
                OrphanRow(group: group)
            }
        }
        .scrollContentBackground(.hidden)
        .overlay { emptyState }
    }

    private var leftBehindHint: some View {
        let urls = model.orphansLeftBehind
        return VStack(alignment: .leading, spacing: 8) {
            Label(urls.count == 1 ? "1 Ordner ist geblieben" : "\(urls.count) Ordner sind geblieben",
                  systemImage: "exclamationmark.triangle.fill")
                .font(.headline)
            Text("macOS schützt die Daten anderer Apps. Mit Festplattenvollzugriff kann Apfelkiste sie entfernen, sonst zieh sie im Finder selbst in den Papierkorb.")
                .foregroundStyle(.inkSecondary)
                .fixedSize(horizontal: false, vertical: true)
            HStack {
                Button("Im Finder zeigen") { NSWorkspace.shared.activateFileViewerSelecting(urls) }
                Button("Festplattenvollzugriff …") { model.openAccessSettings() }
                Spacer()
                Button("Ausblenden") { model.dismissLeftBehind() }
                    .buttonStyle(.borderless)
            }
        }
        .padding(.vertical, 6)
    }

    @ViewBuilder
    private var emptyState: some View {
        if model.visibleOrphans.isEmpty {
            if model.isScanningOrphans {
                ProgressView("Reste werden gesucht …")
            } else if !model.searchText.isEmpty {
                ContentUnavailableView.search(text: model.searchText)
            } else {
                ContentUnavailableView {
                    Label { Text("Keine Reste") } icon: { FreshnessApple(freshness: .fresh, size: 44) }
                } description: {
                    Text(model.hasFullDiskAccess
                         ? "Gelöschte Apps haben nichts zurückgelassen."
                         : "Nichts gefunden. Ohne Festplattenvollzugriff sieht Apfelkiste aber nicht alles.")
                }
            }
        }
    }
}

struct OrphanRow: View {
    let group: OrphanGroup
    @Environment(AppsViewModel.self) private var model
    @State private var expanded = false

    var body: some View {
        DisclosureGroup(isExpanded: $expanded) {
            ForEach(group.leftovers) { leftover in
                HStack(spacing: 10) {
                    Image(nsImage: NSWorkspace.shared.icon(forFile: leftover.url.path(percentEncoded: false)))
                        .resizable()
                        .frame(width: 20, height: 20)
                    VStack(alignment: .leading, spacing: 1) {
                        Text(leftover.kind.title)
                        Text((leftover.url.path(percentEncoded: false) as NSString).abbreviatingWithTildeInPath)
                            .font(.caption)
                            .foregroundStyle(.inkSecondary)
                            .lineLimit(1)
                            .truncationMode(.middle)
                    }
                    Spacer()
                    if leftover.requiresAdmin {
                        Image(systemName: "lock")
                            .foregroundStyle(.inkSecondary)
                            .help("Braucht dein Admin-Passwort")
                    }
                    Text(leftover.size?.fileSize ?? "…").font(.size).foregroundStyle(.inkSecondary)
                }
                .accessibilityElement(children: .combine)
                .contextMenu {
                    Button("Im Finder zeigen") { NSWorkspace.shared.activateFileViewerSelecting([leftover.url]) }
                }
            }
        } label: {
            HStack(spacing: 10) {
                Toggle(isOn: Binding(get: { model.orphanSelection.contains(group.id) },
                                     set: { _ in model.toggleOrphan(group) })) {
                    Text(group.displayName)
                }
                .toggleStyle(.checkbox)
                .tint(.remove)
                .labelsHidden()
                CoreMark(color: model.orphanSelection.contains(group.id) ? .remove : .appleWindfall)
                    .frame(width: 24, height: 24)
                VStack(alignment: .leading, spacing: 2) {
                    Text(group.displayName)
                        .fontWeight(.medium)
                    Text("\(group.bundleID) · \(group.kindsSummary)")
                        .font(.caption)
                        .foregroundStyle(.inkSecondary)
                        .lineLimit(1)
                        .truncationMode(.middle)
                    if group.vendorStillInstalled {
                        Label("Vom selben Hersteller ist noch eine App da, bitte prüfen", systemImage: "questionmark.circle")
                            .font(.caption)
                            .foregroundStyle(.inkSecondary)
                    }
                }
                Spacer()
                if group.requiresAdmin {
                    Image(systemName: "lock")
                        .foregroundStyle(.inkSecondary)
                        .help("Braucht dein Admin-Passwort")
                        .accessibilityLabel("Braucht dein Admin-Passwort")
                }
                Text(group.size.fileSize)
                    .font(.size)
                    .foregroundStyle(.inkSecondary)
            }
            .padding(.vertical, 3)
            .contentShape(Rectangle())
            .onTapGesture { model.toggleOrphan(group) }
        }
        .contextMenu {
            Button("Im Finder zeigen") { NSWorkspace.shared.activateFileViewerSelecting(group.leftovers.map(\.url)) }
        }
    }
}

/// The panel next to the leftovers: what is chosen, how much it frees, and the red button.
struct OrphanPanel: View {
    @Environment(AppsViewModel.self) private var model
    @State private var confirming = false
    @State private var working = false
    @State private var failure: String?

    var body: some View {
        let count = model.orphanSelection.count
        VStack(alignment: .leading, spacing: 20) {
            Text(count == 0 ? "Was darf weg?" : count == 1 ? "Reste einer App" : "Reste von \(count) Apps")
                .font(.sign(34))
                .accessibilityAddTraits(.isHeader)
            if count == 0 {
                Text("Das haben gelöschte Apps auf deinem Mac zurückgelassen. Hak an, was in den Papierkorb soll.")
                    .foregroundStyle(.inkSecondary)
            } else {
                HStack(alignment: .firstTextBaseline) {
                    Text("Wird frei").foregroundStyle(.inkSecondary)
                    Spacer()
                    Text(model.selectedOrphansSize.fileSize)
                        .font(.sign(28))
                        .contentTransition(.numericText())
                }
            }
            Spacer(minLength: 0)
            VStack(spacing: 8) {
                Button { confirming = true } label: {
                    if working { ProgressView().controlSize(.small) } else { Text("Entfernen …") }
                }
                .buttonStyle(LargeButtonStyle())
                .disabled(count == 0 || working)
                .help("Die ausgewählten Reste in den Papierkorb legen")
                selectAll
            }
        }
        .padding(20)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .confirmationDialog(count == 1 ? "Reste einer App in den Papierkorb legen?" : "Reste von \(count) Apps in den Papierkorb legen?",
                            isPresented: $confirming) {
            Button("In den Papierkorb legen", role: .destructive) { remove() }
        } message: {
            Text(model.selectedOrphans.contains(where: \.requiresAdmin)
                 ? "\(model.selectedOrphansSize.fileSize). Einige liegen außerhalb deines Benutzerordners, dafür fragt macOS nach deinem Passwort."
                 : "\(model.selectedOrphansSize.fileSize). Aus dem Papierkorb kannst du alles zurückholen.")
        }
        .alert("Reste nicht entfernt", isPresented: Binding(get: { failure != nil }, set: { if !$0 { failure = nil } })) {
            Button("OK") {}
        } message: {
            Text(failure ?? "")
        }
    }

    private var selectAll: some View {
        Button(model.allOrphansSelected ? "Auswahl aufheben" : "Alle auswählen") { model.toggleAllOrphans() }
            .buttonStyle(FlatButtonStyle(fillsWidth: true))
            .disabled(!model.canSelectAllOrphans)
    }

    private func remove() {
        working = true
        Task {
            do {
                try await model.removeSelectedOrphans()
            } catch {
                failure = error.localizedDescription
            }
            working = false
        }
    }
}

/// Explains Full Disk Access once, above the list, until it is granted or dismissed.
struct AccessHint: View {
    @Environment(AppsViewModel.self) private var model

    var body: some View {
        HStack(spacing: 14) {
            Image(systemName: "lock.shield.fill")
                .font(.system(size: 26))
                .foregroundStyle(.ink)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(model.didOpenAccessSettings ? "Schon eingeschaltet?" : "Festplattenvollzugriff fehlt")
                    .font(.headline)
                // A line limit, not fixedSize: when SwiftUI asks for the window's minimum size it proposes a tiny
                // width, and a text free to grow vertically then claimed thousands of points and pushed the
                // whole window content (sidebar and hero) out of view.
                Text(model.didOpenAccessSettings
                     ? "Dann starte Apfelkiste einmal neu, damit der Festplattenvollzugriff gilt. Danach ist das erledigt."
                     : "Ohne ihn sieht Apfelkiste nicht alle Reste und kann die Container anderer Apps nicht entfernen. Du musst Apfelkiste nur einmal in den Systemeinstellungen einschalten.")
                    .font(.callout)
                    .foregroundStyle(.inkSecondary)
                    .lineLimit(3)
            }
            .frame(minWidth: 280, maxWidth: .infinity, alignment: .leading)
            if model.didOpenAccessSettings {
                Button("Neu starten") { FullDiskAccess.relaunch() }
                    .buttonStyle(FlatButtonStyle())
            }
            Button("Einschalten …") { model.openAccessSettings() }
                .buttonStyle(FlatButtonStyle())
            Button {
                model.accessHintDismissed = true
            } label: {
                Image(systemName: "xmark")
                    .font(.callout.weight(.semibold))
                    .frame(width: 44, height: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .foregroundStyle(.inkSecondary)
            .help("Ausblenden")
            .accessibilityLabel("Hinweis ausblenden")
        }
        .padding(.leading, 18)
        .padding(.trailing, 6)
        .padding(.vertical, 8)
        .panel()
    }
}
