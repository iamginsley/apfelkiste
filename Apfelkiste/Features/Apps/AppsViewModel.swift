import AppKit
import Observation

/// Sidebar entries, like the categories in Windows' "Programs and Features".
enum AppFilter: Hashable {
    case all
    case windfall
    /// What removed apps left behind. Shows leftovers instead of apps.
    case orphans
    case source(AppSource)
}

/// Uninstall removes the app and its data, reset only the data, so the app starts like new.
enum RemovalMode: Sendable {
    case uninstall
    case reset
}

struct RemovalRequest: Identifiable, Equatable {
    let app: InstalledApp
    let mode: RemovalMode
    var id: String { app.id + (mode == .reset ? "#reset" : "") }
}

@Observable
@MainActor
final class AppsViewModel {
    private(set) var apps: [InstalledApp] = []
    private(set) var isLoading = false
    private(set) var isMeasuring = false

    var filter: AppFilter = .all
    var searchText = ""
    var sortOrder = [KeyPathComparator(\InstalledApp.sortName)]
    var selection = Set<InstalledApp.ID>()
    var showsInspector = true
    /// The app whose uninstall or reset sheet is open.
    var removalRequest: RemovalRequest?

    /// Leftovers of removed apps, filled after the apps are loaded.
    private(set) var orphanGroups: [OrphanGroup] = []
    private(set) var isScanningOrphans = false
    var orphanSelection = Set<OrphanGroup.ID>()
    /// Folders that stayed after the last removal of leftovers (protected by macOS).
    private(set) var orphansLeftBehind: [URL] = []

    /// Without Full Disk Access, other apps' containers can't be checked or moved.
    private(set) var hasFullDiskAccess = true
    /// Remembered: whoever closes the hint has decided. The settings still offer the access.
    var accessHintDismissed: Bool {
        didSet { defaults.set(accessHintDismissed, forKey: Self.accessHintKey) }
    }
    /// The user went to System Settings; if access is still missing afterwards, a restart may be needed.
    private(set) var didOpenAccessSettings = false

    /// Set by the menu command, read by the search field.
    var isSearchFocused = false
    /// Row the list should scroll to, set when an app is picked from the crate.
    var revealRequest: InstalledApp.ID?

    var windfallDays: Int {
        didSet { defaults.set(windfallDays, forKey: Self.windfallKey) }
    }

    static let accessHintKey = "accessHintDismissed"
    static let windfallKey = "windfallDays"
    static let windfallChoices = [30, 60, 90, 180, 365]

    let repository: AppRepository
    private let defaults: UserDefaults
    private let now: () -> Date

    init(repository: AppRepository, defaults: UserDefaults = .standard, now: @escaping () -> Date = { .now }) {
        self.repository = repository
        self.defaults = defaults
        self.now = now
        let stored = defaults.integer(forKey: Self.windfallKey)
        accessHintDismissed = defaults.bool(forKey: Self.accessHintKey)
        windfallDays = stored > 0 ? stored : Freshness.defaultWindfallDays
    }

    // MARK: Loading

    func load() async {
        guard !isLoading else { return }
        isLoading = true
        let loaded = await repository.loadApps()
        // Keep sizes we already know, so a refresh doesn't blank the column.
        let known = Dictionary(apps.map { ($0.id, $0.size) }, uniquingKeysWith: { first, _ in first })
        apps = loaded.map { app in
            var app = app
            app.size = known[app.id] ?? nil
            return app
        }
        markRunning()
        selection = selection.filter { id in apps.contains { $0.id == id } }
        isLoading = false
        refreshAccess()
        async let sizes: Void = measureSizes()
        async let orphans: Void = loadOrphans()
        _ = await (sizes, orphans)
    }

    func refreshAccess() {
        hasFullDiskAccess = repository.hasFullDiskAccess()
    }

    func openAccessSettings() {
        didOpenAccessSettings = true
        FullDiskAccess.openSettings()
    }

    func loadOrphans() async {
        guard !isScanningOrphans else { return }
        isScanningOrphans = true
        let installed = Set(apps.compactMap(\.bundleID))
        orphanGroups = await repository.orphans(installed: installed)
        orphanSelection = orphanSelection.filter { id in orphanGroups.contains { $0.id == id } }
        isScanningOrphans = false
    }

