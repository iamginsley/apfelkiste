import AppKit
import SwiftUI

/// The panel on the right: the picked app with its big actions, the chosen leftovers, or, when nothing is
/// picked, how fresh the crate is.
struct SidePanel: View {
    @Environment(AppsViewModel.self) private var model

    var body: some View {
        if model.filter == .orphans {
            OrphanPanel()
        } else if let app = model.inspectedApp {
            AppPanel(app: app)
        } else {
            FreshnessPanel()
        }
    }
}

/// Name and size as on a price sign, details, and "Entfernen" always in the same place.
private struct AppPanel: View {
    let app: InstalledApp
    @Environment(AppsViewModel.self) private var model
    /// Leftovers of the shown app, loaded in the background: what uninstalling would really free.
    @State private var leftovers: (appID: String, count: Int, size: Int64)?

    var body: some View {
        VStack(spacing: 0) {
            ScrollView {
                details
                    .padding(20)
            }
            .scrollBounceBehavior(.basedOnSize)
            Divider()
            actions
                .padding(16)
        }
        .task(id: "\(app.id)#\(model.resetCount)") {
            let found = await model.repository.leftovers(for: app, otherBundleIDs: model.otherBundleIDs)
            guard !Task.isCancelled else { return }
            leftovers = (app.id, found.count, found.reduce(0) { $0 + ($1.size ?? 0) })
        }
    }

    private var current: (appID: String, count: Int, size: Int64)? { leftovers?.appID == app.id ? leftovers : nil }

    private var details: some View {
        VStack(alignment: .leading, spacing: 20) {
            AppIconView(url: app.url, size: 72)
            VStack(alignment: .leading, spacing: 4) {
                Text(app.name)
                    .font(.sign(34))
                    .lineLimit(2)
                    .minimumScaleFactor(0.7)
                    .accessibilityAddTraits(.isHeader)
                HStack(spacing: 6) {
                    FreshnessApple(freshness: model.freshness(of: app), size: 16)
                    Text("\(model.freshness(of: app).title) · \(lastUsedText(app))")
                        .foregroundStyle(.inkSecondary)
                }
            }

            Grid(alignment: .leadingFirstTextBaseline, horizontalSpacing: 12, verticalSpacing: 8) {
                sizeRow("App", app.size)
                sizeRow(current.map { $0.count == 1 ? "1 Rest" : "\($0.count) Reste" } ?? String(localized: "Reste"), current?.size)
                Divider().gridCellUnsizedAxes(.horizontal)
                GridRow {
                    Text("Wird frei")
                    Text(current.map { ((app.size ?? 0) + $0.size).fileSize } ?? "…")
                        .font(.sign(28))
                        .frame(maxWidth: .infinity, alignment: .trailing)
                }
            }

            Grid(alignment: .leadingFirstTextBaseline, horizontalSpacing: 12, verticalSpacing: 6) {
                row("Version", app.version ?? "–")
                row("Herkunft", app.source.title)
                if let date = app.installDate {
                    row("Seit", date.formatted(date: .abbreviated, time: .omitted))
                }
                if let id = app.bundleID {
                    row("Bundle-ID", id)
                }
                row("Ort", (app.url.deletingLastPathComponent().path(percentEncoded: false) as NSString).abbreviatingWithTildeInPath)
            }
            .font(.callout)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    @ViewBuilder
    private var actions: some View {
        let show = Button("Im Finder zeigen") { NSWorkspace.shared.activateFileViewerSelecting([app.url]) }
            .buttonStyle(FlatButtonStyle(fillsWidth: true))
        if app.isProtected {
            VStack(alignment: .leading, spacing: 12) {
                Label("Gehört zu macOS und bleibt in der Kiste.", systemImage: "lock.fill")
                    .font(.callout)
                    .foregroundStyle(.inkSecondary)
                show
            }
        } else {
            VStack(spacing: 8) {
                Button("Entfernen …") { model.requestUninstall(app) }
                    .buttonStyle(LargeButtonStyle())
                    .help("\(app.name) mit allen Resten in den Papierkorb legen (⌘⌫)")
                HStack(spacing: 8) {
                    Button("Zurücksetzen …") { model.requestReset(app) }
                        .buttonStyle(FlatButtonStyle(fillsWidth: true))
                        .help("Einstellungen und Daten in den Papierkorb legen, die App behalten (⌥⌘⌫)")
                    show
                }
            }
        }
    }

    private func sizeRow(_ label: String, _ size: Int64?) -> some View {
        GridRow {
            Text(label).foregroundStyle(.inkSecondary)
            Text(size.map(\.fileSize) ?? "…")
                .monospacedDigit()
                .frame(maxWidth: .infinity, alignment: .trailing)
        }
    }

    private func row(_ label: LocalizedStringKey, _ value: String) -> some View {
        GridRow {
            Text(label)
                .foregroundStyle(.inkSecondary)
            Text(value)
                .textSelection(.enabled)
                .lineLimit(2)
                .truncationMode(.middle)
        }
    }
}

/// Legend and summary in one: what green, yellow and brown mean and how much of it is there.
private struct FreshnessPanel: View {
    @Environment(AppsViewModel.self) private var model

    var body: some View {
        // Protected apps don't count as windfall, same as in the "Fallobst" section.
        let groups = Dictionary(grouping: model.visibleApps.filter { !($0.isProtected && model.freshness(of: $0) == .windfall) },
                                by: model.freshness(of:))
        VStack(alignment: .leading, spacing: 20) {
            Text(model.selectedApps.count > 1 ? "\(model.selectedApps.count) Apps gewählt" : "Wie frisch?")
                .font(.sign(34))
                .accessibilityAddTraits(.isHeader)
            VStack(alignment: .leading, spacing: 16) {
                ForEach(Freshness.allCases, id: \.self) { freshness in
                    let apps = groups[freshness] ?? []
                    HStack(spacing: 12) {
                        FreshnessApple(freshness: freshness, size: 30)
                            .accessibilityHidden(true)
                        VStack(alignment: .leading, spacing: 1) {
                            Text(freshness.title).fontWeight(.semibold)
                            Text(explanation(freshness)).font(.callout).foregroundStyle(.inkSecondary)
                        }
                        Spacer(minLength: 4)
                        VStack(alignment: .trailing, spacing: 1) {
                            Text("\(apps.count)").font(.sign(24))
                            Text(apps.reduce(0) { $0 + ($1.size ?? 0) }.fileSize)
                                .font(.callout).monospacedDigit().foregroundStyle(.inkSecondary)
                        }
                    }
                    .accessibilityElement(children: .combine)
                }
            }
            Text("Je größer der Apfel, desto mehr Platz braucht die App. Klick einen an oder wähl aus der Liste.")
                .foregroundStyle(.inkSecondary)
            Spacer(minLength: 0)
            if model.filter != .windfall, groups[.windfall]?.isEmpty == false {
                Button("Fallobst zeigen") { model.filter = .windfall }
                    .buttonStyle(LargeButtonStyle(fill: .ink, text: .surface))
            }
        }
        .padding(20)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    private func explanation(_ freshness: Freshness) -> String {
        let fresh = min(Freshness.freshDays, model.windfallDays)
        return switch freshness {
        case .fresh: String(localized: "unter \(fresh) Tagen")
        case .ripening: String(localized: "bis \(model.windfallDays) Tage")
        case .windfall: String(localized: "über \(model.windfallDays) Tage")
        }
    }
}
