import AppKit

/// Full Disk Access lets Apfelkiste see and move what macOS protects from other apps: their containers,
/// Safari data, Mail. There is no API to ask for it; the user turns it on in System Settings.
enum FullDiskAccess {
    /// Only readable with Full Disk Access. Several, because macOS moves them: 27.3 no longer has the privacy
    /// database in the home folder, and a check for that file alone said "no access" forever.
    static func probes(home: URL = .homeDirectory) -> [URL] {
        [
            URL(filePath: "/Library/Application Support/com.apple.TCC/TCC.db"),
            home.appending(path: "Library/Application Support/com.apple.TCC/TCC.db"),
            home.appending(path: "Library/Safari/Bookmarks.plist"),
        ]
    }

    /// One readable probe is proof. Trying also lists Apfelkiste in System Settings, so the user only has to
    /// flip the switch.
    static func isGranted(probes: [URL] = probes()) -> Bool {
        probes.contains { url in
            let descriptor = open(url.path(percentEncoded: false), O_RDONLY)
            guard descriptor >= 0 else { return false }
            close(descriptor)
            return true
        }
    }

    /// macOS may apply the new permission only to a fresh process.
    @MainActor
    static func relaunch() {
        let configuration = NSWorkspace.OpenConfiguration()
        configuration.createsNewApplicationInstance = true
        NSWorkspace.shared.openApplication(at: Bundle.main.bundleURL, configuration: configuration) { _, error in
            guard error == nil else { return }
            Task { @MainActor in NSApplication.shared.terminate(nil) }
        }
    }

    @MainActor
    static func openSettings() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_AllFiles") {
            NSWorkspace.shared.open(url)
        }
    }
}