    /// Running apps count as fresh, whatever Spotlight and the file dates say.
    func markRunning(bundleIDs: Set<String> = Set(NSWorkspace.shared.runningApplications.compactMap(\.bundleIdentifier))) {
        for index in apps.indices {
            apps[index].isRunning = apps[index].bundleID.map(bundleIDs.contains) ?? false
        }
    }

    /// Measures bundle sizes a few at a time and fills them in as they arrive.
    private func measureSizes() async {
        isMeasuring = true
        defer { isMeasuring = false }
        let pending = apps.filter { $0.size == nil }.map { ($0.id, $0.url) }
        let repository = repository
        await withTaskGroup(of: (String, Int64).self) { group in
            var iterator = pending.makeIterator()
            func addNext() -> Bool {
                guard let (id, url) = iterator.next() else { return false }
                group.addTask { (id, await repository.size(of: url)) }
                return true
            }
            for _ in 0..<4 where addNext() {}
            for await (id, size) in group {
                if let index = apps.firstIndex(where: { $0.id == id }) { apps[index].size = size }
                _ = addNext()
            }
        }
    }

    // MARK: Filtering

    func freshness(of app: InstalledApp) -> Freshness {
        app.freshness(now: now(), windfallDays: windfallDays)
    }

    func apps(matching filter: AppFilter) -> [InstalledApp] {
        switch filter {
        case .all: apps
        case .windfall: apps.filter { freshness(of: $0) == .windfall && !$0.isProtected }
        case .orphans: []
        case .source(let source): apps.filter { $0.source == source }
        }
    }

    func count(_ filter: AppFilter) -> Int {
        filter == .orphans ? orphanGroups.count : apps(matching: filter).count
    }

    var visibleApps: [InstalledApp] {
        let query = searchText.trimmingCharacters(in: .whitespaces)
        let filtered = apps(matching: filter).filter { app in
            query.isEmpty
                || app.name.localizedStandardContains(query)
                || app.bundleID?.localizedStandardContains(query) == true
        }
        return filtered.sorted(using: sortOrder)
    }

    var visibleTotalSize: Int64 { visibleApps.reduce(0) { $0 + ($1.size ?? 0) } }

    var selectedApps: [InstalledApp] { apps.filter { selection.contains($0.id) } }

    /// The panel and the menu commands act on one app at a time, and only on one that is in view: with another
    /// section or a search in front, "Entfernen" must not hit an app nobody sees.
    var inspectedApp: InstalledApp? {
        guard selectedApps.count == 1, let app = selectedApps.first,
              visibleApps.contains(where: { $0.id == app.id }) else { return nil }
        return app
    }

    // MARK: Crate

    /// What lies in the crate: the apps in view, or in the leftovers section the cores of removed apps.
    var crateContents: [CrateContent] {
        if filter == .orphans {
            return visibleOrphans.map { CrateContent(id: $0.id, name: $0.displayName, kind: .core, size: $0.size, icon: nil) }
        }
        return visibleApps.sorted { $0.id < $1.id }.map {
            CrateContent(id: $0.id, name: $0.name, kind: .apple(freshness(of: $0)), size: $0.size, icon: $0.url)
        }
    }

    func isPicked(_ id: String) -> Bool {
        filter == .orphans ? orphanSelection.contains(id) : selection.contains(id)
    }

    /// Picking the picked app again puts it back.
    func pickFromCrate(_ id: String) {
        if filter == .orphans {
            if let group = orphanGroups.first(where: { $0.id == id }) { toggleOrphan(group) }
        } else if selection == [id] {
            selection = []
        } else {
            selection = [id]
            revealRequest = id
        }
    }

    // MARK: Type to select

    /// What was typed so far, like Finder: "a", "r", "c" in quick succession jump to the first app named "Arc…".
    private var typedPrefix = ""
    private var lastKeystroke = Date.distantPast
    /// A pause this long starts a new search.
    static let typeSelectTimeout: TimeInterval = 1.0

