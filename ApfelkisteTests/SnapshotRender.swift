import AppKit
import SwiftUI
import Testing
@testable import Apfelkiste

/// Renders the main window with demo data to PNGs, for README and design reviews.
/// `SNAPSHOT_DIR=/some/dir xcodebuild test -scheme Apfelkiste -only-testing:ApfelkisteTests/SnapshotRender`
@MainActor
struct SnapshotRender {
    @Test(.enabled(if: ProcessInfo.processInfo.environment["SNAPSHOT_DIR"] != nil))
    func render() async throws {
        let dir = URL(filePath: ProcessInfo.processInfo.environment["SNAPSHOT_DIR"]!)
        let cases: [(String, AppFilter, String?, NSAppearance.Name)] = [
            ("alle-hell", .all, "Tonstudio", .aqua),
            ("alle-dunkel", .all, nil, .darkAqua),
            ("fallobst", .windfall, "Vokabeltrainer", .darkAqua),
            ("reste", .orphans, nil, .aqua),
            // Counterparts of "alle-hell" and "reste" for the website in dark mode.
            ("alle-hell-nachts", .all, "Tonstudio", .darkAqua),
            ("reste-nachts", .orphans, nil, .darkAqua),
            ("klein", .all, "Tonstudio", .darkAqua),
            ("gross", .all, nil, .darkAqua),
        ]
        let sizes = ["klein": CGSize(width: 1080, height: 640), "gross": CGSize(width: 2200, height: 1300)]
        // `SNAPSHOT_REAL=1` renders this Mac's apps instead: private, for checking a full crate only.
        let isReal = ProcessInfo.processInfo.environment["SNAPSHOT_REAL"] != nil
        let repository: AppRepository = isReal ? LocalAppRepository() : DemoAppRepository()
        // `SNAPSHOT_ONLY=reste,reste-nachts` renders just these.
        let only = ProcessInfo.processInfo.environment["SNAPSHOT_ONLY"].map { Set($0.components(separatedBy: ",")) }
        for (name, filter, selected, appearance) in cases where only?.contains(name) ?? true {
            let defaults = UserDefaults(suiteName: "apfelkiste-snapshot-\(UUID().uuidString)")!
            let model = AppsViewModel(repository: repository, defaults: defaults)
            await model.load()
            model.filter = filter
            model.sortOrder = [KeyPathComparator(\InstalledApp.sortSize, order: .reverse)]
            if let selected, let app = model.apps.first(where: { $0.name == selected }) ?? model.visibleApps.first { model.selection = [app.id] }
            if filter == .orphans, model.orphanGroups.count > 1 { model.orphanSelection = [model.orphanGroups[1].id] }
            try await snapshot(AppsView().environment(model), size: sizes[name] ?? CGSize(width: 1240, height: 780),
                               appearance: appearance, to: dir.appending(path: "\(name).png"))
        }

        guard only == nil else { return }
        let app = try #require(await DemoAppRepository().loadApps().first { $0.name == "Tonstudio" })
        let sheet = UninstallViewModel(app: app, repository: DemoAppRepository(), otherBundleIDs: [])
        await sheet.search()
        try await snapshot(UninstallSheet(model: sheet).environment(AppsViewModel(repository: DemoAppRepository())),
                           size: CGSize(width: 580, height: 620), appearance: .aqua, to: dir.appending(path: "deinstallieren.png"))

        let reset = UninstallViewModel(app: app, mode: .reset, repository: DemoAppRepository(), otherBundleIDs: [])
        await reset.search()
        try await snapshot(UninstallSheet(model: reset).environment(AppsViewModel(repository: DemoAppRepository())),
                           size: CGSize(width: 580, height: 560), appearance: .aqua, to: dir.appending(path: "zuruecksetzen.png"))
    }

    private func snapshot(_ view: some View, size: CGSize, appearance: NSAppearance.Name, to url: URL) async throws {
        let window = NSWindow(contentRect: CGRect(origin: .zero, size: size),
                              styleMask: [.titled, .fullSizeContentView, .closable, .miniaturizable, .resizable],
                              backing: .buffered, defer: false)
        window.appearance = NSAppearance(named: appearance)
        // Like the app's own window: `.windowStyle(.hiddenTitleBar)`.
        window.titlebarAppearsTransparent = true
        window.titleVisibility = .hidden
        let host = NSHostingView(rootView: view.frame(width: size.width, height: size.height))
        window.contentView = host
        window.makeKeyAndOrderFront(nil)
        try await Task.sleep(for: .seconds(3))
        let frame = try #require(window.contentView?.superview?.frame)
        // Always at 2x, whatever display the Mac has, so the images are sharp on the website.
        let rep = try #require(NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(frame.width) * 2, pixelsHigh: Int(frame.height) * 2,
                                                bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                                                colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0))
        rep.size = frame.size
        window.contentView?.superview?.cacheDisplay(in: frame, to: rep)
        try rep.representation(using: .png, properties: [:])?.write(to: url)
        window.close()
    }
}
