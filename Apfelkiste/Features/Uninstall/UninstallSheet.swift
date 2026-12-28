import AppKit
import SwiftUI

/// Shows what will go to the Trash (the app plus its leftovers, or for a reset only its data) and lets the
/// user untick anything.
struct UninstallSheet: View {
    @State var model: UninstallViewModel
    @Environment(AppsViewModel.self) private var apps
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        VStack(spacing: 0) {
            header
            Divider()
            content
                .frame(minHeight: 300)
            Divider()
            footer
                .padding(16)
        }
        .frame(width: 580)
        .foregroundStyle(.ink)
        .background(.surface)
        .task { await model.search() }
    }

    private var title: String {
        switch (isReset, model.isFinished) {
        case (false, false): "\(model.app.name) entfernen?"
        case (false, true): "\(model.app.name) entfernt"
        case (true, false): "\(model.app.name) zurücksetzen?"
        case (true, true): "\(model.app.name) zurückgesetzt"
        }
    }

    /// Icon and name left, what it frees on the right like a price.
    private var header: some View {
        HStack(alignment: .center, spacing: 16) {
            AppIconView(url: model.app.url, size: 64)
            VStack(alignment: .leading, spacing: 4) {
                Text(title)
                    .font(.sign(30))
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                    .accessibilityAddTraits(.isHeader)
                Text(isReset
                     ? "Einstellungen und Daten kommen in den Papierkorb. Die App bleibt und startet wie frisch installiert."
                     : "Die App und die angehakten Reste kommen in den Papierkorb. Von dort kannst du alles zurückholen.")
                    .foregroundStyle(.inkSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(20)
    }

    @ViewBuilder
    private var content: some View {
        if model.isSelf {
            ContentUnavailableView {
                Label("Die Kiste kann sich nicht selbst wegwerfen", systemImage: "shippingbox")
            } description: {
                Text("Beende Apfelkiste und zieh sie im Finder in den Papierkorb.")
            }
        } else {
            switch model.phase {
            case .searching:
                ProgressView("Reste werden gesucht …")
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            case .done where isReset:
                ContentUnavailableView {
                    Label { Text("Wie neu") } icon: { FreshnessApple(freshness: .fresh, size: 44) }
                } description: {
                    Text("\(model.app.name) startet beim nächsten Öffnen wie frisch installiert.")
                }
            case .done:
                ContentUnavailableView {
                    Label { Text("Im Papierkorb") } icon: { FreshnessApple(freshness: .windfall, size: 44) }
                } description: {
                    Text("\(model.app.name) ist raus aus der Kiste.")
                }
            case .leftBehind(let urls):
                leftBehind(urls)
            default:
                list
            }
        }
    }

    /// The app is gone, but macOS kept some folders (usually other apps' containers) out of reach.
    private func leftBehind(_ urls: [URL]) -> some View {
        ContentUnavailableView {
            Label {
                Text(isReset ? "Zurückgesetzt, \(urls.count) Ordner geblieben" : "App im Papierkorb, \(urls.count) Reste geblieben")
            } icon: {
                FreshnessApple(freshness: .ripening, size: 44)
            }
        } description: {
            Text("macOS schützt die Daten anderer Apps. Gib Apfelkiste Festplattenvollzugriff und lösch die Reste noch einmal, oder zieh sie im Finder selbst in den Papierkorb.")
        } actions: {
            HStack {
                Button("Im Finder zeigen") { NSWorkspace.shared.activateFileViewerSelecting(urls) }
                Button("Festplattenvollzugriff …") { apps.openAccessSettings() }
            }
        }
    }

    private var list: some View {
        List {
            if !isReset {
                Section {
                    row(icon: AnyView(AppIconView(url: model.app.url)), title: model.app.name,
                        detail: model.app.url.deletingLastPathComponent().path(percentEncoded: false), size: model.app.size)
                } header: {
                    Text("App")
                }
            }

            Section {
                if model.leftovers.isEmpty {
                    Text(isReset ? "Keine Daten gefunden. Die App ist schon wie neu." : "Keine Reste gefunden. Sauber!")
                        .foregroundStyle(.inkSecondary)
                } else {
                    ForEach(model.leftovers) { leftover in
                        Toggle(isOn: Binding(get: { model.selected.contains(leftover.id) },
                                             set: { _ in model.toggle(leftover) })) {
                            row(icon: AnyView(Image(nsImage: NSWorkspace.shared.icon(forFile: leftover.url.path(percentEncoded: false)))
                                    .resizable().frame(width: Theme.listIconSize, height: Theme.listIconSize)),
                                title: leftover.kind.title,
                                detail: leftover.url.abbreviatedPath,
                                size: leftover.size,
                                notes: notes(for: leftover))
                        }
                        .contextMenu {
                            Button("Im Finder zeigen") { NSWorkspace.shared.activateFileViewerSelecting([leftover.url]) }
                        }
                    }
                }
            } header: {
                Text(isReset ? "Daten" : "Reste")
            }

            if !isReset, let command = model.brewCommand {
                Section("Homebrew") {
                    Text("Installiert per Homebrew. Damit Homebrew Bescheid weiß, kannst du stattdessen im Terminal ausführen:")
                        .foregroundStyle(.inkSecondary)
                    HStack {
                        Text(command).font(.callout.monospaced()).textSelection(.enabled)
                        Spacer()
                        Button("Kopieren", systemImage: "doc.on.doc") {
                            NSPasteboard.general.clearContents()
                            NSPasteboard.general.setString(command, forType: .string)
                        }
                        .labelStyle(.iconOnly)
                        .help("Befehl kopieren")
                    }
                }
            }
        }
        .listStyle(.inset)
        .scrollContentBackground(.hidden)
        .tint(.remove)
        .disabled(model.phase == .working)
    }

    private func notes(for leftover: Leftover) -> [(String, String)] {
        var notes: [(String, String)] = []
        if leftover.match == .likely { notes.append((String(localized: "Wahrscheinlich, bitte prüfen"), "questionmark.circle")) }
        if leftover.isReceipt {
            notes.append((String(localized: "Wird vergessen, nicht verschoben"), "doc.badge.ellipsis"))
        } else if leftover.requiresAdmin {
            notes.append((String(localized: "Braucht dein Admin-Passwort"), "lock"))
        }
        if leftover.launchdLabel != nil { notes.append((String(localized: "Wird vorher gestoppt"), "stop.circle")) }
        return notes
    }

    private func row(icon: AnyView, title: String, detail: String, size: Int64?, notes: [(String, String)] = []) -> some View {
        HStack(spacing: 10) {
            icon
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                Text(detail).font(.caption).foregroundStyle(.inkSecondary).lineLimit(1).truncationMode(.middle)
                ForEach(notes, id: \.0) { note, symbol in
                    Label(note, systemImage: symbol)
                        .font(.caption)
                        .foregroundStyle(.inkSecondary)
                }
            }
            Spacer()
            Text(size?.fileSize ?? "…").font(.size).foregroundStyle(.inkSecondary)
        }
        .accessibilityElement(children: .combine)
    }

    private var isReset: Bool { model.mode == .reset }

    private var footer: some View {
        HStack {
            if case .failed(let message) = model.phase {
                Label(message, systemImage: "exclamationmark.triangle.fill")
                    .fontWeight(.medium)
                    .fixedSize(horizontal: false, vertical: true)
                    .help(message)
            } else if model.phase == .ready, !model.isSelf {
                VStack(alignment: .leading, spacing: 0) {
                    Text("\(model.totalSize.fileSize) werden frei")
                        .font(.sign(22))
                        .contentTransition(.numericText())
                    if model.needsAdmin {
                        Text("macOS fragt nach deinem Passwort").font(.callout).foregroundStyle(.inkSecondary)
                    }
                }
            }
            Spacer()
            if model.isFinished || model.isSelf {
                Button("Fertig") { dismiss() }
                    .buttonStyle(LargeButtonStyle(fill: .ink, text: .surface, fillsWidth: false))
                    .keyboardShortcut(.defaultAction)
            } else {
                Button("Abbrechen") { dismiss() }
                    .buttonStyle(FlatButtonStyle())
                    .keyboardShortcut(.cancelAction)
                Button(role: .destructive) {
                    Task {
                        guard await model.confirm() else { return }
                        if isReset {
                            apps.didReset()
                        } else {
                            withAnimation(reduceMotion ? nil : .default) { apps.didUninstall(model.app) }
                        }
                    }
                } label: {
                    if model.phase == .working {
                        ProgressView().controlSize(.small)
                    } else {
                        Text(isReset ? "Zurücksetzen" : "Entfernen")
                    }
                }
                .keyboardShortcut(.defaultAction)
                .buttonStyle(LargeButtonStyle(fillsWidth: false))
                .disabled(!model.canConfirm)
            }
        }
    }
}

private extension URL {
    /// "~/Library/Caches/…" instead of the full home path.
    var abbreviatedPath: String {
        (path(percentEncoded: false) as NSString).abbreviatingWithTildeInPath
    }
}