    /// Selects the first visible app (in the current sort order) whose name starts with what was typed.
    /// Typing the same letter again with no longer match cycles through the apps with that letter.
    /// Returns the selected app's ID, so the list can scroll to it.
    @discardableResult
    func typeSelect(_ character: Character, at time: Date = .now) -> InstalledApp.ID? {
        if time.timeIntervalSince(lastKeystroke) > Self.typeSelectTimeout { typedPrefix = "" }
        lastKeystroke = time
        if character == " " && typedPrefix.isEmpty { return nil }
        typedPrefix.append(character)

        let apps = visibleApps
        let prefix = Self.folded(typedPrefix)
        let match: InstalledApp?
        if let first = apps.first(where: { Self.folded($0.name).hasPrefix(prefix) }) {
            match = first
        } else if let letter = typedPrefix.first, typedPrefix.allSatisfy({ $0 == letter }) {
            // "s", "s": no app starts with "ss", so move on to the next app starting with "s".
            let candidates = apps.filter { Self.folded($0.name).hasPrefix(Self.folded(String(letter))) }
            let current = candidates.firstIndex { selection.contains($0.id) }
            match = candidates.isEmpty ? nil : candidates[current.map { ($0 + 1) % candidates.count } ?? 0]
        } else {
            match = nil
        }
        guard let match else { return nil }
        selection = [match.id]
        return match.id
    }

    /// Case- and accent-insensitive, so "o" finds "Ö" and "über" finds "Über".
    private static func folded(_ text: String) -> String {
        text.folding(options: [.caseInsensitive, .diacriticInsensitive, .widthInsensitive], locale: .current)
    }

    // MARK: Uninstall

    func requestUninstall(_ app: InstalledApp? = nil) {
        guard let app = app ?? inspectedApp, !app.isProtected else { return }
        removalRequest = RemovalRequest(app: app, mode: .uninstall)
    }

    func requestReset(_ app: InstalledApp? = nil) {
        guard let app = app ?? inspectedApp, !app.isProtected else { return }
        removalRequest = RemovalRequest(app: app, mode: .reset)
    }

    /// Counts resets, so the panel looks for the app's data again.
    private(set) var resetCount = 0

    func didReset() {
        resetCount += 1
        markRunning()
    }

    func didUninstall(_ app: InstalledApp) {
        apps.removeAll { $0.id == app.id }
        selection.remove(app.id)
        // Leftovers the user unticked now belong to a removed app.
        Task { await loadOrphans() }
    }

    var otherBundleIDs: Set<String> { Set(apps.compactMap(\.bundleID)) }

    // MARK: Leftovers of removed apps

    var visibleOrphans: [OrphanGroup] {
        let query = searchText.trimmingCharacters(in: .whitespaces)
        guard !query.isEmpty else { return orphanGroups }
        return orphanGroups.filter { $0.bundleID.localizedStandardContains(query) }
    }

    var selectedOrphans: [OrphanGroup] { orphanGroups.filter { orphanSelection.contains($0.id) } }
    var selectedOrphansSize: Int64 { selectedOrphans.reduce(0) { $0 + $1.size } }

    /// What "Alle auswählen" ticks: only groups in view, and none whose vendor still has an app installed.
    private var sureOrphans: Set<OrphanGroup.ID> { Set(visibleOrphans.filter { !$0.vendorStillInstalled }.map(\.id)) }
    var canSelectAllOrphans: Bool { !sureOrphans.isEmpty || !orphanSelection.isEmpty }
    var allOrphansSelected: Bool { !orphanSelection.isEmpty && sureOrphans.isSubset(of: orphanSelection) }

    func toggleAllOrphans() {
        orphanSelection = allOrphansSelected ? [] : orphanSelection.union(sureOrphans)
    }

    func toggleOrphan(_ group: OrphanGroup) {
        if orphanSelection.contains(group.id) { orphanSelection.remove(group.id) } else { orphanSelection.insert(group.id) }
    }

    /// Moves the chosen leftovers to the Trash. Throws only when the admin step fails or is cancelled.
    func removeSelectedOrphans() async throws {
        let groups = selectedOrphans
        guard !groups.isEmpty else { return }
        let remaining = try await repository.remove(groups.flatMap(\.leftovers))
        orphansLeftBehind = remaining
        let stayed = Set(remaining.map(\.plainPath))
        orphanGroups = orphanGroups.compactMap { group in
            guard orphanSelection.contains(group.id) else { return group }
            var group = group
            group.leftovers.removeAll { !stayed.contains($0.url.plainPath) }
            return group.leftovers.isEmpty ? nil : group
        }
        orphanSelection = []
    }

    func dismissLeftBehind() { orphansLeftBehind = [] }
}

extension InstalledApp {
    // Non-optional keys for Table sorting.
    var sortName: String { name.lowercased() }
    var sortVersion: String { version ?? "" }
    var sortSize: Int64 { size ?? -1 }
    var sortLastUsed: Date { isRunning ? .distantFuture : lastUsed ?? .distantPast }
    var sortSource: String { source.title }
}
